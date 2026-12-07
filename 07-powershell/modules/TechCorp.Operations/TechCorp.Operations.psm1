#Requires -Version 5.1
<#
    TechCorp.Operations - shared logic for the Milestone 12 scripts:
    availability monitoring that opens and closes helpdesk tickets, the
    maintenance calendar, and the licence register.

    Same rule as the other TechCorp modules: decisions are pure functions
    (unit tested without a network); Test-TcMonitorTarget is the only
    function that touches the network, and its tests use loopback listeners
    and reserved .invalid names.

    Windows PowerShell 5.1 and PowerShell 7, ASCII only, no credentials.
#>

Set-StrictMode -Version 3.0

# ================================================================== calendar

function Get-TcPatchTuesday {
    <#
    .SYNOPSIS
        Returns the second Tuesday of a month (Microsoft's monthly security release).
    .EXAMPLE
        Get-TcPatchTuesday -Year 2027 -Month 1   # 2027-01-12
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param([Parameter(Mandatory)][int]$Year, [Parameter(Mandatory)][ValidateRange(1, 12)][int]$Month)
    $first = Get-Date -Year $Year -Month $Month -Day 1 -Hour 0 -Minute 0 -Second 0 -Millisecond 0
    $offset = ([int][DayOfWeek]::Tuesday - [int]$first.DayOfWeek + 7) % 7
    $first.AddDays($offset + 7)
}

function Test-TcBusinessDay([datetime]$Date, [string[]]$Holiday) {
    $Date.DayOfWeek -ne 'Saturday' -and $Date.DayOfWeek -ne 'Sunday' -and $Date.ToString('yyyy-MM-dd') -notin $Holiday
}

function Get-TcNextBusinessDay([datetime]$Date, [string[]]$Holiday) {
    $d = $Date.Date
    while (-not (Test-TcBusinessDay $d $Holiday)) { $d = $d.AddDays(1) }
    $d
}

function Get-TcMaintenanceDate {
    <#
    .SYNOPSIS
        Expands maintenance-tasks.csv rows into dated occurrences between two dates, moved off weekends and public holidays.
    .DESCRIPTION
        Frequency / When:
          Daily                      every business day
          Weekly    Mon..Fri         that weekday
          Monthly   NN               day NN of the month
                    FirstBusinessDay first business day
                    PatchTuesday+N   N days after the second Tuesday
          Quarterly Mk-DD            day DD of month k (1-3) of each quarter
          Yearly    MM-DD            that date
        A date on a weekend or holiday moves to the next business day (the
        daily tasks simply skip it).
    .EXAMPLE
        Get-TcMaintenanceDate -Task (Import-Csv maintenance-tasks.csv) -From 2027-01-01 -To 2027-12-31 -Holiday $holidays
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object[]]$Task,
        [Parameter(Mandatory)][datetime]$From,
        [Parameter(Mandatory)][datetime]$To,
        [string[]]$Holiday = @()
    )
    $from = $From.Date; $to = $To.Date
    foreach ($t in $Task) {
        $dates = New-Object System.Collections.Generic.List[datetime]
        switch ($t.Frequency) {
            'Daily' {
                for ($d = $from; $d -le $to; $d = $d.AddDays(1)) { if (Test-TcBusinessDay $d $Holiday) { $dates.Add($d) } }
            }
            'Weekly' {
                $dow = [DayOfWeek]$(switch ($t.When) { 'Mon' { 1 } 'Tue' { 2 } 'Wed' { 3 } 'Thu' { 4 } 'Fri' { 5 } default { throw "$($t.Id): weekly 'When' must be Mon..Fri, not '$($t.When)'" } })
                $d = $from.AddDays(([int]$dow - [int]$from.DayOfWeek + 7) % 7)
                for (; $d -le $to; $d = $d.AddDays(7)) { $dates.Add((Get-TcNextBusinessDay $d $Holiday)) }
            }
            'Monthly' {
                $firstOfMonth = (Get-Date -Year $from.Year -Month $from.Month -Day 1).Date
                for ($m = $firstOfMonth; $m -le $to; $m = $m.AddMonths(1)) {
                    $d = if ($t.When -eq 'FirstBusinessDay') { $m }
                    elseif ($t.When -match '^PatchTuesday\+(\d+)$') { (Get-TcPatchTuesday -Year $m.Year -Month $m.Month).AddDays([int]$Matches[1]) }
                    elseif ($t.When -match '^\d{1,2}$' -and [int]$t.When -le 28) { $m.AddDays([int]$t.When - 1) }
                    else { throw "$($t.Id): monthly 'When' '$($t.When)' not understood" }
                    $dates.Add((Get-TcNextBusinessDay $d $Holiday))
                }
            }
            'Quarterly' {
                if ($t.When -notmatch '^M([1-3])-(\d{1,2})$') { throw "$($t.Id): quarterly 'When' must look like M1-15, not '$($t.When)'" }
                $k = [int]$Matches[1]; $day = [int]$Matches[2]
                for ($y = $from.Year; $y -le $to.Year; $y++) {
                    foreach ($q in 1, 4, 7, 10) { $dates.Add((Get-TcNextBusinessDay (Get-Date -Year $y -Month ($q + $k - 1) -Day $day).Date $Holiday)) }
                }
            }
            'Yearly' {
                if ($t.When -notmatch '^(\d{2})-(\d{2})$') { throw "$($t.Id): yearly 'When' must look like MM-DD, not '$($t.When)'" }
                $mm = [int]$Matches[1]; $dd = [int]$Matches[2]
                for ($y = $from.Year; $y -le $to.Year; $y++) { $dates.Add((Get-TcNextBusinessDay (Get-Date -Year $y -Month $mm -Day $dd).Date $Holiday)) }
            }
            default { throw "$($t.Id): unknown frequency '$($t.Frequency)'" }
        }
        foreach ($d in ($dates | Where-Object { $_ -ge $from -and $_ -le $to } | Sort-Object -Unique)) {
            [pscustomobject]@{ Date = $d; Id = $t.Id; Task = $t.Task; Frequency = $t.Frequency; Minutes = [int]$t.Minutes; Owner = $t.Owner; How = $t.How; Requirement = $t.Requirement }
        }
    }
}

