@{
    RootModule        = 'TechCorp.Helpdesk.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '4c8d2e71-6a9b-4f3e-a1d5-2b7c9e0f6a84'
    Author            = 'TechCorp IT'
    CompanyName       = 'TechCorp (fictional)'
    Copyright         = '(c) TechCorp IT Operations Lab. MIT licence.'
    Description       = 'Unit-tested SLA clock (business hours, public holidays), priority matrix, exercise validation and Zammad payloads for the TechCorp helpdesk scripts (Milestone 11).'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport = @(
        'Get-TcTimeZone', 'ConvertTo-TcUtcDateTime', 'ConvertTo-TcLocalDateTime',
        'New-TcBusinessCalendar', 'Get-TcBusinessWindow', 'Get-TcBusinessMinutes', 'Add-TcBusinessMinutes',
        'Get-TcPriority', 'Get-TcPriorityCode', 'Get-TcTicketSla', 'Get-TcHelpdeskKpi',
        'ConvertTo-TcWorkLog', 'Test-TcExerciseTicket',
        'ConvertTo-TcZammadCalendar', 'ConvertTo-TcZammadSla', 'ConvertTo-TcZammadUser', 'ConvertTo-TcZammadArticleType',
        'New-TcZammadTicketPayload', 'Invoke-TcZammadRequest', 'ConvertTo-TcMarkdownCell', 'Format-TcDuration'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{ PSData = @{ Tags = @('TechCorp', 'Helpdesk', 'SLA', 'Zammad') } }
}
