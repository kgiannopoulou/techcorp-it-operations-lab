<#
.SYNOPSIS
    Works the helpdesk exercise tickets (exercise-tickets.csv) through Zammad: user report, acknowledgement, work log, resolution, closure.

.DESCRIPTION
    Milestone 11. Each row of 06-helpdesk/ticketing-system/config/exercise-tickets.csv
    is a support case whose technical work was really performed elsewhere in the
    lab (container network lab, restore drill, phishing triage script) - the
    Evidence column links to that proof. This script records the case the way
    the helpdesk process says it must be recorded:

      1. ticket created for the employee, the report as the first article
         (channel phone / e-mail / Teams / walk-up / web), priority from the
         impact x urgency matrix, category, group
      2. public acknowledgement (canned response "ack") = first response
      3. every diagnostic step as an internal note (the work log)
      4. public resolution + "resolved - please confirm" text
      5. state closed

    The rows are validated first (requester in employees.csv, category,
    priority, channel); nothing is created if one row is invalid. A ticket
    that already exists with the same title is skipped, so the script can be
    re-run. The employees are fictional and do not reply: closure follows the
    process rule "closes automatically after 3 working days without reply",
    shortened for the exercise and stated in the closing note.

.PARAMETER BaseUrl
    Zammad URL, default http://localhost:8080.

.PARAMETER Token
    API token. Default: $env:TC_ZAMMAD_TOKEN.

.PARAMETER Ref
    Only these exercise refs (e.g. EX-01, EX-05). Default: all rows.

.EXAMPLE
    ./07-powershell/helpdesk/Invoke-TechCorpHelpdeskExercise.ps1 -WhatIf

.EXAMPLE
    ./07-powershell/helpdesk/Invoke-TechCorpHelpdeskExercise.ps1 -Ref EX-06 | Format-Table
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$BaseUrl = 'http://localhost:8080',
    [string]$Token = $env:TC_ZAMMAD_TOKEN,
    [string]$Domain = 'techcorp.example',
    [string[]]$Ref,
    [string]$ExercisePath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Helpdesk/TechCorp.Helpdesk.psd1') -Force

if (-not $Token) { throw 'No API token: pass -Token or set $env:TC_ZAMMAD_TOKEN (see 06-helpdesk/ticketing-system/zammad.md).' }

$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$config = Join-Path $root '06-helpdesk/ticketing-system/config'
if (-not $ExercisePath) { $ExercisePath = Join-Path $config 'exercise-tickets.csv' }
$tickets = @(Import-Csv $ExercisePath -Encoding UTF8)
$categories = @(Import-Csv (Join-Path $config 'categories.csv') -Encoding UTF8)
$slas = @(Import-Csv (Join-Path $config 'priorities-slas.csv') -Encoding UTF8)
$canned = @(Import-Csv (Join-Path $config 'canned-responses.csv') -Encoding UTF8)
$employees = @(Import-Csv (Join-Path $root '00-company-overview/data/employees.csv') -Encoding UTF8)

$invalid = @(Test-TcExerciseTicket -Ticket $tickets -Category $categories -SlaTable $slas -Username $employees.Username | Where-Object Status -ne 'PASS')
if ($invalid) {
    $invalid | ForEach-Object { Write-Warning "$($_.Target): $($_.Detail)" }
    throw "$($invalid.Count) invalid exercise row(s) - nothing created."
}
$zammad = @{ BaseUrl = $BaseUrl; Token = $Token }
if ($Ref) { $tickets = @($tickets | Where-Object { $_.Ref -in $Ref }) }

