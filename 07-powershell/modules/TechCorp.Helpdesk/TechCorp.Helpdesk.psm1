#Requires -Version 5.1
<#
    TechCorp.Helpdesk - shared logic for the Milestone 11 helpdesk scripts.

    Same rule as the other TechCorp modules: the functions take objects in
    and give objects out, so the SLA clock (business hours, Greek public
    holidays), the priority matrix and the Zammad payloads are unit tested
    with Pester without a running helpdesk. Invoke-TcZammadRequest is the
    only function that talks to the network - tests mock it.

    Windows PowerShell 5.1 and PowerShell 7, ASCII only, no credentials.
#>

Set-StrictMode -Version 3.0

# ================================================================== time

function Get-TcTimeZone {
    <#
    .SYNOPSIS
        Returns the TimeZoneInfo for an IANA id, falling back to the Windows id (PS 5.1 has no IANA support).
    .EXAMPLE
        Get-TcTimeZone 'Europe/Athens'
    #>
    [CmdletBinding()]
    [OutputType([System.TimeZoneInfo])]
    param([string]$Id = 'Europe/Athens')

    $windowsIds = @{ 'Europe/Athens' = 'GTB Standard Time'; 'UTC' = 'UTC'; 'Europe/London' = 'GMT Standard Time' }
    foreach ($candidate in @($Id, $windowsIds[$Id]) | Where-Object { $_ }) {
        try { return [System.TimeZoneInfo]::FindSystemTimeZoneById($candidate) } catch { Write-Verbose "Time zone '$candidate' not found" }
    }
    throw "Unknown time zone '$Id'."
}

function ConvertTo-TcUtcDateTime {
    <#
    .SYNOPSIS
        Converts an API date (ISO string, or [datetime] as PowerShell 7 already parses it) to a UTC DateTime; $null stays $null.
    .EXAMPLE
        ConvertTo-TcUtcDateTime '2026-12-07T16:10:01.707Z'
    #>
    [CmdletBinding()]
    param([AllowNull()][object]$Value)

    if ($null -eq $Value -or ($Value -is [string] -and -not $Value)) { return $null }
    if ($Value -is [datetimeoffset]) { return $Value.UtcDateTime }
    if ($Value -is [datetime]) {
        switch ($Value.Kind) {
            'Utc' { return $Value }
            'Local' { return $Value.ToUniversalTime() }
            default { return [datetime]::SpecifyKind($Value, [DateTimeKind]::Utc) }
        }
    }
    $parsed = [datetimeoffset]::Parse([string]$Value, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal)
    return $parsed.UtcDateTime
}

function ConvertTo-TcLocalDateTime {
    <#
    .SYNOPSIS
        Converts a UTC DateTime to the helpdesk's local time (Kind Unspecified, ready for the business-hours functions).
    .EXAMPLE
        ConvertTo-TcLocalDateTime -UtcDateTime ([datetime]'2026-12-07 16:00') -TimeZone (Get-TcTimeZone)
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][object]$UtcDateTime,
        [Parameter(Mandatory)][System.TimeZoneInfo]$TimeZone
    )
    $converted = ConvertTo-TcUtcDateTime $UtcDateTime
    if ($null -eq $converted) { return $null }
    $utc = [datetime]::SpecifyKind($converted, [DateTimeKind]::Utc)
    $local = [System.TimeZoneInfo]::ConvertTimeFromUtc($utc, $TimeZone)
    return [datetime]::SpecifyKind($local, [DateTimeKind]::Unspecified)
}

# ================================================================== business calendar

function New-TcBusinessCalendar {
    <#
    .SYNOPSIS
        Builds a business calendar from business-hours rows (Day,Start,End) and holiday rows (Date,Holiday).
    .DESCRIPTION
        Days not listed in the hours rows are closed. Holidays close the whole day.
        Times are local wall-clock times of the support desk.
    .EXAMPLE
        New-TcBusinessCalendar -Hours (Import-Csv business-hours.csv) -Holidays (Import-Csv public-holidays.csv)
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Hours,
        [object[]]$Holidays = @(),
        [string]$TimeZoneId = 'Europe/Athens'
    )

    $map = @{}
    foreach ($row in $Hours) {
        $day = [System.DayOfWeek]$row.Day
        $start = [timespan]::Parse($row.Start, [Globalization.CultureInfo]::InvariantCulture)
        $end = [timespan]::Parse($row.End, [Globalization.CultureInfo]::InvariantCulture)
        if ($end -le $start) { throw "Business hours for $day end ($end) before they start ($start)." }
        $map[[int]$day] = [pscustomobject]@{ Start = $start; End = $end }
    }
    if ($map.Count -eq 0) { throw 'A business calendar needs at least one working day.' }

    $holidaySet = @{}
    foreach ($h in $Holidays) {
        $date = [datetime]::ParseExact($h.Date, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        $holidaySet[$date.ToString('yyyy-MM-dd')] = [string]$h.Holiday
    }
    [pscustomobject]@{ Hours = $map; Holidays = $holidaySet; TimeZoneId = $TimeZoneId }
}

