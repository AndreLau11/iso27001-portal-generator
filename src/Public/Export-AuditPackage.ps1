function ConvertTo-SafeFileName {
    param([string]$Name)
    $s = [regex]::Replace($Name, '[^A-Za-z0-9._-]+', '_').Trim('.', '_')
    if (-not $s) { $s = 'doc' }
    return $s
}

function ConvertTo-CsvText {
    <# CSV determinista (comillas siempre, LF). #>
    param([object[]]$Rows, [string[]]$Columns)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append((($Columns | ForEach-Object { '"' + $_ + '"' }) -join ',') + "`n")
    foreach ($r in $Rows) {
        $cells = foreach ($c in $Columns) {
            $v = $r[$c]
            if ($v -is [System.Collections.IEnumerable] -and $v -isnot [string]) { $v = (@($v) -join '; ') }
            '"' + ([string]$v).Replace('"', '""') + '"'
        }
        [void]$sb.Append(($cells -join ',') + "`n")
    }
    return $sb.ToString()
}

function Get-DocumentPageHtml {
    param($Doc, $Meta)
    $e = { param($t) ConvertTo-HtmlText ([string]$t) }
    $rows = @(
        @('Código', $Doc.code), @('Tipo', $Doc.typeLabel), @('Versión', $Doc.version), @('Dueño', $Doc.owner),
        @('Aprobado', $Doc.approved), @('Próxima revisión', $Doc.nextReview), @('Estado', $Doc.state),
        @('Controles', (@($Doc.controls | ForEach-Object { 'A.' + $_ }) -join ', '))
    )
    $dl = ($rows | ForEach-Object { '<dt>' + (& $e $_[0]) + '</dt><dd>' + (& $e $_[1]) + '</dd>' }) -join ''
    # Fuera del portal los enlaces #/... no existen: se dejan como texto.
    $body = [regex]::Replace($Doc.html, '<a href="#/[^"]*" class="xref">([^<]*)</a>', '$1')
    return @"
<!doctype html>
<html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>$(& $e $Doc.code) - $(& $e $Doc.title)</title>
<style>body{font:16px/1.6 system-ui,sans-serif;max-width:820px;margin:2rem auto;padding:0 1rem;color:#1c2330}dl{display:grid;grid-template-columns:max-content 1fr;gap:.2rem 1rem;background:#f3f5f9;padding:1rem;border-radius:8px}dt{font-weight:600}dd{margin:0}table{border-collapse:collapse}th,td{border:1px solid #c9d0dc;padding:.35rem .6rem}code,pre{background:#f3f5f9}pre{padding:.8rem;overflow:auto}</style></head>
<body><p><a href="../index.html">&larr; Índice del paquete</a></p>
<h1>$(& $e $Doc.code) - $(& $e $Doc.title)</h1><dl>$dl</dl>
$body
<hr><p><small>$(& $e $Meta.organization) &middot; datos al $(& $e $Meta.asOf)</small></p></body></html>
"@
}

function Get-PackageIndexHtml {
    param($Model, $Entries)
    $e = { param($t) ConvertTo-HtmlText ([string]$t) }
    $stateLabel = @{ 'vigente' = 'Vigente'; 'por-revisar' = 'Por revisar'; 'vencido' = 'Vencido'; 'borrador' = 'Borrador'; 'obsoleto' = 'Obsoleto'; 'sin-fecha' = 'Sin fecha' }
    $sb = New-Object System.Text.StringBuilder
    foreach ($d in $Model.documents) {
        $ent = $Entries[$d.code]
        [void]$sb.Append('<tr><td><a href="documents/' + (& $e $ent.html) + '">' + (& $e $d.code) + '</a></td><td>' + (& $e $d.title) + '</td><td>' + (& $e $d.typeLabel) +
            '</td><td>' + (& $e $d.version) + '</td><td>' + (& $e $d.owner) + '</td><td>' + (& $e $d.approved) + '</td><td>' + (& $e $d.nextReview) +
            '</td><td>' + (& $e $stateLabel[$d.state]) + '</td><td><a href="documents/' + (& $e $ent.md) + '">.md</a></td><td><code>' + (& $e $ent.sha) + '</code></td></tr>')
    }
    $s = $Model.summary
    return @"
<!doctype html>
<html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Paquete de auditoría - $(& $e $Model.meta.organization)</title>
<style>body{font:15px/1.5 system-ui,sans-serif;margin:2rem auto;max-width:1100px;padding:0 1rem;color:#1c2330}table{border-collapse:collapse;width:100%;font-size:14px}th,td{border:1px solid #c9d0dc;padding:.4rem .6rem;text-align:left;vertical-align:top}th{background:#f3f5f9}code{font-size:11px;word-break:break-all}.kpi{display:flex;gap:1rem;flex-wrap:wrap}.kpi div{background:#f3f5f9;border-radius:8px;padding:.6rem 1rem}</style></head>
<body><h1>Paquete de auditoría</h1>
<p>$(& $e $Model.meta.organization) &middot; $(& $e $Model.meta.standard) &middot; datos al <strong>$(& $e $Model.meta.asOf)</strong></p>
<div class="kpi"><div>Documentos: <strong>$($s.documents.total)</strong></div><div>Vigentes: <strong>$($s.documents.vigente)</strong></div><div>Por revisar: <strong>$($s.documents.porRevisar)</strong></div><div>Vencidos: <strong>$($s.documents.vencido)</strong></div><div>Controles aplicables: <strong>$($s.soa.applicable)</strong></div><div>Implementados: <strong>$($s.soa.implemented)</strong></div><div>Hallazgos abiertos: <strong>$($s.findings.open)</strong></div></div>
<h2>Contenido</h2>
<ul><li><a href="portal.html">portal.html</a>: portal de cumplimiento completo (un solo archivo).</li>
<li><a href="data/soa.csv">data/soa.csv</a>, <a href="data/risks.csv">risks.csv</a>, <a href="data/findings.csv">findings.csv</a>, <a href="data/tasks.csv">tasks.csv</a>: registros exportados.</li>
<li><a href="summary.json">summary.json</a>: indicadores.</li>
<li><code>manifest.json</code>: SHA-256 de cada archivo. Verifique con <code>Test-AuditPackage</code>.</li></ul>
<h2>Documentos</h2>
<table><thead><tr><th>Código</th><th>Título</th><th>Tipo</th><th>Versión</th><th>Dueño</th><th>Aprobado</th><th>Próx. revisión</th><th>Estado</th><th>Fuente</th><th>SHA-256 (.md)</th></tr></thead><tbody>$($sb.ToString())</tbody></table>
<p><small>Integridad: el sello del manifiesto se entrega por separado al crear el paquete; compárelo con <code>Test-AuditPackage -ExpectedSeal</code>.</small></p>
</body></html>
"@
}

function Export-AuditPackage {
    <#
    .SYNOPSIS
    Crea un paquete para el auditor: documentos, indice, registros y un manifiesto SHA-256.
    .DESCRIPTION
    OutputPath puede ser una carpeta o un archivo .zip. Devuelve el sello (SHA-256 del manifest.json):
    guardelo fuera del paquete para poder detectar que tambien se alteró el manifiesto.
    .PARAMETER Force
    Permite reemplazar un paquete existente en OutputPath (por defecto se niega).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ContentPath,
        [Parameter(Mandatory)][string]$OutputPath,
        [datetime]$AsOf = (Get-Date).Date,
        [string]$ConfigPath,
        [switch]$Force
    )
    $model = Get-ComplianceModel -ContentPath $ContentPath -AsOf $AsOf -ConfigPath $ConfigPath
    $root = (Resolve-Path -LiteralPath $ContentPath).ProviderPath
    $out = [System.IO.Path]::GetFullPath($OutputPath)
    $isZip = $out.ToLowerInvariant().EndsWith('.zip')
    if (Test-Path -LiteralPath $out) {
        if (-not $Force) { throw "Ya existe $out. Use -Force para reemplazarlo." }
    }
    $stage = if ($isZip) { Join-Path ([System.IO.Path]::GetTempPath()) ('ipg-pkg-' + [guid]::NewGuid().ToString('N')) } else { $out }
    if (-not $isZip -and (Test-Path -LiteralPath $stage)) {
        $existing = @(Get-ChildItem -LiteralPath $stage -Force)
        if ($existing.Count -gt 0) { throw "La carpeta $stage no esta vacia; el paquete no se mezcla con otros archivos." }
    }
    New-Item -ItemType Directory -Path (Join-Path $stage 'documents') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $stage 'data') -Force | Out-Null
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $put = {
        param($rel, $text)
        $p = Join-Path $stage $rel
        [System.IO.File]::WriteAllBytes($p, $utf8.GetBytes($text.Replace("`r`n", "`n")))
    }
    try {
        # documentos: fuente .md original + pagina HTML individual
        $entries = @{}
        $srcByCode = @{}
        foreach ($d in $model.documents) { $srcByCode[$d.code] = Join-Path $root ($d.source.Replace('/', [System.IO.Path]::DirectorySeparatorChar)) }
        foreach ($d in $model.documents) {
            $base = ConvertTo-SafeFileName $d.code
            $md = $base + '.md'; $html = $base + '.html'
            Copy-Item -LiteralPath $srcByCode[$d.code] -Destination (Join-Path $stage ('documents/' + $md))
            & $put ('documents/' + $html) (Get-DocumentPageHtml -Doc $d -Meta $model.meta)
            $entries[$d.code] = @{ md = $md; html = $html; sha = (Get-Sha256Hex -Path (Join-Path $stage ('documents/' + $md))) }
        }
        & $put 'index.html' (Get-PackageIndexHtml -Model $model -Entries $entries)
        & $put 'portal.html' (Build-PortalHtml -Model $model)
        & $put 'summary.json' (ConvertTo-PortalJson ([ordered]@{ meta = $model.meta; summary = $model.summary; warnings = $model.warnings }))
        & $put 'data/soa.csv' (ConvertTo-CsvText -Rows $model.controls -Columns @('ref', 'name', 'themeLabel', 'declared', 'applicable', 'status', 'justification', 'evidence', 'docs', 'risks', 'findings'))
        & $put 'data/risks.csv' (ConvertTo-CsvText -Rows $model.risks -Columns @('id', 'title', 'asset', 'threat', 'probability', 'impact', 'score', 'level', 'residualScore', 'residualLevel', 'treatment', 'status', 'owner', 'controls'))
        & $put 'data/findings.csv' (ConvertTo-CsvText -Rows $model.findings -Columns @('id', 'title', 'type', 'source', 'control', 'owner', 'opened', 'due', 'closed', 'state', 'action'))
        & $put 'data/tasks.csv' (ConvertTo-CsvText -Rows $model.tasks -Columns @('id', 'title', 'owner', 'due', 'status', 'state', 'priority', 'related'))

        # manifiesto
        $all = @(Get-ChildItem -LiteralPath $stage -Recurse -File)
        $files = foreach ($f in $all) {
            $rel = $f.FullName.Substring($stage.Length).TrimStart('\', '/').Replace('\', '/')
            [ordered]@{ path = $rel; sha256 = (Get-Sha256Hex -Path $f.FullName); bytes = $f.Length }
        }
        $files = Sort-Ordinal -Items @($files) -Key { param($x) $x.path }
        $manifest = [ordered]@{
            format = 'ipg-audit-manifest/1'; generator = 'iso27001-portal-generator'
            organization = $model.meta.organization; asOf = $model.meta.asOf; fileCount = @($files).Count
            files = @($files)
        }
        $manifestText = (ConvertTo-PortalJson $manifest) + "`n"
        & $put 'manifest.json' $manifestText
        $seal = Get-Sha256Hex -Path (Join-Path $stage 'manifest.json')

        if ($isZip) {
            Add-Type -AssemblyName System.IO.Compression
            $dir = Split-Path -Parent $out
            if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            $tmpZip = $out + '.tmp' + $PID
            $fs = New-Object System.IO.FileStream($tmpZip, [System.IO.FileMode]::Create, [System.IO.FileAccess]::ReadWrite)
            try {
                $zip = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
                try {
                    foreach ($f in $manifest.files + @([ordered]@{ path = 'manifest.json' })) {
                        $entry = $zip.CreateEntry($f.path, [System.IO.Compression.CompressionLevel]::Optimal)
                        $es = $entry.Open()
                        try { $bytes = [System.IO.File]::ReadAllBytes((Join-Path $stage $f.path)); $es.Write($bytes, 0, $bytes.Length) } finally { $es.Dispose() }
                    }
                } finally { $zip.Dispose() }
            } finally { $fs.Dispose() }
            Move-Item -LiteralPath $tmpZip -Destination $out -Force
        }
    } finally {
        if ($isZip -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
    }
    return [pscustomobject]@{
        Path      = $out
        IsZip     = $isZip
        Files     = $manifest.fileCount + 1
        Documents = @($model.documents).Count
        Seal      = $seal
        AsOf      = $model.meta.asOf
    }
}

function Test-AuditPackage {
    <#
    .SYNOPSIS
    Verifica un paquete de auditoria (carpeta o .zip) contra su manifiesto SHA-256.
    .DESCRIPTION
    Detecta archivos modificados, faltantes y sobrantes. Con -ExpectedSeal tambien detecta un manifiesto alterado.
    Devuelve un objeto con Valid, Modified, Missing, Unexpected, Seal y Message.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [string]$ExpectedSeal)
    $full = [System.IO.Path]::GetFullPath($Path)
    $temp = $null
    $result = [ordered]@{ Valid = $false; Checked = 0; Modified = @(); Missing = @(); Unexpected = @(); Seal = ''; SealMatches = $null; Message = '' }
    try {
        if (Test-Path -LiteralPath $full -PathType Leaf) {
            Add-Type -AssemblyName System.IO.Compression
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $temp = Join-Path ([System.IO.Path]::GetTempPath()) ('ipg-chk-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $temp -Force | Out-Null
            $zip = [System.IO.Compression.ZipFile]::OpenRead($full)
            try {
                foreach ($en in $zip.Entries) {
                    if ($en.FullName.EndsWith('/')) { continue }
                    $name = $en.FullName
                    if ($name -match '(^|/)\.\.(/|$)' -or $name.StartsWith('/') -or $name -match '^[A-Za-z]:' -or $name.Contains('\')) {
                        $result.Message = "Entrada de zip no valida: $name"; return [pscustomobject]$result
                    }
                    $dest = Join-Path $temp $name
                    $dd = Split-Path -Parent $dest
                    if (-not (Test-Path -LiteralPath $dd)) { New-Item -ItemType Directory -Path $dd -Force | Out-Null }
                    $in = $en.Open(); $o = [System.IO.File]::Create($dest)
                    try { $in.CopyTo($o) } finally { $o.Dispose(); $in.Dispose() }
                }
            } finally { $zip.Dispose() }
            $base = $temp
        } elseif (Test-Path -LiteralPath $full -PathType Container) {
            $base = $full
        } else {
            $result.Message = "No existe $full"; return [pscustomobject]$result
        }
        $mpath = Join-Path $base 'manifest.json'
        if (-not (Test-Path -LiteralPath $mpath -PathType Leaf)) { $result.Message = 'Falta manifest.json'; return [pscustomobject]$result }
        $result.Seal = Get-Sha256Hex -Path $mpath
        if ($ExpectedSeal) {
            $result.SealMatches = ($ExpectedSeal.Trim().ToLowerInvariant() -eq $result.Seal)
        }
        try { $manifest = (Read-TextFile -Path $mpath) | ConvertFrom-Json } catch { $result.Message = 'manifest.json no es JSON valido'; return [pscustomobject]$result }
        $listed = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
        $mod = New-Object System.Collections.Generic.List[string]
        $mis = New-Object System.Collections.Generic.List[string]
        foreach ($f in @($manifest.files)) {
            $rel = [string]$f.path
            if ($rel -match '(^|/)\.\.(/|$)' -or $rel.StartsWith('/') -or $rel -match '^[A-Za-z]:') { $mod.Add($rel); continue }
            [void]$listed.Add($rel)
            $p = Join-Path $base $rel
            $result.Checked++
            if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { $mis.Add($rel); continue }
            if ((Get-Sha256Hex -Path $p) -ne ([string]$f.sha256).ToLowerInvariant()) { $mod.Add($rel) }
        }
        $unexpected = New-Object System.Collections.Generic.List[string]
        $baseLen = (Resolve-Path -LiteralPath $base).ProviderPath.TrimEnd('\', '/').Length
        foreach ($f in (Get-ChildItem -LiteralPath $base -Recurse -File)) {
            $rel = $f.FullName.Substring($baseLen).TrimStart('\', '/').Replace('\', '/')
            if ($rel -ne 'manifest.json' -and -not $listed.Contains($rel)) { $unexpected.Add($rel) }
        }
        $result.Modified = @($mod.ToArray()); $result.Missing = @($mis.ToArray()); $result.Unexpected = @($unexpected.ToArray())
        $problems = $mod.Count + $mis.Count + $unexpected.Count
        $sealOk = ($null -eq $result.SealMatches) -or $result.SealMatches
        $result.Valid = ($problems -eq 0 -and $sealOk)
        if ($result.Valid) { $result.Message = "Paquete íntegro: $($result.Checked) archivos verificados." }
        else {
            $parts = @()
            if ($mod.Count) { $parts += "$($mod.Count) modificado(s)" }
            if ($mis.Count) { $parts += "$($mis.Count) faltante(s)" }
            if ($unexpected.Count) { $parts += "$($unexpected.Count) no listado(s)" }
            if (-not $sealOk) { $parts += 'el sello del manifiesto no coincide' }
            $result.Message = 'Paquete alterado: ' + ($parts -join ', ')
        }
        return [pscustomobject]$result
    } finally {
        if ($temp -and (Test-Path -LiteralPath $temp)) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
