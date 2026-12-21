# Agrega BOM UTF-8 a los .ps1/.psm1/.psd1 que tengan caracteres no ASCII (Windows PowerShell 5.1 los lee como ANSI sin BOM).
# Los demas archivos (md, csv, json, html, js) se mantienen en UTF-8 sin BOM.
param([string]$Root = (Split-Path -Parent $PSScriptRoot))
$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$files = Get-ChildItem -LiteralPath $Root -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.psm1', '.psd1') -and $_.FullName -notmatch '[\/]\.git[\/]' }
foreach ($f in $files) {
    $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $nonAscii = $false; foreach ($b in $bytes) { if ($b -gt 127) { $nonAscii = $true; break } }
    if ($nonAscii -and -not $hasBom) {
        $text = [System.Text.Encoding]::UTF8.GetString($bytes)
        [System.IO.File]::WriteAllText($f.FullName, $text, $utf8Bom)
        Write-Host ('BOM agregado: ' + $f.FullName.Substring($Root.Length + 1))
    }
}