function Get-TcBusinessWindow {
    <#
    .SYNOPSIS
        Returns the open window (Start/End DateTime) of a calendar day, or $null when the day is closed (weekend or holiday).
    .EXAMPLE
        Get-TcBusinessWindow -Date ([datetime]'2026-12-25') -Calendar $cal   # $null - Christmas Day
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][datetime]$Date,
        [Parameter(Mandatory)][object]$Calendar
    )
    $day = $Date.Date
    if ($Calendar.Holidays.ContainsKey($day.ToString('yyyy-MM-dd'))) { return $null }
    $hours = $Calendar.Hours[[int]$day.DayOfWeek]
    if (-not $hours) { return $null }
    [pscustomobject]@{ Start = $day.Add($hours.Start); End = $day.Add($hours.End) }
}

function Get-TcBusinessMinute {
    <#
    .SYNOPSIS
        Counts the business minutes between two local times (the SLA clock): only open hours on working days count.
    .EXAMPLE
        Get-TcBusinessMinute -Start ([datetime]'2026-12-04 17:00') -End ([datetime]'2026-12-07 09:00') -Calendar $cal   # 60
    #>
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory)][datetime]$Start,
        [Parameter(Mandatory)][datetime]$End,
        [Parameter(Mandatory)][object]$Calendar
    )
    if ($End -le $Start) { return [double]0 }
    $total = 0.0
    for ($day = $Start.Date; $day -le $End.Date; $day = $day.AddDays(1)) {
        $window = Get-TcBusinessWindow -Date $day -Calendar $Calendar
        if (-not $window) { continue }
        $from = if ($Start -gt $window.Start) { $Start } else { $window.Start }
        $to = if ($End -lt $window.End) { $End } else { $window.End }
        if ($to -gt $from) { $total += ($to - $from).TotalMinutes }
    }
    return [math]::Round($total, 2)
}

function Add-TcBusinessMinute {
    <#
    .SYNOPSIS
        Returns the local time that lies the given number of business minutes after a start time (an SLA due time).
    .EXAMPLE
        Add-TcBusinessMinute -Start ([datetime]'2026-12-24 17:00') -Minutes 60 -Calendar $cal   # 2026-12-28 09:00 (25th, 26th, weekend closed)
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param(
        [Parameter(Mandatory)][datetime]$Start,
        [Parameter(Mandatory)][ValidateRange(0, 1000000)][double]$Minutes,
        [Parameter(Mandatory)][object]$Calendar,
        [int]$MaxDays = 3660
    )
    $left = $Minutes
    $day = $Start.Date
    for ($i = 0; $i -le $MaxDays; $i++) {
        $window = Get-TcBusinessWindow -Date $day -Calendar $Calendar
        if ($window) {
            $from = if ($Start -gt $window.Start) { $Start } else { $window.Start }
            if ($from -lt $window.End) {
                $available = ($window.End - $from).TotalMinutes
                if ($left -le $available) {
                    if ($left -eq 0) { return $from }
                    return $from.AddMinutes($left)
                }
                $left -= $available
            }
        }
        $day = $day.AddDays(1)
    }
    throw "No business time found within $MaxDays days - check the calendar."
}

# ================================================================== priority and SLA

function Get-TcPriority {
    <#
    .SYNOPSIS
        Applies the TechCorp impact x urgency matrix and returns P1..P4.
    .DESCRIPTION
        Impact: Company (everyone or a security incident), Department (a team or a key person), User (one person).
        Urgency: High (cannot work, no workaround), Medium (degraded or workaround), Low (request / question).
        A security incident is always at least P2.
    .EXAMPLE
        Get-TcPriority -Impact Department -Urgency High   # P2
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('Company', 'Department', 'User')][string]$Impact,
        [Parameter(Mandatory)][ValidateSet('High', 'Medium', 'Low')][string]$Urgency,
        [switch]$SecurityIncident
    )
    $matrix = @{
        'Company'    = @{ High = 'P1'; Medium = 'P2'; Low = 'P3' }
        'Department' = @{ High = 'P2'; Medium = 'P3'; Low = 'P4' }
        'User'       = @{ High = 'P3'; Medium = 'P3'; Low = 'P4' }
    }
    $p = $matrix[$Impact][$Urgency]
    if ($SecurityIncident -and $p -in 'P3', 'P4') { $p = 'P2' }
    return $p
}

