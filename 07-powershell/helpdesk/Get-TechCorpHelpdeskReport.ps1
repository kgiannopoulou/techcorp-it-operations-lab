<#
.SYNOPSIS
    Builds the helpdesk SLA report: exports the exercise tickets from Zammad (or reads an earlier export) and measures each one against the TechCorp SLAs.

.DESCRIPTION
    Milestone 11. Two modes:

      Live (default): reads every ticket tagged "exercise" from the Zammad API,
      with its articles, and writes the export -CsvPath (one row per ticket,
      times in UTC).
      Offline (-InputCsv): reads such an export - this is how CI re-checks the
      committed evidence without a helpdesk.

    Then, for every ticket, the SLA is measured independently of Zammad with
    TechCorp.Helpdesk (business hours Mon-Fri 08:30-17:30 Europe/Athens,
    Greek public holidays, priorities-slas.csv) and compared with Zammad's own
    SLA calculation (first_response_in_min / close_in_min). The Markdown report
    -MarkdownPath lists the KPIs (within-SLA % vs the 90 % target), the results
    by priority and category, and one line per ticket linked to its scenario
    and to the evidence of the technical work.

    Exit code: 0 all tickets within SLA and both clocks agree, 1 a ticket still
    running, 2 a breach or a disagreement.

.PARAMETER InputCsv
    Re-use an export instead of calling the API.

.PARAMETER Now
    Reference time for tickets that are still open (default: now). Injectable for tests.

.EXAMPLE
    $env:TC_ZAMMAD_TOKEN = Read-Host 'Zammad API token'
    ./07-powershell/helpdesk/Get-TechCorpHelpdeskReport.ps1

.EXAMPLE
    ./07-powershell/helpdesk/Get-TechCorpHelpdeskReport.ps1 -InputCsv ./16-reports/helpdesk/tickets.csv -MarkdownPath ./output/helpdesk-report.md
#>
[CmdletBinding()]
param(
    [string]$BaseUrl = 'http://localhost:8080',
    [string]$Token = $env:TC_ZAMMAD_TOKEN,
    [string]$InputCsv,
    [string]$CsvPath,
    [string]$MarkdownPath,
    [datetime]$Now = (Get-Date).ToUniversalTime(),
    [double]$ToleranceMinutes = 1
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Helpdesk/TechCorp.Helpdesk.psd1') -Force

$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$config = Join-Path $root '06-helpdesk/ticketing-system/config'
$reportDir = Join-Path $root '16-reports/helpdesk'
if (-not $CsvPath) { $CsvPath = Join-Path $reportDir 'tickets.csv' }
if (-not $MarkdownPath) { $MarkdownPath = Join-Path $reportDir 'exercise-report.md' }
$CsvPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CsvPath)
$MarkdownPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($MarkdownPath)

$slas = @(Import-Csv (Join-Path $config 'priorities-slas.csv') -Encoding UTF8)
$exercise = @(Import-Csv (Join-Path $config 'exercise-tickets.csv') -Encoding UTF8)
$calendar = New-TcBusinessCalendar -Hours (Import-Csv (Join-Path $config 'business-hours.csv')) -Holidays (Import-Csv (Join-Path $config 'public-holidays.csv') -Encoding UTF8)
$tz = Get-TcTimeZone $calendar.TimeZoneId

function Format-Utc($Value) {
    $d = ConvertTo-TcUtcDateTime $Value
    if ($null -eq $d) { return '' }
    return $d.ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [Globalization.CultureInfo]::InvariantCulture)
}

# ---------------------------------------------------------------- collect
$source = 'Zammad API'
if ($InputCsv) {
    $rows = @(Import-Csv $InputCsv -Encoding UTF8)
    $source = "export $(Split-Path -Leaf $InputCsv)"
} else {
    if (-not $Token) { throw 'No API token: pass -Token, set $env:TC_ZAMMAD_TOKEN, or use -InputCsv.' }
    $api = @{ BaseUrl = $BaseUrl; Token = $Token }
    $all = @(Invoke-TcZammadRequest @api -Path '/api/v1/tickets?per_page=500&expand=true')
    $rows = foreach ($t in ($all | Sort-Object { [int]$_.number })) {
        $tags = @((Invoke-TcZammadRequest @api -Path "/api/v1/tags?object=Ticket&o_id=$($t.id)").tags)
        if ($tags -notcontains 'exercise') { continue }
        $ref = @($tags | Where-Object { $_ -match '^ex-\d{2}$' } | ForEach-Object { $_.ToUpperInvariant() })[0]
        $articles = @(Invoke-TcZammadRequest @api -Path "/api/v1/ticket_articles/by_ticket/$($t.id)")
        $ex = @($exercise | Where-Object Ref -eq $ref)
        [pscustomobject][ordered]@{
            Ref                   = $ref
            Number                = $t.number
            Title                 = $t.title
            Customer              = $t.customer
            Channel               = (@($tags | Where-Object { $_ -like 'channel-*' }) -replace '^channel-', '') -join ''
            Type                  = if ($ex) { $ex[0].Type } else { '' }
            Category              = if ($t.PSObject.Properties['category']) { $t.category } else { '' }
            Priority              = $t.priority
            Group                 = $t.group
            State                 = $t.state
            Owner                 = $t.owner
            CreatedUtc            = Format-Utc $t.created_at
            FirstResponseUtc      = Format-Utc $t.first_response_at
            ClosedUtc             = Format-Utc $t.close_at
            ZammadFirstResponseMin = $t.first_response_in_min
            ZammadCloseMin        = $t.close_in_min
            Articles              = $articles.Count
            PublicReplies         = @($articles | Where-Object { $_.sender -eq 'Agent' -and -not $_.internal }).Count
            InternalNotes         = @($articles | Where-Object { $_.internal }).Count
            Scenario              = if ($ex) { $ex[0].Scenario } else { '' }
            Evidence              = if ($ex) { $ex[0].Evidence } else { '' }
        }
    }
    $rows = @($rows)
    $dir = Split-Path -Parent $CsvPath
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $rows | Export-Csv -LiteralPath $CsvPath -NoTypeInformation -Encoding UTF8
}
if ($rows.Count -eq 0) { throw "No exercise tickets found in the $source." }

