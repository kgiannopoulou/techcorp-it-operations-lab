@{
    RootModule        = 'TechCorp.Identity.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '9e1f6b3a-2c47-4d85-b0a9-7f3e5d218c64'
    Author            = 'TechCorp IT'
    CompanyName       = 'TechCorp (fictional)'
    Copyright         = '(c) TechCorp IT Operations Lab. MIT licence.'
    Description       = 'Conditional Access evaluator and design checks, Microsoft Graph policy bodies and Windows Update ring checks for the TechCorp identity and device management design (Milestone 7).'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport = @(
        'Import-TcCaPolicy', 'New-TcIdentityDirectory', 'Get-TcIdentityType', 'Get-TcCaSignInResult',
        'Test-TcCaPolicyDesign', 'ConvertTo-TcGraphCaPolicy', 'Test-TcUpdateRing'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
