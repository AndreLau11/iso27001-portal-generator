# Calculos puros del sistema de gestion: estado documental, nivel de riesgo, estado de hallazgos y tareas, cobertura de la SoA.
# Ninguna funcion lee el reloj: la fecha de referencia (Today) siempre se inyecta.

function Get-DocumentReviewState {
    <#
    .SYNOPSIS
    Estado documental segun la proxima revision.
    .DESCRIPTION
    borrador / obsoleto: segun el estado declarado. Para los vigentes: vencido (fecha pasada), por-revisar
    (faltan WarnDays dias o menos), vigente, o sin-fecha si no hay proxima revision ni aprobacion + ReviewMonths.
    #>
    [CmdletBinding()]
    param(
        [string]$Status = 'vigente',
        [Nullable[datetime]]$Approved,
        [Nullable[datetime]]$NextReview,
        [int]$ReviewMonths = 12,
        [Parameter(Mandatory)][datetime]$Today,
        [int]$WarnDays = 45
    )
    $next = $null
    if ($null -ne $NextReview) { $next = ([datetime]$NextReview).Date }
    elseif ($null -ne $Approved -and $ReviewMonths -gt 0) { $next = ([datetime]$Approved).Date.AddMonths($ReviewMonths) }
    $days = $null
    if ($null -ne $next) { $days = [int]($next - $Today.Date).TotalDays }
    $state = 'sin-fecha'
    if ($Status -eq 'borrador') { $state = 'borrador' }
    elseif ($Status -eq 'obsoleto') { $state = 'obsoleto' }
    elseif ($null -ne $days) {
        if ($days -lt 0) { $state = 'vencido' }
        elseif ($days -le $WarnDays) { $state = 'por-revisar' }
        else { $state = 'vigente' }
    }
    return [pscustomobject]@{ State = $state; NextReview = $next; DaysToReview = $days }
}

function Get-RiskLevel {
    <# Nivel segun probabilidad x impacto (1-5): bajo <=4, medio <=9, alto <=15, critico >=16. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$Probability, [Parameter(Mandatory)][int]$Impact)
    $score = $Probability * $Impact
    $level = 'critico'
    if ($score -le 4) { $level = 'bajo' } elseif ($score -le 9) { $level = 'medio' } elseif ($score -le 15) { $level = 'alto' }
    return [pscustomobject]@{ Score = $score; Level = $level }
}

function Get-FindingState {
    <# cerrado / vencido (abierto con fecha limite pasada) / abierto. #>
    [CmdletBinding()]
    param([Nullable[datetime]]$Due, [Nullable[datetime]]$Closed, [string]$Status = '', [Parameter(Mandatory)][datetime]$Today)
    $isClosed = ($null -ne $Closed) -or ($Status -eq 'cerrado')
    $days = $null
    if ($null -ne $Due) { $days = [int](([datetime]$Due).Date - $Today.Date).TotalDays }
    $state = 'abierto'
    if ($isClosed) { $state = 'cerrado' } elseif ($null -ne $days -and $days -lt 0) { $state = 'vencido' }
    return [pscustomobject]@{ State = $state; DaysToDue = $days }
}

function Get-TaskState {
    <# hecha / vencida / proxima (vence en 7 dias o menos) / bloqueada / en-curso / pendiente. #>
    [CmdletBinding()]
    param([Nullable[datetime]]$Due, [string]$Status = 'pendiente', [Parameter(Mandatory)][datetime]$Today)
    $days = $null
    if ($null -ne $Due) { $days = [int](([datetime]$Due).Date - $Today.Date).TotalDays }
    $state = $Status
    if ($Status -ne 'hecha') {
        if ($null -ne $days -and $days -lt 0) { $state = 'vencida' }
        elseif ($null -ne $days -and $days -le 7 -and $Status -eq 'pendiente') { $state = 'proxima' }
    }
    return [pscustomobject]@{ State = $state; DaysToDue = $days; Overdue = ($state -eq 'vencida') }
}

function ConvertTo-DocStatus {
    param([string]$Value)
    $s = (Remove-Diacritics $Value).ToLowerInvariant().Trim()
    switch -Regex ($s) {
        '^(borrador|draft|en revision|en elaboracion)$' { return 'borrador' }
        '^(obsoleto|obsolete|retirado|derogado|archivado)$' { return 'obsoleto' }
        default { return 'vigente' }
    }
}