function Invoke-Api([string]$Path, [string]$Method = 'GET', $Body) {
    $p = @{ Path = $Path; Method = $Method } + $zammad
    if ($PSBoundParameters.ContainsKey('Body')) { $p['Body'] = $Body }
    Invoke-TcZammadRequest @p
}
function Get-Canned([string]$Keyword, [object]$Employee, [string]$Number, [string]$Title) {
    $text = @($canned | Where-Object Keyword -eq $Keyword)[0].Content
    $text.Replace('#{ticket.customer.firstname}', $Employee.FirstName).Replace('#{ticket.number}', $Number).Replace('#{ticket.title}', $Title)
}
function Add-Article([int]$TicketId, [string]$Body, [bool]$Internal, [string]$Type = 'note') {
    Invoke-Api '/api/v1/ticket_articles' 'POST' @{
        ticket_id = $TicketId; body = $Body; type = $Type; internal = $Internal; sender = 'Agent'; content_type = 'text/plain'
    } | Out-Null
}

$me = Invoke-Api '/api/v1/users/me'
$priorityIds = @{}
foreach ($p in @(Invoke-Api '/api/v1/ticket_priorities?per_page=100')) { $priorityIds[$p.name] = [int]$p.id }
$userIds = @{}
foreach ($u in @(Invoke-Api '/api/v1/users?per_page=500')) { if ($u.email) { $userIds[$u.email.ToLowerInvariant()] = [int]$u.id } }
$existing = @(Invoke-Api '/api/v1/tickets?per_page=500')

foreach ($t in $tickets) {
    $employee = @($employees | Where-Object Username -eq $t.Requester)[0]
    $email = "$($t.Requester)@$Domain".ToLowerInvariant()
    $already = @($existing | Where-Object { $_.title -eq $t.Title })
    if ($already) {
        [pscustomobject]@{ Check = 'Exercise ticket'; Target = $t.Ref; Status = 'PASS'; Detail = "already recorded as #$($already[0].number)" }
        continue
    }
    if (-not $userIds.ContainsKey($email)) { throw "$($t.Ref): customer $email not in Zammad - run Initialize-TechCorpHelpdesk.ps1 first." }
    if (-not $priorityIds.ContainsKey($t.Priority)) { throw "$($t.Ref): priority '$($t.Priority)' not in Zammad - run Initialize-TechCorpHelpdesk.ps1 first." }
    $group = @($categories | Where-Object Category -eq $t.Category)[0].Group
    if (-not $PSCmdlet.ShouldProcess("$($t.Ref) '$($t.Title)' for $email", 'Create, work and close ticket')) { continue }

    $payload = New-TcZammadTicketPayload -Ticket $t -CustomerId $userIds[$email] -PriorityId $priorityIds[$t.Priority] -Group $group -WithCategory
    $payload['owner_id'] = $me.id
    $ticket = Invoke-Api '/api/v1/tickets' 'POST' $payload
    $id = [int]$ticket.id

    # replies to the user go back on the channel they used (phone / web) - Zammad counts those, not notes, as the first response
    $replyType = ConvertTo-TcZammadArticleType $t.Channel
    Add-Article $id (Get-Canned 'ack' $employee $ticket.number $t.Title) $false $replyType
    $steps = @(ConvertTo-TcWorkLog $t.WorkLog)
    for ($i = 0; $i -lt $steps.Count; $i++) {
        Add-Article $id ("Work log {0}/{1}: {2}" -f ($i + 1), $steps.Count, $steps[$i]) $true
    }
    Add-Article $id ("Resolution: {0}`n`nEvidence: {1}" -f $t.Resolution, $t.Evidence) $true
    Add-Article $id ("{0}`n`n{1}" -f $t.Resolution, (Get-Canned 'resolved' $employee $ticket.number $t.Title)) $false $replyType
    Add-Article $id 'Closed: exercise ticket - the requester is fictional and cannot confirm; per the process the ticket would close after 3 working days without a reply.' $true
    Invoke-Api "/api/v1/tickets/$id" 'PUT' @{ state = 'closed' } | Out-Null

    [pscustomobject]@{ Check = 'Exercise ticket'; Target = $t.Ref; Status = 'PASS'; Detail = "created and closed #$($ticket.number) ($($steps.Count) work-log steps)" }
}
