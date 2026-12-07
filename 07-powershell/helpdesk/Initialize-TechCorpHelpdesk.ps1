<#
.SYNOPSIS
    Configures the TechCorp helpdesk (Zammad) from the repository CSVs: groups, priorities, business calendar, SLAs, category field, canned responses, organisation and the 20 employees.

.DESCRIPTION
    Milestone 11. Everything the helpdesk needs is data in
    06-helpdesk/ticketing-system/config/ and 00-company-overview/data/employees.csv;
    this script makes Zammad match it, so the helpdesk can be rebuilt from the
    repository at any time. It is idempotent: objects are looked up by name and
    created or updated, never duplicated, and running it twice changes nothing
    the second time.

    What it configures:
      - groups from categories.csv (Service Desk, Security)
      - priorities P1 - Critical ... P4 - Low (P3 default), old Zammad
        priorities deactivated
      - calendar "TechCorp Athens": business-hours.csv + public-holidays.csv
      - one SLA per priority from priorities-slas.csv on that calendar
      - ticket field "category" (select, values from categories.csv)
      - text modules (canned responses) from canned-responses.csv
      - organisation TechCorp Solutions and one customer per employee

    The API token comes from -Token or $env:TC_ZAMMAD_TOKEN (printed once by
    bootstrap-admin.rb) and is never written anywhere. Results are
    Check / Target / Status / Detail rows; exit code 0 = all PASS.

.PARAMETER BaseUrl
    Zammad URL, default http://localhost:8080 (the lab stack binds to loopback only).

.PARAMETER Token
    API token. Default: $env:TC_ZAMMAD_TOKEN.

.PARAMETER Domain
    E-mail domain of the employees. Default techcorp.example.

.EXAMPLE
    $env:TC_ZAMMAD_TOKEN = Read-Host 'Zammad API token (bootstrap-admin.rb)'
    ./07-powershell/helpdesk/Initialize-TechCorpHelpdesk.ps1 -WhatIf

.EXAMPLE
    ./07-powershell/helpdesk/Initialize-TechCorpHelpdesk.ps1 | Format-Table
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$BaseUrl = 'http://localhost:8080',
    [string]$Token = $env:TC_ZAMMAD_TOKEN,
    [string]$Domain = 'techcorp.example',
    [string]$CalendarName = 'TechCorp Athens',
    [string]$Organization = 'TechCorp Solutions'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Helpdesk/TechCorp.Helpdesk.psd1') -Force

if (-not $Token) { throw 'No API token: pass -Token or set $env:TC_ZAMMAD_TOKEN (see 06-helpdesk/ticketing-system/zammad.md).' }

$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$config = Join-Path $root '06-helpdesk/ticketing-system/config'
$categories = @(Import-Csv (Join-Path $config 'categories.csv') -Encoding UTF8)
$slas = @(Import-Csv (Join-Path $config 'priorities-slas.csv') -Encoding UTF8)
$canned = @(Import-Csv (Join-Path $config 'canned-responses.csv') -Encoding UTF8)
$calendar = New-TcBusinessCalendar -Hours (Import-Csv (Join-Path $config 'business-hours.csv')) -Holidays (Import-Csv (Join-Path $config 'public-holidays.csv') -Encoding UTF8)
$employees = @(Import-Csv (Join-Path $root '00-company-overview/data/employees.csv') -Encoding UTF8)