# ================================================================== licences

function Get-TcLicenceDemand {
    <#
    .SYNOPSIS
        Works out how many licences a rule from software-licenses.csv needs, from the employee and hardware data.
    .DESCRIPTION
        Rules: employees | laptops | virtual-servers/2 (Windows Server
        Standard: one 16-core licence per two VMs) | tier:<DeviceTier> |
        inventory:<Category> | a plain number.
    .EXAMPLE
        Get-TcLicenceDemand -Rule 'virtual-servers/2' -Employee $emp -Inventory $inv   # 2
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)][string]$Rule,
        [Parameter(Mandatory)][object[]]$Employee,
        [Parameter(Mandatory)][object[]]$Inventory
    )
    $active = @($Inventory | Where-Object { $_.Status -ne 'Retired' })
    switch -Regex ($Rule) {
        '^\d+$' { return [int]$Rule }
        '^employees$' { return @($Employee).Count }
        '^laptops$' { return @($active | Where-Object Category -eq 'Laptop').Count }
        '^virtual-servers/2$' { return [int][math]::Ceiling(@($active | Where-Object Category -eq 'Virtual server').Count / 2) }
        '^tier:(.+)$' { $tier = $Matches[1]; return @($Employee | Where-Object DeviceTier -eq $tier).Count }
        '^inventory:(.+)$' { $cat = $Matches[1]; return @($active | Where-Object Category -eq $cat).Count }
        default { throw "Unknown licence demand rule '$Rule'." }
    }
}

