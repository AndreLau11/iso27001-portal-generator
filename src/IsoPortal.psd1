@{
    RootModule        = 'IsoPortal.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '5b0e3c1a-7d52-4a4e-9a7f-2f4c6a1d8e90'
    Author            = 'Hector Lau'
    Description       = 'Convierte una carpeta de documentos Markdown de un sistema de gestión ISO 27001 en un portal de cumplimiento de un solo archivo HTML.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('New-CompliancePortal', 'Get-ComplianceModel', 'Export-AuditPackage', 'Test-AuditPackage', 'Register-PortalRegeneration')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{ PSData = @{ Tags = @('ISO27001', 'compliance', 'ISMS', 'audit', 'markdown') } }
}