$results = New-Object System.Collections.Generic.List[object]
$zammad = @{ BaseUrl = $BaseUrl; Token = $Token }
function Add-Result([string]$Check, [string]$Target, [string]$Status, [string]$Detail = '') {
    $results.Add([pscustomobject]@{ Check = $Check; Target = $Target; Status = $Status; Detail = $Detail })
}
function Invoke-Api([string]$Path, [string]$Method = 'GET', $Body) {
    $p = @{ Path = $Path; Method = $Method } + $zammad
    if ($PSBoundParameters.ContainsKey('Body')) { $p['Body'] = $Body }
    Invoke-TcZammadRequest @p
}
function Get-All([string]$Resource) {
    @(Invoke-Api "/api/v1/$($Resource)?per_page=500&expand=true")
}
# Creates or updates one object; returns its id ($null under -WhatIf when it does not exist yet).
function Set-ZammadObject {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Resource, [string]$Check, [object[]]$Existing, [string]$Key, [hashtable]$Body)
    $match = @($Existing | Where-Object { $null -ne $_ -and $_.$Key -eq $Body[$Key] })
    if ($match.Count -gt 1) { Add-Result $Check $Body[$Key] 'FAIL' "$($match.Count) objects with the same $Key"; return $match[0].id }
    if ($match.Count -eq 1) {
        $current = $match[0]
        $drift = @($Body.Keys | Where-Object {
                $k = $_
                $have = if ($current.PSObject.Properties[$k]) { $current.$k } else { $null }
                if ($Body[$k] -is [Collections.IDictionary] -or $Body[$k] -is [array]) { $false }  # nested values: always re-sent, not compared
                else { [Net.WebUtility]::HtmlDecode("$have") -ne "$($Body[$k])" }  # Zammad stores notes HTML-escaped
            })
        if ($drift.Count -eq 0) { Add-Result $Check $Body[$Key] 'PASS' 'already as configured'; return $current.id }
        if ($PSCmdlet.ShouldProcess("$Resource '$($Body[$Key])'", "Update $($drift -join ', ')")) {
            Invoke-Api "/api/v1/$Resource/$($current.id)" 'PUT' $Body | Out-Null
            Add-Result $Check $Body[$Key] 'PASS' "updated: $($drift -join ', ')"
        }
        return $current.id
    }
    if ($PSCmdlet.ShouldProcess("$Resource '$($Body[$Key])'", 'Create')) {
        $created = Invoke-Api "/api/v1/$Resource" 'POST' $Body
        Add-Result $Check $Body[$Key] 'PASS' "created (id $($created.id))"
        return $created.id
    }
    return $null
}

# Running the field migration restarts Zammad's application processes; wait until the API answers again.
function Wait-Zammad([int]$TimeoutSeconds = 300) {
    Start-Sleep -Seconds 10
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        try { Invoke-Api '/api/v1/groups?per_page=1' | Out-Null; return } catch { Start-Sleep -Seconds 5 }
    }
    throw "Zammad did not come back within $TimeoutSeconds s after the field migration."
}
# ---------------------------------------------------------------- groups
$groups = @(Get-All 'groups')
foreach ($name in @($categories.Group | Sort-Object -Unique)) {
    Set-ZammadObject 'groups' 'Group' $groups 'name' @{ name = $name; active = $true; note = 'Managed by Initialize-TechCorpHelpdesk.ps1' } | Out-Null
}

# the IT Specialist (the API token's user) works every helpdesk group
$me = Invoke-Api '/api/v1/users/me'
$groupIds = @{}
foreach ($g in @(Get-All 'groups' | Where-Object { $_.name -in $categories.Group })) { $groupIds[[string]$g.id] = @('full') }
$current = @()
if ($me.PSObject.Properties['group_ids'] -and $me.group_ids) {
    $current = @($me.group_ids.PSObject.Properties | Where-Object { @($_.Value) -contains 'full' } | ForEach-Object { $_.Name })
}
$missingGroups = @($groupIds.Keys | Where-Object { $_ -notin $current })
if ($missingGroups.Count -eq 0) { Add-Result 'Agent access' $me.email 'PASS' 'full access to every helpdesk group' }
elseif ($PSCmdlet.ShouldProcess("agent $($me.email)", 'Grant full access to the helpdesk groups')) {
    foreach ($k in $current) { if (-not $groupIds.ContainsKey($k)) { $groupIds[$k] = @('full') } }
    Invoke-Api "/api/v1/users/$($me.id)" 'PUT' @{ group_ids = $groupIds } | Out-Null
    Add-Result 'Agent access' $me.email 'PASS' "granted full access to group id(s) $($missingGroups -join ', ')"
}

# ---------------------------------------------------------------- priorities
$priorities = @(Get-All 'ticket_priorities')
$priorityIds = @{}
foreach ($s in $slas) {
    $isDefault = $s.Default -eq 'Yes'
    $priorityIds[$s.Priority] = Set-ZammadObject 'ticket_priorities' 'Priority' $priorities 'name' @{
        name = $s.Name; active = $true; default_create = $isDefault
        note = $s.Definition
    }
}
foreach ($old in @($priorities | Where-Object { $_.name -notmatch '^P[1-4] - ' -and $_.active })) {
    if ($PSCmdlet.ShouldProcess("priority '$($old.name)'", 'Deactivate (replaced by P1..P4)')) {
        Invoke-Api "/api/v1/ticket_priorities/$($old.id)" 'PUT' @{ active = $false; default_create = $false } | Out-Null
        Add-Result 'Priority' $old.name 'PASS' 'deactivated (Zammad default replaced by P1..P4)'
    }
}