function Test-TcLicenceCompliance {
    <#
    .SYNOPSIS
        Compares every licence in the register with the demand, flags renewals and works out the annual cost (BR-27, BR-31).
    .DESCRIPTION
        FAIL - fewer licences than needed (under-licensed, BR-27).
        WARN - a subscription with unused licences (paying for nothing), or a
               renewal within -RenewalWarnDays.
        PASS - otherwise. AnnualCost: monthly x 12, yearly x 1, one-off = 0
        (capex, not opex).
    .EXAMPLE
        Test-TcLicenceCompliance -Licence $lic -Employee $emp -Inventory $inv -Now 2027-11-01
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object[]]$Licence,
        [Parameter(Mandatory)][object[]]$Employee,
        [Parameter(Mandatory)][object[]]$Inventory,
        [datetime]$Now = (Get-Date),
        [int]$RenewalWarnDays = 90
    )
    foreach ($l in $Licence) {
        $need = Get-TcLicenceDemand -Rule $l.Demand -Employee $Employee -Inventory $Inventory
        $have = [int]$l.Purchased
        $unit = [double]$l.UnitCostEUR
        $annual = switch ($l.CostPeriod) { 'Month' { $unit * 12 * $have } 'Year' { $unit * $have } default { 0 } }
        $status = 'PASS'; $notes = New-Object System.Collections.Generic.List[string]
        if ($have -lt $need) { $status = 'FAIL'; $notes.Add("under-licensed: $have purchased, $need needed") }
        elseif ($have -gt $need -and $l.Type -eq 'Subscription') { $status = 'WARN'; $notes.Add("$($have - $need) unused - reduce at renewal") }
        else { $notes.Add("$have purchased, $need needed") }
        $renewal = $null
        if ($l.RenewalDate -and $l.RenewalDate -ne '-') {
            $renewal = [datetime]::ParseExact($l.RenewalDate, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
            $days = [int][math]::Floor(($renewal - $Now.Date).TotalDays)
            if ($days -lt 0) { $status = 'FAIL'; $notes.Add("renewal date $($l.RenewalDate) has passed") }
            elseif ($days -le $RenewalWarnDays) { if ($status -eq 'PASS') { $status = 'WARN' }; $notes.Add("renews in $days days ($($l.RenewalDate))") }
        }
        [pscustomobject]@{
            Check = 'Licence'; Target = "$($l.Id) $($l.Product)"; Status = $status; Detail = ($notes -join '; ')
            Purchased = $have; Needed = $need; AnnualCostEUR = [math]::Round($annual, 2); Renewal = $renewal
        }
    }
}

# ================================================================== monitoring

function Test-TcMonitorTarget {
    <#
    .SYNOPSIS
        Runs one availability check (Ping, Tcp, Http or Dns) with retries and returns up/down with the reason.
    .DESCRIPTION
        Ping  - ICMP echo to Target.
        Tcp   - TCP connect to Target:Port.
        Http  - GET Target; Expect = status code (default 200).
        Dns   - resolve Target; Expect = an address that must be in the answer.
        Retries = attempts before the target counts as down (one lost packet
        is not an outage). Cross-platform (.NET classes, no Windows-only cmdlets
        except Invoke-WebRequest).
    .EXAMPLE
        Test-TcMonitorTarget -Check ([pscustomobject]@{ Id = 'X'; Type = 'Tcp'; Target = 'tc-fs01'; Port = 445; Expect = ''; Retries = 2 })
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Check,
        [ValidateRange(100, 60000)][int]$TimeoutMs = 3000,
        [ValidateRange(0, 10000)][int]$RetryDelayMs = 500
    )
    $attempts = [math]::Max(1, [int]$Check.Retries)
    $detail = ''
    $sw = [Diagnostics.Stopwatch]::StartNew()
    for ($i = 1; $i -le $attempts; $i++) {
        try {
            switch ($Check.Type) {
                'Ping' {
                    $reply = (New-Object System.Net.NetworkInformation.Ping).Send($Check.Target, $TimeoutMs)
                    if ($reply.Status -eq 'Success') { $detail = "reply in $($reply.RoundtripTime) ms"; $ok = $true } else { $detail = "ping: $($reply.Status)"; $ok = $false }
                }
                'Tcp' {
                    $client = New-Object System.Net.Sockets.TcpClient
                    try {
                        $task = $client.ConnectAsync($Check.Target, [int]$Check.Port)
                        $done = $task.Wait($TimeoutMs)
                        $ok = $done -and $client.Connected
                        $detail = if ($ok) { "port $($Check.Port) open" } elseif ($done) { "port $($Check.Port) refused" } else { "port $($Check.Port) timed out after $TimeoutMs ms" }
                    }
                    finally { $client.Dispose() }
                }
                'Http' {
                    $expect = if ($Check.Expect) { [int]$Check.Expect } else { 200 }
                    $code = 0
                    try { $code = [int](Invoke-WebRequest -Uri $Check.Target -UseBasicParsing -TimeoutSec ([math]::Ceiling($TimeoutMs / 1000)) -MaximumRedirection 5).StatusCode }
                    catch {
                        $resp = $null
                        if ($_.Exception.PSObject.Properties['Response']) { $resp = $_.Exception.Response }
                        if ($resp) { $code = [int]$resp.StatusCode } else { throw }
                    }
                    $ok = $code -eq $expect
                    $detail = "HTTP $code" + $(if (-not $ok) { " (expected $expect)" } else { '' })
                }
                'Dns' {
                    $addresses = @([System.Net.Dns]::GetHostAddresses($Check.Target) | ForEach-Object { $_.IPAddressToString })
                    $ok = (-not $Check.Expect) -or ($Check.Expect -in $addresses)
                    $detail = "resolves to $($addresses -join ', ')" + $(if (-not $ok) { " (expected $($Check.Expect))" } else { '' })
                }
                default { throw "unknown check type '$($Check.Type)'" }
            }
        }
        catch {
            $ok = $false
            $msg = $_.Exception.GetBaseException().Message   # e.g. the SocketException inside an AggregateException
            $detail = "$($Check.Type.ToLowerInvariant()) error: $msg"
            if ($msg -like 'unknown check type*') { throw }
        }
        if ($ok) { break }
        if ($i -lt $attempts -and $RetryDelayMs) { Start-Sleep -Milliseconds $RetryDelayMs }
    }
    [pscustomobject]@{ Id = $Check.Id; Up = [bool]$ok; Detail = $detail; Attempts = $(if ($ok) { $i } else { $attempts }); ElapsedMs = [int]$sw.ElapsedMilliseconds }
}

