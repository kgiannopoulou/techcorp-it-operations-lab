<#
.SYNOPSIS
    Availability monitor: runs the checks in monitoring-checks.csv and opens, keeps or closes one helpdesk ticket per failing check.

.DESCRIPTION
    Milestone 12. Every check (Ping, Tcp, Http, Dns) is tried -Retries times;
    then, per check:
      down, no open ticket   -> a ticket "[MON-nn] <name> is down" is opened in
                                Zammad with the check's priority and category group
      down, ticket open      -> nothing new (one ticket per outage, SC-HD-001)
      up, ticket open        -> internal note "recovered" and the ticket is closed
      up, no ticket          -> nothing
    Run it every 5 minutes as a scheduled task on a machine that is not one
    of the monitored servers (10-monitoring-maintenance/README.md).

    -NoTickets only reports (no helpdesk needed). -LogPath appends one CSV
    row per check and run - the availability history behind the monthly
    report. Output: Check/Target/Status/Detail rows; exit code 0 when every
    check is up, 2 when any is down.

.PARAMETER CheckPath
    Checks to run (default: 10-monitoring-maintenance/monitoring/monitoring-checks.csv).

.PARAMETER Token
    Zammad API token (default $env:TC_ZAMMAD_TOKEN).

.PARAMETER Customer
    Username the alert tickets are filed for (the IT Specialist).

.EXAMPLE
    ./07-powershell/maintenance/Invoke-TechCorpMonitor.ps1 -NoTickets

.EXAMPLE
    ./07-powershell/maintenance/Invoke-TechCorpMonitor.ps1 -CheckPath ./10-monitoring-maintenance/monitoring/lab/lab-checks.csv -LogPath ./16-reports/monitoring/monitor-log.csv
#>
#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$CheckPath,
    [string]$BaseUrl = 'http://localhost:8080',
    [string]$Token = $env:TC_ZAMMAD_TOKEN,
    [string]$Domain = 'techcorp.example',
    [string]$Customer = 'eren.yeager',
    [switch]$NoTickets,
    [string]$LogPath,
    [ValidateRange(100, 60000)][int]$TimeoutMs = 3000,
    [datetime]$Now = (Get-Date)
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0

$root = Resolve-Path (Join-Path $PSScriptRoot '../..')
Import-Module (Join-Path $root '07-powershell/modules/TechCorp.Operations/TechCorp.Operations.psd1') -Force
Import-Module (Join-Path $root '07-powershell/modules/TechCorp.Helpdesk/TechCorp.Helpdesk.psd1') -Force
if (-not $CheckPath) { $CheckPath = Join-Path $root '10-monitoring-maintenance/monitoring/monitoring-checks.csv' }
if (-not $NoTickets -and -not $Token) { throw 'No API token: pass -Token, set $env:TC_ZAMMAD_TOKEN, or use -NoTickets.' }

$checks = @(Import-Csv $CheckPath -Encoding UTF8)
$config = Join-Path $root '06-helpdesk/ticketing-system/config'
$groupOf = @{}
foreach ($c in @(Import-Csv (Join-Path $config 'categories.csv') -Encoding UTF8)) { $groupOf[$c.Category] = $c.Group }
$priorityName = @{}
foreach ($p in @(Import-Csv (Join-Path $config 'priorities-slas.csv') -Encoding UTF8)) { $priorityName[$p.Priority] = $p.Name }

$zammad = @{ BaseUrl = $BaseUrl; Token = $Token }
function Invoke-Api([string]$Path, [string]$Method = 'GET', $Body) {
    $p = @{ Path = $Path; Method = $Method } + $zammad
    if ($PSBoundParameters.ContainsKey('Body')) { $p['Body'] = $Body }
    Invoke-TcZammadRequest @p
}

