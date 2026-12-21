<#
.SYNOPSIS
Regenera la demo publica (docs/index.html) desde examples/acme con una fecha de referencia fija.
.DESCRIPTION
La fecha fija (AsOf) hace la salida reproducible: mismo contenido, mismos bytes.
Con -Check no escribe nada: compara lo que se generaria con docs/index.html y sale con codigo 1 si difieren.
.EXAMPLE
./scripts/Build-Demo.ps1            # actualiza docs/index.html
./scripts/Build-Demo.ps1 -Check     # falla si la demo esta desactualizada (se usa en CI)
#>
[CmdletBinding()]
param(
    [switch]$Check,
    [datetime]$AsOf = [datetime]'2026-12-21'
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $repo 'src/IsoPortal.psd1') -Force
$content = Join-Path $repo 'examples/acme'
$target = Join-Path $repo 'docs/index.html'

if (-not $Check) {
    $r = New-CompliancePortal -ContentPath $content -OutputPath $target -AsOf $AsOf
    $state = if ($r.Changed) { 'actualizada' } else { 'sin cambios' }
    Write-Host ('Demo {0}: {1} ({2:N0} bytes, datos al {3})' -f $state, $target, $r.Bytes, $r.AsOf)
    return
}

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('ipg-demo-' + [guid]::NewGuid().ToString('N') + '.html')
try {
    $null = New-CompliancePortal -ContentPath $content -OutputPath $tmp -AsOf $AsOf
    $fresh = [System.IO.File]::ReadAllBytes($tmp)
    $current = if (Test-Path -LiteralPath $target) { [System.IO.File]::ReadAllBytes($target) } else { [byte[]]@() }
    $same = ($fresh.Length -eq $current.Length)
    if ($same) { for ($i = 0; $i -lt $fresh.Length; $i++) { if ($fresh[$i] -ne $current[$i]) { $same = $false; break } } }
    if (-not $same) {
        Write-Error 'docs/index.html esta desactualizada. Ejecute ./scripts/Build-Demo.ps1 y confirme el cambio.'
        exit 1
    }
    Write-Host 'docs/index.html esta al dia con examples/acme.'
} finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }
}
