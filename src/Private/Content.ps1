# Lectura de la carpeta de contenido y construccion del modelo de cumplimiento.

function ConvertTo-FieldMap {
    <# Mapa de campos con claves normalizadas (sin tildes, minusculas, guion bajo) para aceptar alias. #>
    param($Row)
    $map = @{}
    if ($null -eq $Row) { return $map }
    $pairs = if ($Row -is [System.Collections.IDictionary]) { @($Row.Keys | ForEach-Object { , @($_, $Row[$_]) }) }
    else { @($Row.PSObject.Properties | ForEach-Object { , @($_.Name, $_.Value) }) }
    foreach ($p in $pairs) {
        $k = (ConvertTo-Slug ([string]$p[0])).Replace('-', '_')
        if ($k -and -not $map.ContainsKey($k)) { $map[$k] = $p[1] }
    }
    return $map
}

function Get-Field {
    param([hashtable]$Map, [string[]]$Names, $Default = '')
    foreach ($n in $Names) {
        if ($Map.ContainsKey($n) -and $null -ne $Map[$n]) {
            if ($Map[$n] -is [string]) { if ($Map[$n].Trim().Length -gt 0) { return $Map[$n].Trim() } }
            else { return $Map[$n] }
        }
    }
    return $Default
}

function Read-Dataset {
    <# Lee <Name>.csv o, si no existe, la primera tabla de <Name>.md. Devuelve filas (objetos). #>
    param([string]$Dir, [string]$Name)
    $csv = Join-Path $Dir ($Name + '.csv')
    $md = Join-Path $Dir ($Name + '.md')
    $rows = @()
    if (Test-Path -LiteralPath $csv -PathType Leaf) {
        $text = Read-TextFile -Path $csv
        if ($text.Trim().Length -gt 0) { $rows = @($text | ConvertFrom-Csv) }
    } elseif (Test-Path -LiteralPath $md -PathType Leaf) {
        $rows = @(ConvertFrom-MarkdownTable -Text (Read-TextFile -Path $md))
    }
    return @($rows | Where-Object { @($_.PSObject.Properties | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.Value) }).Count -gt 0 })
}

function Get-AnnexACatalog {
    <# Catalogo de los 93 controles del Anexo A de ISO/IEC 27001:2022 (id, nombre, tema). #>
    $path = Join-Path $script:ModuleRoot 'data/annex-a-2022.csv'
    $rows = @((Read-TextFile -Path $path) | ConvertFrom-Csv)
    $themeOf = @{ '5' = 'org'; '6' = 'people'; '7' = 'physical'; '8' = 'tech' }
    $out = New-Object System.Collections.Generic.List[object]
    foreach ($r in $rows) {
        $id = ConvertTo-ControlId $r.id
        $out.Add([pscustomobject]@{ Id = $id; Name = $r.name; Theme = $themeOf[$id.Split('.')[0]] })
    }
    return @($out.ToArray())
}

function Get-PortalConfig {
    param([string]$ContentPath, [string]$ConfigPath)
    $cfg = [ordered]@{
        title        = 'Portal de cumplimiento ISO/IEC 27001:2022'
        organization = 'Organización'
        scope        = ''
        warnDays     = 45
        reviewMonths = 12
    }
    if (-not $ConfigPath) { $ConfigPath = Join-Path $ContentPath 'portal.json' }
    if (Test-Path -LiteralPath $ConfigPath -PathType Leaf) {
        $j = (Read-TextFile -Path $ConfigPath) | ConvertFrom-Json
        foreach ($p in $j.PSObject.Properties) {
            if ($cfg.Contains($p.Name)) {
                if ($cfg[$p.Name] -is [int]) { $cfg[$p.Name] = [int]$p.Value } else { $cfg[$p.Name] = [string]$p.Value }
            }
        }
    }
    return $cfg
}

function Get-ContentFingerprint {
    <# Huella del contenido (para -Watch y regeneracion incremental): rutas, tamanos y SHA-256 ordenados. #>
    param([Parameter(Mandatory)][string]$ContentPath)
    $root = (Resolve-Path -LiteralPath $ContentPath).ProviderPath
    $files = @(Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @('.md', '.csv', '.json') })
    $lines = foreach ($f in $files) { '{0}|{1}' -f $f.FullName.Substring($root.Length), (Get-Sha256Hex -Path $f.FullName) }
    $arr = [string[]]@($lines); [Array]::Sort($arr, [StringComparer]::Ordinal)
    return Get-Sha256HexOfBytes ((New-Object System.Text.UTF8Encoding($false)).GetBytes(($arr -join "`n")))
}