function Get-TcPriorityCode {
    <#
    .SYNOPSIS
        Extracts the priority code (P1..P4) from a display name such as 'P2 - High'.
    .EXAMPLE
        Get-TcPriorityCode 'P2 - High'   # P2
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Name)
    if ($Name -match '^\s*(P[1-4])\b') { return $Matches[1] }
    throw "Not a TechCorp priority: '$Name'."
}

function Get-TcTicketSla {
    <#
    .SYNOPSIS
        Measures one ticket against its SLA in business minutes: first response and resolution, due times and met / breached.
    .DESCRIPTION
        Ticket needs Number, Priority (P1..P4 or 'P2 - High'), Created, FirstResponse, Solved (local times; the last two may be empty).
        SlaTable rows: Priority, FirstResponseMinutes, SolutionMinutes. P1 is measured on the 24x7 clock
        (best effort out of hours, IT responsibilities section 5) when -P1AroundTheClock is given.
        A ticket without a first response or not yet solved is measured against -Now.
    .EXAMPLE
        Get-TcTicketSla -Ticket $t -SlaTable (Import-Csv priorities-slas.csv) -Calendar $cal -Now (Get-Date)
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Ticket,
        [Parameter(Mandatory)][object[]]$SlaTable,
        [Parameter(Mandatory)][object]$Calendar,
        [datetime]$Now = (Get-Date),
        [switch]$P1AroundTheClock
    )
    $code = Get-TcPriorityCode ([string]$Ticket.Priority)
    $target = @($SlaTable | Where-Object { $_.Priority -eq $code })
    if ($target.Count -ne 1) { throw "No single SLA row for priority $code." }
    $firstTarget = [double]$target[0].FirstResponseMinutes
    $solveTarget = [double]$target[0].SolutionMinutes

    $created = [datetime]$Ticket.Created
    $first = if ($Ticket.FirstResponse) { [datetime]$Ticket.FirstResponse } else { $null }
    $solved = if ($Ticket.Solved) { [datetime]$Ticket.Solved } else { $null }

    $clock = if ($code -eq 'P1' -and $P1AroundTheClock) { 'Elapsed' } else { 'Business' }
    $cal = $Calendar   # used inside the script blocks below
    $measure = {
        param([datetime]$a, [datetime]$b)
        if ($clock -eq 'Elapsed') { [math]::Round([math]::Max(0, ($b - $a).TotalMinutes), 2) }
        else { Get-TcBusinessMinute -Start $a -End $b -Calendar $cal }
    }
    $due = {
        param([datetime]$a, [double]$m)
        if ($clock -eq 'Elapsed') { $a.AddMinutes($m) } else { Add-TcBusinessMinute -Start $a -Minutes $m -Calendar $cal }
    }

    $firstUsed = & $measure $created $(if ($first) { $first } else { $Now })
    $solveUsed = & $measure $created $(if ($solved) { $solved } else { $Now })
    $firstMet = if ($first) { $firstUsed -le $firstTarget } elseif ($firstUsed -gt $firstTarget) { $false } else { $null }
    $solveMet = if ($solved) { $solveUsed -le $solveTarget } elseif ($solveUsed -gt $solveTarget) { $false } else { $null }

    [pscustomobject]@{
        Number                = [string]$Ticket.Number
        Priority              = $code
        Clock                 = $clock
        Created               = $created
        FirstResponseDue      = & $due $created $firstTarget
        FirstResponse         = $first
        FirstResponseMinutes  = $firstUsed
        FirstResponseTarget   = $firstTarget
        FirstResponseMet      = $firstMet
        SolutionDue           = & $due $created $solveTarget
        Solved                = $solved
        SolutionMinutes       = $solveUsed
        SolutionTarget        = $solveTarget
        SolutionMet           = $solveMet
        Status                = if ($firstMet -eq $false -or $solveMet -eq $false) { 'Breached' } elseif ($null -eq $solveMet) { 'Running' } else { 'Met' }
    }
}