function ConvertTo-DocType {
    param([string]$Value)
    $s = (Remove-Diacritics $Value).ToLowerInvariant().Trim()
    switch -Regex ($s) {
        '^(politica|policy|pol)$' { return [pscustomobject]@{ Key = 'politica'; Label = 'Política' } }
        '^(procedimiento|procedure|proceso|pro)$' { return [pscustomobject]@{ Key = 'procedimiento'; Label = 'Procedimiento' } }
        '^(guia|guide|gui|instructivo)$' { return [pscustomobject]@{ Key = 'guia'; Label = 'Guía' } }
        '^(plan|pln)$' { return [pscustomobject]@{ Key = 'plan'; Label = 'Plan' } }
        '^(registro|record|reg|formato)$' { return [pscustomobject]@{ Key = 'registro'; Label = 'Registro' } }
        '^$' { return [pscustomobject]@{ Key = 'otro'; Label = 'Otro' } }
        default {
            $label = $Value.Trim(); if ($label.Length -gt 0) { $label = $label.Substring(0, 1).ToUpperInvariant() + $label.Substring(1) }
            return [pscustomobject]@{ Key = (ConvertTo-Slug $Value); Label = $label }
        }
    }
}

function ConvertTo-SoaStatus {
    param([string]$Value)
    $s = (Remove-Diacritics $Value).ToLowerInvariant().Trim()
    switch -Regex ($s) {
        '^(implementado|implemented|si|yes|completo|operativo)$' { return 'implementado' }
        '^(parcial|partial|en curso|parcialmente implementado|en implementacion)$' { return 'parcial' }
        '^(planificado|planned|planeado|en plan)$' { return 'planificado' }
        default { return 'no-implementado' }
    }
}

function Get-SoaCoverage {
    <#
    .SYNOPSIS
    Cobertura de la Declaracion de Aplicabilidad (SoA) a partir de la lista de controles ya combinada con el catalogo.
    .PARAMETER Controls
    Objetos con: Declared, Applicable, Status, Justification, Docs, Evidence, Theme.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Controls)
    $total = $Controls.Count
    $declared = @($Controls | Where-Object { $_.Declared })
    $app = @($declared | Where-Object { $_.Applicable })
    $na = @($declared | Where-Object { -not $_.Applicable })
    $impl = @($app | Where-Object { $_.Status -eq 'implementado' }).Count
    $part = @($app | Where-Object { $_.Status -eq 'parcial' }).Count
    $plan = @($app | Where-Object { $_.Status -eq 'planificado' }).Count
    $notImpl = @($app | Where-Object { $_.Status -eq 'no-implementado' }).Count
    $naJust = @($na | Where-Object { -not [string]::IsNullOrWhiteSpace($_.Justification) }).Count
    $withDocs = @($app | Where-Object { @($_.Docs).Count -gt 0 }).Count
    $noEvidence = @($app | Where-Object { ($_.Status -in @('implementado', 'parcial')) -and @($_.Docs).Count -eq 0 -and [string]::IsNullOrWhiteSpace($_.Evidence) }).Count
    $implPct = 0.0; $progPct = 0.0
    if ($app.Count -gt 0) {
        $implPct = [Math]::Round(100.0 * $impl / $app.Count, 1)
        $progPct = [Math]::Round(100.0 * ($impl + 0.5 * $part) / $app.Count, 1)
    }
    $themes = New-Object System.Collections.Generic.List[object]
    foreach ($key in @('org', 'people', 'physical', 'tech')) {
        $label = @{ org = 'Organizacional'; people = 'Personas'; physical = 'Físico'; tech = 'Tecnológico' }[$key]
        $tAll = @($Controls | Where-Object { $_.Theme -eq $key })
        $tApp = @($tAll | Where-Object { $_.Declared -and $_.Applicable })
        $themes.Add([ordered]@{
                key = $key; label = $label; total = $tAll.Count; applicable = $tApp.Count
                implemented = @($tApp | Where-Object { $_.Status -eq 'implementado' }).Count
                partial = @($tApp | Where-Object { $_.Status -eq 'parcial' }).Count
            })
    }
    return [ordered]@{
        total = $total; declared = $declared.Count; undeclared = ($total - $declared.Count)
        applicable = $app.Count; notApplicable = $na.Count; naWithJustification = $naJust; naWithoutJustification = ($na.Count - $naJust)
        implemented = $impl; partial = $part; planned = $plan; notImplemented = $notImpl
        implementedPct = $implPct; progressPct = $progPct
        withDocs = $withDocs; withoutEvidence = $noEvidence
        byTheme = @($themes.ToArray())
    }
}

function Get-RiskMatrix {
    <# Matriz 5x5 de conteos: [impacto 5..1][probabilidad 1..5] como lista de celdas {p,i,n}. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Risks, [switch]$Residual)
    $cells = New-Object System.Collections.Generic.List[object]
    for ($i = 5; $i -ge 1; $i--) {
        for ($p = 1; $p -le 5; $p++) {
            $n = @($Risks | Where-Object {
                    if ($Residual) { $null -ne $_.ResidualProbability -and $_.ResidualProbability -eq $p -and $_.ResidualImpact -eq $i }
                    else { $_.Probability -eq $p -and $_.Impact -eq $i }
                }).Count
            $cells.Add([ordered]@{ p = $p; i = $i; n = $n })
        }
    }
    return @($cells.ToArray())
}