# ---------------------------------------------------------------- calendar + SLAs
$calendarBody = ConvertTo-TcZammadCalendar -Calendar $calendar -Name $CalendarName
$calendarId = Set-ZammadObject 'calendars' 'Calendar' (Get-All 'calendars') 'name' $calendarBody
$slaRows = @(Get-All 'slas')
foreach ($s in $slas) {
    if ($priorityIds[$s.Priority] -and $calendarId) {
        $body = ConvertTo-TcZammadSla -Sla $s -PriorityId $priorityIds[$s.Priority] -CalendarId $calendarId
        Set-ZammadObject 'slas' 'SLA' $slaRows 'name' $body | Out-Null
    } else {
        Add-Result 'SLA' "TechCorp $($s.Name)" 'WARN' 'skipped under -WhatIf: priority or calendar not created yet'
    }
}

# ---------------------------------------------------------------- canned responses
$modules = @(Get-All 'text_modules')
foreach ($c in $canned) {
    Set-ZammadObject 'text_modules' 'Canned response' $modules 'name' @{ name = $c.Name; keywords = $c.Keyword; content = $c.Content; active = $true } | Out-Null
}

# ---------------------------------------------------------------- organisation + customers
Set-ZammadObject 'organizations' 'Organisation' (Get-All 'organizations') 'name' @{
    name = $Organization; domain = $Domain; domain_assignment = $true; shared = $false; active = $true
    note = 'Fictional company - TechCorp IT Operations Lab'
} | Out-Null
$users = @(Get-All 'users')
foreach ($e in $employees) {
    $body = ConvertTo-TcZammadUser -Employee $e -Domain $Domain -Organization $Organization
    if ($e.Department -eq 'IT') {
        # the IT Specialist is the agent created by bootstrap-admin.rb - keep the Admin/Agent roles
        $body.Remove('roles')
        $body.Remove('organization')
    }
    Set-ZammadObject 'users' 'Customer' $users 'email' $body | Out-Null
}

# ---------------------------------------------------------------- category field
$attributes = @(Invoke-Api '/api/v1/object_manager_attributes')
$categoryAttr = @($attributes | Where-Object { $_.object -eq 'Ticket' -and $_.name -eq 'category' })
$options = [ordered]@{}
foreach ($c in $categories) { $options[$c.Category] = $c.Category }
$visible = @{ shown = $true; required = $false }
$attrBody = @{
    object      = 'Ticket'
    name        = 'category'
    display     = 'Category'
    data_type   = 'select'
    active      = $true
    position    = 1550
    data_option = @{ options = $options; default = ''; null = $true; nulloption = $true; multiple = $false; translate = $false; maxlength = 255 }
    screens     = @{
        create_middle = @{ 'ticket.agent' = $visible; 'ticket.customer' = $visible }
        edit          = @{ 'ticket.agent' = $visible; 'ticket.customer' = @{ shown = $false } }
    }
}
if ($categoryAttr.Count -eq 0) {
    if ($PSCmdlet.ShouldProcess("ticket field 'category'", 'Create and run database migration')) {
        Invoke-Api '/api/v1/object_manager_attributes' 'POST' $attrBody | Out-Null
        Invoke-Api '/api/v1/object_manager_attributes_execute_migrations' 'POST' @{} | Out-Null
        Wait-Zammad
        Add-Result 'Ticket field' 'category' 'PASS' 'created; migration ran and Zammad restarted'
    }
} else {
    $have = @($categoryAttr[0].data_option.options.PSObject.Properties.Name)
    $missing = @($options.Keys | Where-Object { $_ -notin $have })
    if ($missing.Count -eq 0) { Add-Result 'Ticket field' 'category' 'PASS' "$($have.Count) values" }
    elseif ($PSCmdlet.ShouldProcess("ticket field 'category'", "Add values $($missing -join ', ')")) {
        Invoke-Api "/api/v1/object_manager_attributes/$($categoryAttr[0].id)" 'PUT' $attrBody | Out-Null
        Invoke-Api '/api/v1/object_manager_attributes_execute_migrations' 'POST' @{} | Out-Null
        Wait-Zammad
        Add-Result 'Ticket field' 'category' 'PASS' "values added: $($missing -join ', ')"
    }
}

# ---------------------------------------------------------------- result
$results
$fails = @($results | Where-Object Status -eq 'FAIL').Count
$warns = @($results | Where-Object Status -eq 'WARN').Count
Write-Verbose ("{0} checks, {1} FAIL, {2} WARN" -f $results.Count, $fails, $warns)
exit $(if ($fails) { 2 } elseif ($warns) { 1 } else { 0 })