function Get-TcHelpdeskKpi {
    <#
    .SYNOPSIS
        Summarises SLA results: tickets, solved, within SLA (%) against the 90 % target, by priority and category.
    .EXAMPLE
        Get-TcHelpdeskKpi -SlaResult $results -Ticket $tickets
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$SlaResult,
        [object[]]$Ticket = @(),
        [double]$TargetPercent = 90
    )
    $closed = @($SlaResult | Where-Object { $null -ne $_.SolutionMet })
    $met = @($closed | Where-Object { $_.Status -eq 'Met' })
    $percent = if ($closed.Count) { [math]::Round(100.0 * $met.Count / $closed.Count, 1) } else { $null }
    $byPriority = foreach ($p in 'P1', 'P2', 'P3', 'P4') {
        $rows = @($SlaResult | Where-Object Priority -eq $p)
        [pscustomobject]@{
            Priority = $p; Tickets = $rows.Count
            Met = @($rows | Where-Object Status -eq 'Met').Count
            Breached = @($rows | Where-Object Status -eq 'Breached').Count
            Running = @($rows | Where-Object Status -eq 'Running').Count
        }
    }
    $byCategory = @($Ticket | Group-Object Category | Sort-Object Name | ForEach-Object {
            [pscustomobject]@{ Category = $_.Name; Tickets = $_.Count }
        })
    [pscustomobject]@{
        Tickets          = $SlaResult.Count
        Closed           = $closed.Count
        WithinSla        = $met.Count
        Breached         = @($SlaResult | Where-Object Status -eq 'Breached').Count
        WithinSlaPercent = $percent
        TargetPercent    = $TargetPercent
        TargetMet        = if ($null -eq $percent) { $null } else { $percent -ge $TargetPercent }
        ByPriority       = @($byPriority)
        ByCategory       = $byCategory
    }
}

# ================================================================== exercise data

function ConvertTo-TcWorkLog {
    <#
    .SYNOPSIS
        Splits an exercise work log ('step || step || step') into its steps.
    .EXAMPLE
        ConvertTo-TcWorkLog 'Scope: one user || Lease: none'
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([AllowEmptyString()][AllowNull()][string]$Text)
    if (-not $Text) { return @() }
    return @($Text -split '\s*\|\|\s*' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function Test-TcExerciseTicket {
    <#
    .SYNOPSIS
        Validates exercise-ticket rows against the helpdesk configuration and the employee list; returns PASS/FAIL rows.
    .EXAMPLE
        Test-TcExerciseTicket -Ticket $rows -Category $cats -SlaTable $slas -Username (Import-Csv employees.csv).Username
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Ticket,
        [Parameter(Mandatory)][object[]]$Category,
        [Parameter(Mandatory)][object[]]$SlaTable,
        [Parameter(Mandatory)][string[]]$Username,
        [string[]]$Channel = @('phone', 'email', 'web', 'walk-up', 'teams'),
        [string[]]$Type = @('Incident', 'Service request', 'Change', 'Question')
    )
    $seen = @{}
    foreach ($t in $Ticket) {
        $problems = New-Object System.Collections.Generic.List[string]
        if ($t.Ref -notmatch '^EX-\d{2}$') { $problems.Add("ref '$($t.Ref)' is not EX-nn") }
        if ($seen.ContainsKey($t.Ref)) { $problems.Add('duplicate ref') }
        $seen[$t.Ref] = $true
        if ($t.Requester -notin $Username) { $problems.Add("requester '$($t.Requester)' is not in employees.csv") }
        if ($t.Channel -notin $Channel) { $problems.Add("channel '$($t.Channel)' unknown") }
        if ($t.Type -notin $Type) { $problems.Add("type '$($t.Type)' unknown") }
        if ($t.Category -notin @($Category.Category)) { $problems.Add("category '$($t.Category)' not in categories.csv") }
        try {
            $code = Get-TcPriorityCode ([string]$t.Priority)
            if ($code -notin @($SlaTable.Priority)) { $problems.Add("priority $code has no SLA") }
        } catch { $problems.Add($_.Exception.Message) }
        foreach ($field in 'Title', 'Report', 'WorkLog', 'Resolution', 'Evidence') {
            if (-not $t.$field) { $problems.Add("$field is empty") }
        }
        $status = if ($problems.Count) { 'FAIL' } else { 'PASS' }
        [pscustomobject]@{ Check = 'Exercise ticket'; Target = $t.Ref; Status = $status; Detail = ($problems -join '; ') }
    }
}

# ================================================================== Zammad payloads

function ConvertTo-TcZammadCalendar {
    <#
    .SYNOPSIS
        Converts a TechCorp business calendar to the body of a Zammad /api/v1/calendars request.
    .EXAMPLE
        ConvertTo-TcZammadCalendar -Calendar $cal -Name 'TechCorp Athens'
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][object]$Calendar,
        [Parameter(Mandatory)][string]$Name
    )
    $keys = 'sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat'
    $hours = [ordered]@{}
    foreach ($i in 1, 2, 3, 4, 5, 6, 0) {
        $h = $Calendar.Hours[$i]
        if ($h) {
            $hours[$keys[$i]] = @{ active = $true; timeframes = @(, @($h.Start.ToString('hh\:mm'), $h.End.ToString('hh\:mm'))) }
        } else {
            $hours[$keys[$i]] = @{ active = $false; timeframes = @(, @('09:00', '17:00')) }
        }
    }
    $holidays = [ordered]@{}
    foreach ($d in @($Calendar.Holidays.Keys | Sort-Object)) {
        $holidays[$d] = @{ active = $true; summary = $Calendar.Holidays[$d] }
    }
    @{
        name            = $Name
        timezone        = $Calendar.TimeZoneId
        business_hours  = $hours
        public_holidays = $holidays
        default         = $true
        ical_url        = ''
    }
}

