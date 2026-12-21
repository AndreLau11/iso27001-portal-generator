# IsoPortal: generador de un portal de cumplimiento ISO/IEC 27001 en un solo archivo HTML.
$script:ModuleRoot = $PSScriptRoot

foreach ($dir in @('Private', 'Public')) {
    $files = Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot $dir) -Filter '*.ps1' -File | Sort-Object Name
    foreach ($f in $files) { . $f.FullName }
}

Export-ModuleMember -Function @(
    'New-CompliancePortal', 'Get-ComplianceModel', 'Export-AuditPackage', 'Test-AuditPackage', 'Register-PortalRegeneration'
)