function Get-TcMonitorAction {
    <#
    .SYNOPSIS
        Decides what the monitor does with the helpdesk: Open, Resolve, StillDown or None.
    .DESCRIPTION
        Down with no open ticket -> Open (one ticket per check, never a duplicate).
        Down with an open ticket -> StillDown (no new ticket, no noise).
        Up with an open ticket   -> Resolve (note + close).
        Up with no ticket        -> None.
    .EXAMPLE
        Get-TcMonitorAction -Up $false -HasOpenTicket $false   # Open
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][bool]$Up, [Parameter(Mandatory)][bool]$HasOpenTicket)
    if (-not $Up -and -not $HasOpenTicket) { 'Open' }
    elseif (-not $Up) { 'StillDown' }
    elseif ($HasOpenTicket) { 'Resolve' }
    else { 'None' }
}

function New-TcMonitorTicketPayload {
    <#
    .SYNOPSIS
        Builds the Zammad ticket body for a failed check: title [MON-nn], priority and group from the check, tags monitor + mon-nn.
    .EXAMPLE
        New-TcMonitorTicketPayload -Check $c -Result $r -CustomerId 3 -PriorityId 5 -Group 'Service Desk' -Now (Get-Date)
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Check,
        [Parameter(Mandatory)][pscustomobject]$Result,
        [Parameter(Mandatory)][int]$CustomerId,
        [Parameter(Mandatory)][int]$PriorityId,
        [Parameter(Mandatory)][string]$Group,
        [datetime]$Now = (Get-Date)
    )
    $kb = if ($Check.Kb -and $Check.Kb -ne '-') { " First steps: KB $($Check.Kb)." } else { '' }
    @{
        title       = Get-TcMonitorTicketTitle $Check
        group       = $Group
        customer_id = $CustomerId
        priority_id = $PriorityId
        state       = 'open'
        tags        = "monitor,$($Check.Id.ToLowerInvariant())"
        article     = @{
            subject      = Get-TcMonitorTicketTitle $Check
            body         = "Automatic alert $($Now.ToString('yyyy-MM-dd HH:mm')): $($Check.Type) check of $($Check.Target)$(if ($Check.Port) { ":$($Check.Port)" }) failed $($Result.Attempts) time(s) - $($Result.Detail).`nWhy it matters: $($Check.Purpose).$kb"
            type         = 'note'
            sender       = 'System'
            internal     = $false
            content_type = 'text/plain'
        }
    }
}

function Get-TcMonitorTicketTitle {
    <#
    .SYNOPSIS
        The ticket title for a check - '[MON-nn] <name> is down' - also used to find the check's open ticket.
    .EXAMPLE
        Get-TcMonitorTicketTitle ([pscustomobject]@{ Id = 'MON-06'; Name = 'TC-FS01 file shares (SMB)' })
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory, Position = 0)][pscustomobject]$Check)
    "[$($Check.Id)] $($Check.Name) is down"
}

Export-ModuleMember -Function Get-TcPatchTuesday, Get-TcMaintenanceDate, Get-TcLicenceDemand, Test-TcLicenceCompliance,
    Test-TcMonitorTarget, Get-TcMonitorAction, New-TcMonitorTicketPayload, Get-TcMonitorTicketTitle