function ConvertTo-TcZammadSla {
    <#
    .SYNOPSIS
        Converts one SLA row to the body of a Zammad /api/v1/slas request (condition: ticket priority is ...).
    .EXAMPLE
        ConvertTo-TcZammadSla -Sla $row -PriorityId 5 -CalendarId 2
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][object]$Sla,
        [Parameter(Mandatory)][int]$PriorityId,
        [Parameter(Mandatory)][int]$CalendarId
    )
    @{
        name                = "TechCorp $($Sla.Name)"
        calendar_id         = $CalendarId
        first_response_time = [int]$Sla.FirstResponseMinutes
        solution_time       = [int]$Sla.SolutionMinutes
        condition           = @{ 'ticket.priority_id' = @{ operator = 'is'; value = @([string]$PriorityId) } }
    }
}

function ConvertTo-TcZammadUser {
    <#
    .SYNOPSIS
        Converts an employees.csv row to the body of a Zammad /api/v1/users request (customer role).
    .EXAMPLE
        Import-Csv employees.csv | ForEach-Object { ConvertTo-TcZammadUser $_ -Domain techcorp.example }
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][object]$Employee,
        [Parameter(Mandatory)][string]$Domain,
        [string]$Organization = 'TechCorp Solutions'
    )
    @{
        login        = "$($Employee.Username)@$Domain"
        email        = "$($Employee.Username)@$Domain"
        firstname    = $Employee.FirstName
        lastname     = $Employee.LastName
        department   = $Employee.Department
        note         = "$($Employee.EmployeeID) - $($Employee.JobTitle) - laptop $($Employee.AssetTag)"
        organization = $Organization
        roles        = @('Customer')
        active       = $true
    }
}

function ConvertTo-TcZammadArticleType {
    <#
    .SYNOPSIS
        Maps a TechCorp intake channel to a Zammad article type that never sends anything out (phone or web).
    .EXAMPLE
        ConvertTo-TcZammadArticleType walk-up   # phone
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Channel)
    switch ($Channel) {
        { $_ -in 'phone', 'walk-up' } { return 'phone' }
        { $_ -in 'email', 'web', 'teams' } { return 'web' }
        default { throw "Unknown channel '$Channel'." }
    }
}

function New-TcZammadTicketPayload {
    <#
    .SYNOPSIS
        Builds the body of a Zammad /api/v1/tickets request for an exercise ticket, the user's report as the first article.
    .EXAMPLE
        New-TcZammadTicketPayload -Ticket $row -CustomerId 12 -PriorityId 5 -Group 'Service Desk'
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][object]$Ticket,
        [Parameter(Mandatory)][int]$CustomerId,
        [Parameter(Mandatory)][int]$PriorityId,
        [Parameter(Mandatory)][string]$Group,
        [switch]$WithCategory
    )
    $tags = @('exercise', $Ticket.Ref.ToLowerInvariant(), "channel-$($Ticket.Channel)", ($Ticket.Type.ToLowerInvariant() -replace '\s+', '-'))
    if ($Ticket.Scenario) { $tags += $Ticket.Scenario.ToLowerInvariant() }
    $body = @{
        title       = $Ticket.Title
        group       = $Group
        customer_id = $CustomerId
        priority_id = $PriorityId
        state       = 'open'
        tags        = ($tags -join ',')
        article     = @{
            subject      = $Ticket.Title
            body         = "$($Ticket.Report)`n`n(Received by $($Ticket.Channel); exercise $($Ticket.Ref), scenario $($Ticket.Scenario).)"
            type         = ConvertTo-TcZammadArticleType $Ticket.Channel
            sender       = 'Customer'
            internal     = $false
            content_type = 'text/plain'
        }
    }
    if ($WithCategory) { $body['category'] = $Ticket.Category }
    return $body
}