function Get-ComplianceModel {
    <#
    .SYNOPSIS
    Lee la carpeta de contenido y devuelve el modelo completo (documentos, SoA, riesgos, hallazgos, tareas, indicadores).
    .PARAMETER ContentPath
    Carpeta con documents/*.md y risks, soa, findings, tasks (.csv o .md) y portal.json opcional.
    .PARAMETER AsOf
    Fecha de referencia para vencimientos. Si se omite, la fecha de hoy. Inyectable para pruebas y demos reproducibles.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ContentPath,
        [datetime]$AsOf = (Get-Date).Date,
        [string]$ConfigPath
    )
    if (-not (Test-Path -LiteralPath $ContentPath -PathType Container)) { throw "No existe la carpeta de contenido: $ContentPath" }
    $root = (Resolve-Path -LiteralPath $ContentPath).ProviderPath
    $today = $AsOf.Date
    $cfg = Get-PortalConfig -ContentPath $root -ConfigPath $ConfigPath
    $warnings = New-Object System.Collections.Generic.List[object]
    $warn = { param($kind, $msg) $warnings.Add([ordered]@{ kind = $kind; message = $msg }) }

    # ---------- catalogo y SoA ----------
    $catalog = Get-AnnexACatalog
    $catalogIds = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($c in $catalog) { [void]$catalogIds.Add($c.Id) }

    # ---------- documentos (primera pasada: metadatos) ----------
    $docsDir = Join-Path $root 'documents'
    if (-not (Test-Path -LiteralPath $docsDir -PathType Container)) { $docsDir = $root }
    $mdFiles = @(Get-ChildItem -LiteralPath $docsDir -Filter '*.md' -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch '^(?i:readme)\.md$' })
    $mdFiles = Sort-Ordinal -Items $mdFiles -Key { param($f) $f.FullName }
    $parsed = New-Object System.Collections.Generic.List[object]
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($f in $mdFiles) {
        $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
        $fm = ConvertFrom-Frontmatter -Text (Read-TextFile -Path $f.FullName)
        $m = ConvertTo-FieldMap $fm.Meta
        $code = [string](Get-Field $m @('code', 'codigo', 'id'))
        if (-not $code) {
            $code = [IO.Path]::GetFileNameWithoutExtension($f.Name)
            & $warn 'documento' ("$rel no declara código en el frontmatter; se usa el nombre del archivo ($code).")
        }
        if (-not $seen.Add($code)) { & $warn 'documento' ("Código duplicado $code en $rel; se ignora este archivo."); continue }
        $parsed.Add([pscustomobject]@{ Code = $code; Rel = $rel; Map = $m; Body = $fm.Body })
    }
    $docCodes = @($parsed | ForEach-Object { $_.Code })

    # ---------- documentos (segunda pasada: estado y HTML) ----------
    $documents = New-Object System.Collections.Generic.List[object]
    $docRefs = @{}
    foreach ($p in $parsed) {
        $m = $p.Map
        $title = [string](Get-Field $m @('title', 'titulo') $p.Code)
        $type = ConvertTo-DocType ([string](Get-Field $m @('type', 'tipo')))
        $status = ConvertTo-DocStatus ([string](Get-Field $m @('status', 'estado') 'vigente'))
        $approvedRaw = [string](Get-Field $m @('approved', 'aprobado', 'approval_date', 'fecha_aprobacion', 'fecha_de_aprobacion'))
        $nextRaw = [string](Get-Field $m @('next_review', 'proxima_revision', 'prox_revision', 'review', 'proxima_revisión'))
        $approved = ConvertTo-PortalDate $approvedRaw
        $next = ConvertTo-PortalDate $nextRaw
        if ($approvedRaw -and $null -eq $approved) { & $warn 'documento' ("$($p.Code): fecha de aprobación inválida '$approvedRaw' (use yyyy-MM-dd).") }
        if ($nextRaw -and $null -eq $next) { & $warn 'documento' ("$($p.Code): próxima revisión inválida '$nextRaw' (use yyyy-MM-dd).") }
        $months = $cfg.reviewMonths
        $mRaw = [string](Get-Field $m @('review_months', 'meses_revision'))
        if ($mRaw -match '^\d+$') { $months = [int]$mRaw }
        $rs = Get-DocumentReviewState -Status $status -Approved $approved -NextReview $next -ReviewMonths $months -Today $today -WarnDays $cfg.warnDays
        $ctrls = New-Object System.Collections.Generic.List[string]
        foreach ($c in (Split-ListValue (Get-Field $m @('controls', 'controles') $null))) {
            $id = ConvertTo-ControlId $c
            if (-not $id) { & $warn 'documento' ("$($p.Code): referencia de control no reconocida '$c'."); continue }
            if (-not $catalogIds.Contains($id)) { & $warn 'documento' ("$($p.Code): el control A.$id no existe en el Anexo A 2022."); continue }
            if (-not $ctrls.Contains($id)) { $ctrls.Add($id) }
        }
        $owner = [string](Get-Field $m @('owner', 'responsable', 'duenio', 'dueno', 'propietario'))
        if (-not $owner) { & $warn 'documento' ("$($p.Code): sin dueño.") }
        if ($status -eq 'vigente' -and $ctrls.Count -eq 0) { & $warn 'documento' ("$($p.Code): sin controles ISO relacionados.") }
        # El portal ya muestra el titulo del documento: se omite un encabezado de nivel 1 al inicio del cuerpo.
        $bodyMd = [regex]::Replace($p.Body, '^\s*#[ \t]+[^\n]*\n?', '')
        $offset = 1; if ($bodyMd.Length -lt $p.Body.Length) { $offset = 0 }
        $md = ConvertFrom-SimpleMarkdown -Markdown $bodyMd -KnownDocs $docCodes -KnownControls @($catalogIds) -HeadingOffset $offset
        $refs = New-Object System.Collections.Generic.List[string]
        foreach ($mm in [regex]::Matches($p.Body, '\b[A-Z]{2,5}-\d{3}\b')) {
            $v = $mm.Value
            if ($v -ne $p.Code -and ($docCodes -contains $v) -and -not $refs.Contains($v)) { $refs.Add($v) }
        }
        $documents.Add([ordered]@{
                code = $p.Code; title = $title; type = $type.Key; typeLabel = $type.Label
                version = [string](Get-Field $m @('version', 'versión') ''); owner = $owner
                approved = (Format-PortalDate $approved); nextReview = (Format-PortalDate $rs.NextReview)
                daysToReview = $rs.DaysToReview; status = $status; state = $rs.State
                classification = [string](Get-Field $m @('classification', 'clasificacion') '')
                controls = @($ctrls.ToArray()); refs = @($refs.ToArray()); source = $p.Rel
                html = $md.Html; text = $md.Text
            })
    }
    $documents = Sort-Ordinal -Items @($documents.ToArray()) -Key { param($d) $d.code }

    # ---------- riesgos ----------
    $risks = New-Object System.Collections.Generic.List[object]
    foreach ($row in (Read-Dataset -Dir $root -Name 'risks')) {
        $m = ConvertTo-FieldMap $row
        $id = [string](Get-Field $m @('id', 'codigo', 'code'))
        if (-not $id) { continue }
        $clamp = {
            param($v, $label)
            $n = 0
            if (-not [int]::TryParse([string]$v, [ref]$n)) { & $warn 'riesgo' ("$id`: $label no numérica '$v'."); return $null }
            if ($n -lt 1 -or $n -gt 5) { & $warn 'riesgo' ("$id`: $label fuera de 1-5 ($n); se ajusta."); $n = [Math]::Max(1, [Math]::Min(5, $n)) }
            return $n
        }
        $prob = & $clamp (Get-Field $m @('probability', 'probabilidad', 'prob')) 'probabilidad'
        $imp = & $clamp (Get-Field $m @('impact', 'impacto')) 'impacto'
        if ($null -eq $prob -or $null -eq $imp) { continue }
        $lv = Get-RiskLevel -Probability $prob -Impact $imp
        $rp = $null; $ri = $null; $rlv = $null
        $rpRaw = Get-Field $m @('residual_probability', 'prob_residual', 'probabilidad_residual')
        $riRaw = Get-Field $m @('residual_impact', 'impacto_residual')
        if ($rpRaw -ne '' -and $riRaw -ne '') {
            $rp = & $clamp $rpRaw 'probabilidad residual'; $ri = & $clamp $riRaw 'impacto residual'
            if ($null -ne $rp -and $null -ne $ri) { $rlv = Get-RiskLevel -Probability $rp -Impact $ri }
        }
        $ctrls = New-Object System.Collections.Generic.List[string]
        foreach ($c in (Split-ListValue (Get-Field $m @('controls', 'controles') $null))) {
            $cid = ConvertTo-ControlId $c
            if ($cid -and $catalogIds.Contains($cid)) { if (-not $ctrls.Contains($cid)) { $ctrls.Add($cid) } }
            else { & $warn 'riesgo' ("$id`: control '$c' no valido.") }
        }
        $treat = (Remove-Diacritics ([string](Get-Field $m @('treatment', 'tratamiento') 'mitigar'))).ToLowerInvariant()
        if ($treat -notin @('mitigar', 'aceptar', 'transferir', 'evitar')) { $treat = 'mitigar' }
        $rst = (Remove-Diacritics ([string](Get-Field $m @('status', 'estado') 'abierto'))).ToLowerInvariant()
        $risks.Add([ordered]@{
                id = $id; title = [string](Get-Field $m @('title', 'titulo', 'riesgo') $id)
                asset = [string](Get-Field $m @('asset', 'activo')); threat = [string](Get-Field $m @('threat', 'amenaza'))
                probability = $prob; impact = $imp; score = $lv.Score; level = $lv.Level
                residualProbability = $rp; residualImpact = $ri
                residualScore = $(if ($rlv) { $rlv.Score } else { $null }); residualLevel = $(if ($rlv) { $rlv.Level } else { $null })
                treatment = $treat; status = $rst; owner = [string](Get-Field $m @('owner', 'responsable', 'dueno'))
                controls = @($ctrls.ToArray()); notes = [string](Get-Field $m @('notes', 'notas', 'comentarios'))
            })
        if ($ctrls.Count -eq 0 -and $treat -eq 'mitigar') { & $warn 'riesgo' ("$id`: se mitiga pero no tiene controles asociados.") }
    }
    $risks = Sort-Ordinal -Items @($risks.ToArray()) -Key { param($r) $r.id }

    # ---------- hallazgos ----------
    $findings = New-Object System.Collections.Generic.List[object]
    foreach ($row in (Read-Dataset -Dir $root -Name 'findings')) {
        $m = ConvertTo-FieldMap $row
        $id = [string](Get-Field $m @('id', 'codigo', 'code')); if (-not $id) { continue }
        $due = ConvertTo-PortalDate (Get-Field $m @('due', 'vencimiento', 'fecha_limite', 'fecha_compromiso'))
        $opened = ConvertTo-PortalDate (Get-Field $m @('opened', 'abierto', 'fecha_apertura', 'apertura'))
        $closed = ConvertTo-PortalDate (Get-Field $m @('closed', 'cerrado', 'fecha_cierre', 'cierre'))
        $st = (Remove-Diacritics ([string](Get-Field $m @('status', 'estado')))).ToLowerInvariant()
        if ($st -in @('cerrado', 'closed')) { $st = 'cerrado' }
        $fs = Get-FindingState -Due $due -Closed $closed -Status $st -Today $today
        $tp = (Remove-Diacritics ([string](Get-Field $m @('type', 'tipo') 'observacion'))).ToLowerInvariant()
        $tkey = 'observacion'
        if ($tp -match 'mayor|major') { $tkey = 'nc-mayor' } elseif ($tp -match 'menor|minor|^nc$|no conformidad') { $tkey = 'nc-menor' } elseif ($tp -match 'oportunidad|mejora|opportunity|^om$') { $tkey = 'oportunidad' }
        $cid = ConvertTo-ControlId ([string](Get-Field $m @('control', 'controls', 'controles')))
        if ([string](Get-Field $m @('control', 'controls', 'controles')) -and -not $cid) { & $warn 'hallazgo' ("$id`: control no reconocido.") }
        if ($fs.State -ne 'cerrado' -and $null -eq $due) { & $warn 'hallazgo' ("$id`: hallazgo abierto sin fecha de vencimiento.") }
        $findings.Add([ordered]@{
                id = $id; title = [string](Get-Field $m @('title', 'titulo', 'hallazgo') $id); type = $tkey
                source = [string](Get-Field $m @('source', 'origen', 'fuente')); control = $cid
                owner = [string](Get-Field $m @('owner', 'responsable', 'dueno'))
                opened = (Format-PortalDate $opened); due = (Format-PortalDate $due); closed = (Format-PortalDate $closed)
                state = $fs.State; daysToDue = $fs.DaysToDue
                closedLate = [bool]($null -ne $closed -and $null -ne $due -and $closed -gt $due)
                action = [string](Get-Field $m @('action', 'accion', 'accion_correctiva', 'plan'))
            })
    }
    $findings = Sort-Ordinal -Items @($findings.ToArray()) -Key { param($f) $f.id }

    # ---------- tareas ----------
    $tasks = New-Object System.Collections.Generic.List[object]
    foreach ($row in (Read-Dataset -Dir $root -Name 'tasks')) {
        $m = ConvertTo-FieldMap $row
        $id = [string](Get-Field $m @('id', 'codigo', 'code')); if (-not $id) { continue }
        $due = ConvertTo-PortalDate (Get-Field $m @('due', 'vencimiento', 'fecha_limite'))
        $st = (Remove-Diacritics ([string](Get-Field $m @('status', 'estado') 'pendiente'))).ToLowerInvariant()
        if ($st -match 'hecha|done|complet|cerrad') { $st = 'hecha' } elseif ($st -match 'curso|progress') { $st = 'en-curso' } elseif ($st -match 'bloquead|blocked') { $st = 'bloqueada' } else { $st = 'pendiente' }
        $ts = Get-TaskState -Due $due -Status $st -Today $today
        $pr = (Remove-Diacritics ([string](Get-Field $m @('priority', 'prioridad') 'media'))).ToLowerInvariant()
        if ($pr -notin @('alta', 'media', 'baja')) { $pr = 'media' }
        $tasks.Add([ordered]@{
                id = $id; title = [string](Get-Field $m @('title', 'titulo', 'tarea') $id)
                owner = [string](Get-Field $m @('owner', 'responsable', 'dueno')); due = (Format-PortalDate $due)
                status = $st; state = $ts.State; priority = $pr; daysToDue = $ts.DaysToDue; overdue = $ts.Overdue
                related = [string](Get-Field $m @('related', 'relacionado', 'relacion'))
            })
    }
    $tasks = Sort-Ordinal -Items @($tasks.ToArray()) -Key { param($t) $t.id }

    # ---------- SoA + trazabilidad ----------
    $soaRows = @{}
    foreach ($row in (Read-Dataset -Dir $root -Name 'soa')) {
        $m = ConvertTo-FieldMap $row
        $id = ConvertTo-ControlId ([string](Get-Field $m @('control', 'id', 'ref', 'codigo')))
        if (-not $id) { & $warn 'soa' ("Fila de SoA con control no reconocido: '$(Get-Field $m @('control', 'id', 'ref'))'."); continue }
        if ($soaRows.ContainsKey($id)) { & $warn 'soa' ("Control A.$id duplicado en la SoA; se usa la primera fila."); continue }
        $soaRows[$id] = $m
    }
    $docsByControl = @{}; foreach ($d in $documents) { if ($d.status -ne 'vigente') { continue }; foreach ($c in $d.controls) { if (-not $docsByControl.ContainsKey($c)) { $docsByControl[$c] = New-Object System.Collections.Generic.List[string] }; $docsByControl[$c].Add($d.code) } }
    $risksByControl = @{}; foreach ($r in $risks) { foreach ($c in $r.controls) { if (-not $risksByControl.ContainsKey($c)) { $risksByControl[$c] = New-Object System.Collections.Generic.List[string] }; $risksByControl[$c].Add($r.id) } }
    $findByControl = @{}; foreach ($f in $findings) { if ($f.control) { if (-not $findByControl.ContainsKey($f.control)) { $findByControl[$f.control] = New-Object System.Collections.Generic.List[string] }; $findByControl[$f.control].Add($f.id) } }
    $themeLabel = @{ org = 'Organizacional'; people = 'Personas'; physical = 'Físico'; tech = 'Tecnológico' }

    $controls = New-Object System.Collections.Generic.List[object]
    foreach ($c in $catalog) {
        $row = $soaRows[$c.Id]
        $declared = ($null -ne $row)
        $app = $false; $status = 'sin-declarar'; $just = ''; $ev = ''
        if ($declared) {
            $app = Test-Truthy (Get-Field $row @('applicable', 'aplica', 'aplicable'))
            $just = [string](Get-Field $row @('justification', 'justificación'))
            $ev = [string](Get-Field $row @('evidence', 'evidencia'))
            $status = if ($app) { ConvertTo-SoaStatus ([string](Get-Field $row @('status', 'estado', 'implementation', 'implementacion'))) } else { 'n/a' }
        }
        $docs = @(if ($docsByControl.ContainsKey($c.Id)) { $docsByControl[$c.Id].ToArray() })
        $rk = @(if ($risksByControl.ContainsKey($c.Id)) { $risksByControl[$c.Id].ToArray() })
        $fd = @(if ($findByControl.ContainsKey($c.Id)) { $findByControl[$c.Id].ToArray() })
        $noEv = ($declared -and $app -and $status -in @('implementado', 'parcial') -and $docs.Count -eq 0 -and [string]::IsNullOrWhiteSpace($ev))
        if ($declared -and -not $app -and [string]::IsNullOrWhiteSpace($just)) { & $warn 'soa' ("A.$($c.Id): no aplicable sin justificación.") }
        $controls.Add([ordered]@{
                id = $c.Id; ref = ('A.' + $c.Id); name = $c.Name; theme = $c.Theme; themeLabel = $themeLabel[$c.Theme]
                declared = $declared; applicable = $app; status = $status; justification = $just; evidence = $ev
                docs = $docs; risks = $rk; findings = $fd; noEvidence = $noEv
            })
    }
    foreach ($id in $soaRows.Keys) { if (-not $catalogIds.Contains($id)) { & $warn 'soa' ("La SoA incluye A.$id, que no existe en el Anexo A 2022; se ignora.") } }
    $undeclared = @($controls | Where-Object { -not $_.declared }).Count
    if ($undeclared -gt 0) { & $warn 'soa' ("$undeclared control(es) del Anexo A no están declarados en la SoA.") }
    foreach ($t in $tasks) {
        if ($t.related -and $t.related -match '^[A-Z]{2,5}-\d{3}$' -and -not ($docCodes -contains $t.related)) { & $warn 'tarea' ("$($t.id): referencia a documento inexistente $($t.related).") }
    }

    # ---------- indicadores ----------
    $docStates = @{}; foreach ($d in $documents) { $docStates[$d.state] = 1 + [int]$docStates[$d.state] }
    $dc = { param($k) [int]$docStates[$k] }
    $inForce = (& $dc 'vigente') + (& $dc 'por-revisar') + (& $dc 'vencido') + (& $dc 'sin-fecha')
    $docsOk = if ($inForce -gt 0) { [Math]::Round(100.0 * (& $dc 'vigente') / $inForce, 1) } else { 0.0 }
    $lvl = { param($k) @($risks | Where-Object { $_.level -eq $k }).Count }
    $rlvl = { param($k) @($risks | Where-Object { $_.residualLevel -eq $k }).Count }
    $soa = Get-SoaCoverage -Controls @($controls.ToArray())
    $summary = [ordered]@{
        documents = [ordered]@{
            total = $documents.Count; vigente = (& $dc 'vigente'); porRevisar = (& $dc 'por-revisar'); vencido = (& $dc 'vencido')
            borrador = (& $dc 'borrador'); obsoleto = (& $dc 'obsoleto'); sinFecha = (& $dc 'sin-fecha'); currentPct = $docsOk
        }
        soa = $soa
        risks = [ordered]@{
            total = $risks.Count; critico = (& $lvl 'critico'); alto = (& $lvl 'alto'); medio = (& $lvl 'medio'); bajo = (& $lvl 'bajo')
            residualCritico = (& $rlvl 'critico'); residualAlto = (& $rlvl 'alto'); residualMedio = (& $rlvl 'medio'); residualBajo = (& $rlvl 'bajo')
            matrix = (Get-RiskMatrix -Risks @($risks)); residualMatrix = (Get-RiskMatrix -Risks @($risks) -Residual)
        }
        findings = [ordered]@{
            total = $findings.Count
            open = @($findings | Where-Object { $_.state -ne 'cerrado' }).Count
            overdue = @($findings | Where-Object { $_.state -eq 'vencido' }).Count
            closed = @($findings | Where-Object { $_.state -eq 'cerrado' }).Count
        }
        tasks = [ordered]@{
            total = $tasks.Count
            done = @($tasks | Where-Object { $_.state -eq 'hecha' }).Count
            overdue = @($tasks | Where-Object { $_.state -eq 'vencida' }).Count
            open = @($tasks | Where-Object { $_.state -ne 'hecha' }).Count
        }
    }
    return [ordered]@{
        meta = [ordered]@{
            title = $cfg.title; organization = $cfg.organization; scope = $cfg.scope
            asOf = (Format-PortalDate $today); warnDays = $cfg.warnDays; generator = 'iso27001-portal-generator'
            standard = 'ISO/IEC 27001:2022'
        }
        scale = [ordered]@{ low = 4; medium = 9; high = 15 }
        summary = $summary
        documents = @($documents)
        controls = @($controls.ToArray())
        risks = @($risks)
        findings = @($findings)
        tasks = @($tasks)
        warnings = @($warnings.ToArray())
    }
}
