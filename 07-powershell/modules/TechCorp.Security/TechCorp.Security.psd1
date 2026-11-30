@{
    RootModule        = 'TechCorp.Security.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '9b3e6f2a-1c47-4d8e-b5a0-7e2d4c9f1a36'
    Author            = 'TechCorp IT'
    CompanyName       = 'TechCorp (fictional)'
    Copyright         = '(c) TechCorp IT Operations Lab. MIT licence.'
    Description       = 'Unit-tested detection, phishing-triage, hardening and access-review logic for the TechCorp security scripts (Milestone 9).'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport = @(
        'ConvertFrom-TcEncodedWord', 'ConvertFrom-TcQuotedPrintable', 'ConvertFrom-TcMailHeader', 'ConvertFrom-TcAddress',
        'Get-TcEmailUrl', 'ConvertFrom-TcEmail', 'Test-TcPrivateIp', 'Get-TcEditDistance', 'Get-TcRegistrableDomain',
        'Test-TcLookalikeDomain', 'ConvertTo-TcDefanged', 'Get-TcPhishingIndicator', 'Get-TcPhishingVerdict',
        'Get-TcSuspiciousInboxRule', 'ConvertFrom-TcWinEvent', 'Get-TcSecurityFinding', 'Test-TcBaselineSetting',
        'ConvertTo-TcAsrCheck', 'Compare-TcPrivilegedMembership'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{ PSData = @{ Tags = @('TechCorp', 'Security', 'Phishing', 'IncidentResponse') } }
}