# ================================================================== I/O

function Invoke-TcZammadRequest {
    <#
    .SYNOPSIS
        Calls the Zammad REST API with a token (the only network call in this module; tests mock it).
    .DESCRIPTION
        The token is passed in by the caller (from $env:TC_ZAMMAD_TOKEN) and never logged.
    .EXAMPLE
        Invoke-TcZammadRequest -BaseUrl http://localhost:8080 -Token $env:TC_ZAMMAD_TOKEN -Path '/api/v1/groups'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$Token,
        [Parameter(Mandatory)][string]$Path,
        [ValidateSet('GET', 'POST', 'PUT', 'DELETE')][string]$Method = 'GET',
        [object]$Body
    )
    $params = @{
        Uri         = $BaseUrl.TrimEnd('/') + $Path
        Method      = $Method
        Headers     = @{ Authorization = "Token token=$Token" }
        ContentType = 'application/json; charset=utf-8'
        ErrorAction = 'Stop'
    }
    if ($PSBoundParameters.ContainsKey('Body')) {
        $params['Body'] = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Body -Depth 12 -Compress))
    }
    # Windows PowerShell 5.1 emits a JSON array as ONE object; assigning and re-emitting unrolls it on both editions.
    $response = Invoke-RestMethod @params
    $response
}

# ================================================================== report

function ConvertTo-TcMarkdownCell {
    <#
    .SYNOPSIS
        Makes a value safe for a Markdown table cell (pipes escaped, line breaks removed, $null as a dash).
    .EXAMPLE
        ConvertTo-TcMarkdownCell 'a | b'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][object]$Value)
    if ($null -eq $Value -or "$Value" -eq '') { return '-' }
    if ($Value -is [datetime]) { return $Value.ToString('yyyy-MM-dd HH:mm') }
    return ("$Value" -replace '\r?\n', ' ' -replace '\|', '\|').Trim()
}

function Format-TcDuration {
    <#
    .SYNOPSIS
        Formats minutes as '45 min', '3 h 20 min' or '2 d 1 h' (business days of -DayMinutes).
    .EXAMPLE
        Format-TcDuration 200   # 3 h 20 min
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][object]$Minutes, [int]$DayMinutes = 540)
    if ($null -eq $Minutes) { return '-' }
    $m = [int][math]::Round([double]$Minutes)
    if ($m -lt 60) { return "$m min" }
    if ($m -lt $DayMinutes) {
        $rest = $m % 60
        return $(if ($rest) { '{0} h {1} min' -f [math]::Floor($m / 60), $rest } else { '{0} h' -f ($m / 60) })
    }
    $days = [math]::Floor($m / $DayMinutes); $hours = [math]::Floor(($m % $DayMinutes) / 60)
    return $(if ($hours) { "$days d $hours h" } else { "$days d" })
}

Export-ModuleMember -Function @(
    'Get-TcTimeZone', 'ConvertTo-TcUtcDateTime', 'ConvertTo-TcLocalDateTime',
    'New-TcBusinessCalendar', 'Get-TcBusinessWindow', 'Get-TcBusinessMinute', 'Add-TcBusinessMinute',
    'Get-TcPriority', 'Get-TcPriorityCode', 'Get-TcTicketSla', 'Get-TcHelpdeskKpi',
    'ConvertTo-TcWorkLog', 'Test-TcExerciseTicket',
    'ConvertTo-TcZammadCalendar', 'ConvertTo-TcZammadSla', 'ConvertTo-TcZammadUser', 'ConvertTo-TcZammadArticleType',
    'New-TcZammadTicketPayload', 'Invoke-TcZammadRequest', 'ConvertTo-TcMarkdownCell', 'Format-TcDuration'
)