$open = @{}
$customerId = 0; $priorityIds = @{}
if (-not $NoTickets) {
    foreach ($t in @(Invoke-Api '/api/v1/tickets?per_page=500&expand=true')) {
        if ($t.title -match '^\[([A-Z]+-\d+)\] ' -and $t.state -ne 'closed') { $open[$Matches[1]] = $t }
    }
    $email = "$Customer@$Domain".ToLowerInvariant()
    $me = @(Invoke-Api '/api/v1/users?per_page=500' | Where-Object { $_.email -and $_.email.ToLowerInvariant() -eq $email })
    if (-not $me) { throw "Customer $email not in Zammad - run Initialize-TechCorpHelpdesk.ps1 first." }
    $customerId = [int]$me[0].id
    foreach ($p in @(Invoke-Api '/api/v1/ticket_priorities?per_page=100')) { $priorityIds[$p.name] = [int]$p.id }
}

$results = New-Object System.Collections.Generic.List[object]
$log = New-Object System.Collections.Generic.List[object]
foreach ($c in $checks) {
    $r = Test-TcMonitorTarget -Check $c -TimeoutMs $TimeoutMs
    $ticket = if ($open.ContainsKey($c.Id)) { $open[$c.Id] } else { $null }
    $action = Get-TcMonitorAction -Up $r.Up -HasOpenTicket ([bool]$ticket)
    $note = ''
    if (-not $NoTickets) {
        switch ($action) {
            'Open' {
                if ($PSCmdlet.ShouldProcess("$($c.Id) $($c.Name)", "Open $($c.Priority) ticket")) {
                    $body = New-TcMonitorTicketPayload -Check $c -Result $r -CustomerId $customerId -PriorityId $priorityIds[$priorityName[$c.Priority]] -Group $groupOf[$c.Category] -Now $Now
                    $created = Invoke-Api '/api/v1/tickets' 'POST' $body
                    $note = "opened ticket #$($created.number)"
                }
            }
            'StillDown' { $note = "still down - ticket #$($ticket.number) already open" }
            'Resolve' {
                if ($PSCmdlet.ShouldProcess("ticket #$($ticket.number)", 'Add recovery note and close')) {
                    Invoke-Api '/api/v1/ticket_articles' 'POST' @{
                        ticket_id = [int]$ticket.id; internal = $true; type = 'note'; sender = 'System'; content_type = 'text/plain'
                        body = "Recovered $($Now.ToString('yyyy-MM-dd HH:mm')): $($r.Detail). Closed automatically by the monitor - add the root cause before the monthly report."
                    } | Out-Null
                    Invoke-Api "/api/v1/tickets/$($ticket.id)" 'PUT' @{ state = 'closed' } | Out-Null
                    $note = "recovered - closed ticket #$($ticket.number)"
                }
            }
        }
    }
    $detail = $r.Detail + $(if ($note) { " - $note" } else { '' })
    $results.Add([pscustomobject]@{ Check = "Monitor $($c.Id)"; Target = "$($c.Name)"; Status = $(if ($r.Up) { 'PASS' } else { 'FAIL' }); Detail = $detail })
    $log.Add([pscustomobject]@{ Time = $Now.ToString('yyyy-MM-dd HH:mm:ss'); Id = $c.Id; Name = $c.Name; Up = $r.Up; Attempts = $r.Attempts; ElapsedMs = $r.ElapsedMs; Detail = $r.Detail; Action = $(if ($NoTickets) { 'NoTickets' } else { $action }); Ticket = $note })
}

if ($LogPath) {
    $LogPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LogPath)
    $dir = Split-Path -Parent $LogPath
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $log | Export-Csv -LiteralPath $LogPath -NoTypeInformation -Encoding UTF8 -Append
}

$results
$down = @($results | Where-Object Status -eq 'FAIL').Count
Write-Verbose ("{0} checks, {1} down" -f $results.Count, $down)
if ($down) { $global:LASTEXITCODE = 2 } else { $global:LASTEXITCODE = 0 }
