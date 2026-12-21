function Enter-PortalLock {
    <# Candado simple contra dos regeneraciones simultaneas. Un candado de mas de 10 minutos se considera huerfano. #>
    param([Parameter(Mandatory)][string]$Path)
    $lock = $Path + ".lock"
    $ldir = Split-Path -Parent $lock
    if ($ldir -and -not (Test-Path -LiteralPath $ldir)) { New-Item -ItemType Directory -Path $ldir -Force | Out-Null }
    if (Test-Path -LiteralPath $lock) {
        $age = (Get-Date) - (Get-Item -LiteralPath $lock).LastWriteTime
        if ($age.TotalMinutes -lt 10) { return $null }
        Remove-Item -LiteralPath $lock -Force -ErrorAction SilentlyContinue
    }
    try {
        $fs = [System.IO.File]::Open($lock, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        $fs.Dispose()
        return $lock
    } catch { return $null }
}

function Exit-PortalLock {
    param([string]$Lock)
    if ($Lock -and (Test-Path -LiteralPath $Lock)) { Remove-Item -LiteralPath $Lock -Force -ErrorAction SilentlyContinue }
}

function Build-PortalHtml {
    <# Ensambla el HTML unico: plantilla + CSS + JS + datos JSON, todo en linea. #>
    param([Parameter(Mandatory)]$Model)
    $tplDir = Join-Path $script:ModuleRoot 'template'
    $tpl = Read-TextFile -Path (Join-Path $tplDir 'portal.html')
    $css = Read-TextFile -Path (Join-Path $tplDir 'portal.css')
    $js = Read-TextFile -Path (Join-Path $tplDir 'portal.js')
    $json = ConvertTo-PortalJson $Model
    $title = ConvertTo-HtmlText ([string]$Model.meta.title)
    # String.Replace es literal: los "$" del contenido no se interpretan. Los datos van al final.
    $html = $tpl.Replace('{{TITLE}}', $title).Replace('/*__CSS__*/', $css.TrimEnd()).Replace('/*__JS__*/', $js.TrimEnd()).Replace('/*__DATA__*/', $json)
    return $html
}

function New-CompliancePortal {
    <#
    .SYNOPSIS
    Genera el portal de cumplimiento ISO 27001 (un solo archivo HTML autocontenido) desde una carpeta de contenido.
    .DESCRIPTION
    Lee documentos Markdown con frontmatter YAML y los archivos risks, soa, findings y tasks (.csv o .md),
    calcula estados, cobertura y vencimientos y escribe un HTML sin dependencias externas.
    La escritura es atomica y solo ocurre si el contenido cambio (el resultado indica Changed).
    .PARAMETER ContentPath
    Carpeta de contenido (ver examples/acme).
    .PARAMETER OutputPath
    Archivo HTML de salida.
    .PARAMETER AsOf
    Fecha de referencia para vencimientos (por defecto hoy). Fijarla produce una salida reproducible.
    .PARAMETER Watch
    Tras generar, vigila la carpeta y regenera al detectar cambios. Ctrl+C para salir.
    .PARAMETER WatchIntervalSeconds
    Intervalo de sondeo del modo -Watch (por defecto 2 s).
    .PARAMETER MaxWatchCycles
    Limite de ciclos de sondeo (0 = sin limite). Util en pruebas.
    .EXAMPLE
    New-CompliancePortal -ContentPath .\examples\acme -OutputPath .\docs\index.html -AsOf 2026-12-21
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ContentPath,
        [Parameter(Mandatory)][string]$OutputPath,
        [datetime]$AsOf = (Get-Date).Date,
        [string]$ConfigPath,
        [switch]$Watch,
        [ValidateRange(1, 3600)][int]$WatchIntervalSeconds = 2,
        [int]$MaxWatchCycles = 0
    )
    $generate = {
        $model = Get-ComplianceModel -ContentPath $ContentPath -AsOf $AsOf -ConfigPath $ConfigPath
        $html = Build-PortalHtml -Model $model
        $full = [System.IO.Path]::GetFullPath($OutputPath)
        $lock = Enter-PortalLock -Path $full
        if (-not $lock) { throw "Hay otra regeneración en curso para $full (candado vigente)." }
        try { $changed = Write-TextFileAtomic -Path $full -Text $html } finally { Exit-PortalLock -Lock $lock }
        return [pscustomobject]@{
            Path      = $full
            Changed   = $changed
            Bytes     = (Get-Item -LiteralPath $full).Length
            AsOf      = $model.meta.asOf
            Documents = @($model.documents).Count
            Warnings  = @($model.warnings | ForEach-Object { $_.message })
        }
    }
    $result = & $generate
    if (-not $Watch) { return $result }

    Write-Host ("Portal generado en {0} ({1} bytes). Vigilando {2} cada {3} s; Ctrl+C para salir." -f $result.Path, $result.Bytes, $ContentPath, $WatchIntervalSeconds)
    $last = Get-ContentFingerprint -ContentPath $ContentPath
    $cycles = 0
    while ($true) {
        Start-Sleep -Seconds $WatchIntervalSeconds
        $cycles++
        $now = Get-ContentFingerprint -ContentPath $ContentPath
        if ($now -ne $last) {
            $last = $now
            try {
                $r = & $generate
                Write-Host ("[{0}] Regenerado ({1} documentos, {2} avisos)." -f (Get-Date -Format 'HH:mm:ss'), $r.Documents, @($r.Warnings).Count)
                $result = $r
            } catch { Write-Warning ("No se pudo regenerar: {0}" -f $_.Exception.Message) }
        }
        if ($MaxWatchCycles -gt 0 -and $cycles -ge $MaxWatchCycles) { break }
    }
    return $result
}