# ---------------------------------------------------------------- measure
$nowLocal = ConvertTo-TcLocalDateTime $Now -TimeZone $tz
$results = foreach ($r in $rows) {
    $ticket = [pscustomobject]@{
        Number        = $r.Number
        Priority      = $r.Priority
        Created       = ConvertTo-TcLocalDateTime $r.CreatedUtc -TimeZone $tz
        FirstResponse = ConvertTo-TcLocalDateTime $r.FirstResponseUtc -TimeZone $tz
        Solved        = ConvertTo-TcLocalDateTime $r.ClosedUtc -TimeZone $tz
    }
    $sla = Get-TcTicketSla -Ticket $ticket -SlaTable $slas -Calendar $calendar -Now $nowLocal
    $agree = $true
    foreach ($pair in @(@($r.ZammadFirstResponseMin, $sla.FirstResponseMinutes, $r.FirstResponseUtc), @($r.ZammadCloseMin, $sla.SolutionMinutes, $r.ClosedUtc))) {
        if ($pair[2] -and "$($pair[0])" -ne '' -and [math]::Abs([double]$pair[0] - [double]$pair[1]) -gt $ToleranceMinutes) { $agree = $false }
    }
    $sla | Add-Member -NotePropertyName Ref -NotePropertyValue $r.Ref -PassThru |
        Add-Member -NotePropertyName ClocksAgree -NotePropertyValue $agree -PassThru |
        Add-Member -NotePropertyName Row -NotePropertyValue $r -PassThru
}
$results = @($results)
$kpi = Get-TcHelpdeskKpi -SlaResult $results -Ticket $rows

