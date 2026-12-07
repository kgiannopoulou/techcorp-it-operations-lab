@{
    RootModule        = 'TechCorp.Operations.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '5b7d2c91-8e4f-4a36-9c1b-3f60e2a7d815'
    Author            = 'TechCorp IT'
    CompanyName       = 'TechCorp (fictional)'
    Copyright         = '(c) TechCorp IT Operations Lab. MIT licence.'
    Description       = 'Availability checks that open and close helpdesk tickets, the maintenance calendar and the licence register for TechCorp IT operations (Milestone 12).'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport = @(
        'Get-TcPatchTuesday', 'Get-TcMaintenanceDate', 'Get-TcLicenceDemand', 'Test-TcLicenceCompliance',
        'Test-TcMonitorTarget', 'Get-TcMonitorAction', 'New-TcMonitorTicketPayload', 'Get-TcMonitorTicketTitle'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{ PSData = @{ Tags = @('TechCorp', 'Monitoring', 'Maintenance', 'Licensing') } }
}