# ---------------------------------------------------------------- report
function Get-ScenarioLink([string]$Id) {
    if (-not $Id) { return '-' }
    $file = @(Get-ChildItem (Join-Path $root '14-scenarios') -Recurse -Filter "$($Id.ToLowerInvariant())-*.md")
    if ($file.Count -eq 1) {
        $rel = $file[0].FullName.Substring($root.Length).TrimStart('\', '/') -replace '\\', '/'
        return "[$Id](../../$rel)"
    }
    $changeDocs = @{
        'NET-CHG-003' = '02-network-infrastructure/firewall/firewall-rules.md#change-net-chg-003'
        'PB-01'       = '08-cybersecurity/incident-response/playbooks/pb-01-phishing-reported.md'
    }
    if ($changeDocs.ContainsKey($Id)) { return "[$Id](../../$($changeDocs[$Id]))" }
    return $Id
}
$c = { param($v) ConvertTo-TcMarkdownCell $v }
$yes = { param($b) if ($null -eq $b) { 'running' } elseif ($b) { 'met' } else { '**breached**' } }

$md = New-Object System.Collections.Generic.List[string]
$overall = if (@($results | Where-Object { $_.Status -eq 'Breached' -or -not $_.ClocksAgree }).Count) { 'FAIL' } elseif (@($results | Where-Object Status -eq 'Running').Count) { 'WARN' } else { 'PASS' }
$md.Add('# Helpdesk Exercise Report - Milestone 11')
$md.Add('')
$md.Add('| Field | Value |')
$md.Add('|---|---|')
$md.Add('| Document ID | HD-RPT-001 |')
$md.Add("| Tickets | $($rows.Count) exercise tickets, source: $source |")
$md.Add("| Within SLA | **$($kpi.WithinSla) / $($kpi.Closed) ($($kpi.WithinSlaPercent) %)** - target $($kpi.TargetPercent) % |")
$md.Add("| SLA clocks | Zammad and TechCorp.Helpdesk agree on $(@($results | Where-Object ClocksAgree).Count) / $($results.Count) tickets (tolerance $ToleranceMinutes min) |")
$md.Add("| Result | **$overall** |")
$md.Add('| Generated by | `07-powershell/helpdesk/Get-TechCorpHelpdeskReport.ps1` - do not edit by hand |')
$md.Add('')
$md.Add('## What this proves - and what it does not')
$md.Add('')
$md.Add('- **Proves:** the helpdesk is built from the repository (`Initialize-TechCorpHelpdesk.ps1`), every ticket followed the [ticketing process](../../06-helpdesk/ticketing-process/ticketing-process.md) - report, acknowledgement, work log as internal notes, resolution, closure - and the SLA clock (business hours, Greek public holidays) is calculated the same way by Zammad and by the tested PowerShell module.')
$md.Add('- **The technical work is real and linked:** every ticket points to the evidence of the work it records (container network lab, restore drill, phishing triage).')
$md.Add('- **Does not prove:** real response times. The tickets were recorded in one sitting by `Invoke-TechCorpHelpdeskExercise.ps1`, so the times below are minutes or seconds; the employees are fictional and cannot confirm a fix.')
$md.Add('')
$md.Add('## SLA by priority')
$md.Add('')
$md.Add('| Priority | First response | Resolution | Tickets | Met | Breached | Running |')
$md.Add('|---|---|---|---:|---:|---:|---:|')
foreach ($p in $kpi.ByPriority) {
    $s = @($slas | Where-Object Priority -eq $p.Priority)[0]
    $md.Add("| $($s.Name) | $(Format-TcDuration $s.FirstResponseMinutes) | $(Format-TcDuration $s.SolutionMinutes) | $($p.Tickets) | $($p.Met) | $($p.Breached) | $($p.Running) |")
}
$md.Add('')
$md.Add('Business time = Mon-Fri 08:30-17:30 Europe/Athens without public holidays; 1 business day = 9 h.')
$md.Add('')
$md.Add('## Tickets by category')
$md.Add('')
$md.Add('| Category | Tickets |')
$md.Add('|---|---:|')
foreach ($cat in $kpi.ByCategory) { $md.Add("| $(& $c $cat.Category) | $($cat.Tickets) |") }
$md.Add('')
$md.Add('## Tickets')
$md.Add('')
$md.Add('| Ref | Ticket | Title | Requester | Channel | Priority | Opened (Athens) | First response | Resolution | SLA | Scenario | Evidence |')
$md.Add('|---|---|---|---|---|---|---|---|---|---|---|---|')
foreach ($r in $results) {
    $row = $r.Row
    $evidence = if ($row.Evidence) { "[$(Split-Path -Leaf (($row.Evidence -split '#')[0]))](../../$($row.Evidence))" } else { '-' }
    $first = "$(Format-TcDuration $r.FirstResponseMinutes) ($(& $yes $r.FirstResponseMet))"
    $solve = "$(Format-TcDuration $r.SolutionMinutes) ($(& $yes $r.SolutionMet))"
    $md.Add("| $($r.Ref) | #$($row.Number) | $(& $c $row.Title) | $(& $c ($row.Customer -replace '@.*$', '')) | $(& $c $row.Channel) | $(& $c $row.Priority) | $(& $c $r.Created) | $first | $solve | $($r.Status) | $(Get-ScenarioLink $row.Scenario) | $evidence |")
}
$md.Add('')
$md.Add('## Ticket records')
$md.Add('')
$md.Add('| Ref | Group | Category | Type | State | Articles | Public replies | Internal notes (work log) | Zammad first response / close (business min) |')
$md.Add('|---|---|---|---|---|---:|---:|---:|---|')
foreach ($r in $results) {
    $row = $r.Row
    $md.Add("| $($r.Ref) | $(& $c $row.Group) | $(& $c $row.Category) | $(& $c $row.Type) | $(& $c $row.State) | $($row.Articles) | $($row.PublicReplies) | $($row.InternalNotes) | $(& $c $row.ZammadFirstResponseMin) / $(& $c $row.ZammadCloseMin) |")
}
$md.Add('')
$md.Add('Raw export: [tickets.csv](tickets.csv).')

$dir = Split-Path -Parent $MarkdownPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
[IO.File]::WriteAllText($MarkdownPath, (($md -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))

foreach ($r in $results) {
    $status = if ($r.Status -eq 'Breached' -or -not $r.ClocksAgree) { 'FAIL' } elseif ($r.Status -eq 'Running') { 'WARN' } else { 'PASS' }
    [pscustomobject]@{ Check = 'Ticket SLA'; Target = "$($r.Ref) #$($r.Number)"; Status = $status; Detail = "$($r.Priority) $($r.Status), clocks agree: $($r.ClocksAgree)" }
}
exit $(switch ($overall) { 'PASS' { 0 } 'WARN' { 1 } default { 2 } })
