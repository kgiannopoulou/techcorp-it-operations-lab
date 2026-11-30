<#
.SYNOPSIS
    Security log review: collects the events that matter from the domain
    controllers and servers (or reads an export) and runs TechCorp's detection
    rules - password spray, brute force, lockouts, privileged group changes,
    cleared logs, new services, admin logons out of hours, tiering violations,
    Defender detections. Read-only.

.DESCRIPTION
    The daily part of 08-cybersecurity/security-logs/log-review.md.

    Live mode reads, from each -ComputerName, the last -Hours of:
      Security   4624 4625 4720 4728 4729 4732 4733 4740 4756 4757 4771 4776 1102 4697
      System     7045 104
      Microsoft-Windows-Windows Defender/Operational   1116 1117 1121 5001
    4624 (successful logon) is collected only for admin accounts - every
    Kerberos ticket would otherwise drown the report. Needs membership of
    "Event Log Readers" on each computer and the C-DomainControllers-Audit /
    C-AllComputers-Audit GPOs (without auditing there is nothing to read).

    -InputCsv instead reads events already flattened to the columns
    TimeCreated, Id, Computer, Account, Group, Member, Actor, SourceIp,
    Workstation, LogonType, Status, Detail (what -ExportCsv writes, and the
    format of the training sample in 08-cybersecurity/security-logs/samples).

    The rules and thresholds are in Get-TcSecurityFinding (TechCorp.Security)
    and unit tested. Output: security-events-<date>.csv/.html; exit code 0 =
    nothing found, 1 = warnings, 2 = at least one FAIL finding.

.EXAMPLE
    ./Get-TechCorpSecurityEventReport.ps1 -InputCsv ./08-cybersecurity/security-logs/samples/security-events-2027-w10.csv

.EXAMPLE
    .\Get-TechCorpSecurityEventReport.ps1 -ComputerName TC-DC01, TC-DC02, TC-FS01 -Hours 24 -ExportCsv .\output\events.csv
#>
[CmdletBinding(DefaultParameterSetName = 'Live')]
param(
    [Parameter(ParameterSetName = 'Live')][string[]]$ComputerName = @('TC-DC01', 'TC-DC02'),
    [Parameter(ParameterSetName = 'Live')][ValidateRange(1, 720)][int]$Hours = 24,
    [Parameter(ParameterSetName = 'Live')][string]$ExportCsv,
    [Parameter(Mandatory, ParameterSetName = 'Offline')][string]$InputCsv,
    [ValidateRange(1, 1440)][int]$WindowMinutes = 30,
    [ValidateRange(2, 1000)][int]$SprayAccounts = 5,
    [ValidateRange(2, 1000)][int]$BruteForceAttempts = 10,
    [string]$OutputFolder = (Join-Path (Get-Location) 'output/reports'),
    [datetime]$Now = (Get-Date)
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Admin/TechCorp.Admin.psd1') -Force
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Security/TechCorp.Security.psd1') -Force

$privileged = @(Import-TcData privileged-access | Where-Object Directory -eq 'AD' | ForEach-Object { $_.Group })
$collection = New-Object System.Collections.Generic.List[object]

if ($PSCmdlet.ParameterSetName -eq 'Offline') {
    $events = @(Import-Csv -LiteralPath $InputCsv -Encoding UTF8)
    $source = "export $InputCsv"
}
else {
    $start = $Now.AddHours(-$Hours)
    $queries = @(
        @{ LogName = 'Security'; Id = 4625, 4720, 4728, 4729, 4732, 4733, 4740, 4756, 4757, 4771, 4776, 1102, 4697 }
        @{ LogName = 'Security'; Id = 4624 }
        @{ LogName = 'System'; Id = 7045, 104 }
        @{ LogName = 'Microsoft-Windows-Windows Defender/Operational'; Id = 1116, 1117, 1121, 5001 }
    )
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($computer in $ComputerName) {
        foreach ($q in $queries) {
            $filter = @{ LogName = $q.LogName; Id = $q.Id; StartTime = $start }
            try {
                $raw = @(Get-WinEvent -ComputerName $computer -FilterHashtable $filter -ErrorAction Stop)
                $flat = @($raw | ForEach-Object { ConvertFrom-TcWinEvent -Xml $_.ToXml() })
                if ($q.Id -contains 4624 -and $q.Id.Count -eq 1) {
                    # successful logons: admin accounts only
                    $flat = @($flat | Where-Object { $_.Account -match '^(adm|wadm)-' -or $_.Account -eq 'Administrator' })
                }
                foreach ($f in $flat) { $list.Add($f) }
                $collection.Add((New-TcResult 'Collect' "$computer $($q.LogName)" 'PASS' "$($flat.Count) event(s)"))
            }
            catch {
                if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
                    $collection.Add((New-TcResult 'Collect' "$computer $($q.LogName)" 'PASS' '0 event(s)'))
                }
                else {
                    $collection.Add((New-TcResult 'Collect' "$computer $($q.LogName)" 'WARN' $_.Exception.Message))
                }
            }
        }
    }
    $events = $list.ToArray()
    $source = "$($ComputerName -join ', ') last $Hours h"
    if ($ExportCsv) {
        $dir = Split-Path -Parent $ExportCsv
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $events | Select-Object @{ n = 'TimeCreated'; e = { $_.TimeCreated.ToString('yyyy-MM-ddTHH:mm:ss') } }, Id, Computer, Account, Group, Member, Actor, SourceIp, Workstation, LogonType, Status, Detail |
            Export-Csv -LiteralPath $ExportCsv -NoTypeInformation -Encoding UTF8
    }
}

$findings = @(Get-TcSecurityFinding -SecurityEvent $events -PrivilegedGroup $privileged -WindowMinutes $WindowMinutes -SprayAccounts $SprayAccounts -BruteForceAttempts $BruteForceAttempts)
$findings = @($findings | Sort-Object @{ e = { @{ FAIL = 0; WARN = 1 }[$_.Status] } }, First)

if (-not (Test-Path -LiteralPath $OutputFolder)) { New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null }
$stamp = $Now.ToString('yyyy-MM-dd')
$csv = Join-Path $OutputFolder "security-events-$stamp.csv"
$html = Join-Path $OutputFolder "security-events-$stamp.html"
$findings | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
$byRule = @($findings | Group-Object Rule | Sort-Object Name | ForEach-Object { [pscustomobject]@{ Rule = $_.Name; Findings = $_.Count; Status = $_.Group[0].Status } })
$summary = @(
    [pscustomobject]@{ Item = 'Source'; Value = $source }
    [pscustomobject]@{ Item = 'Events read'; Value = @($events).Count }
    [pscustomobject]@{ Item = 'Findings (FAIL / WARN)'; Value = ('{0} / {1}' -f @($findings | Where-Object Status -eq 'FAIL').Count, @($findings | Where-Object Status -eq 'WARN').Count) }
    [pscustomobject]@{ Item = 'Spray / brute force thresholds'; Value = "$SprayAccounts accounts / $BruteForceAttempts attempts in $WindowMinutes min" }
)
$sections = [ordered]@{ 'Summary' = $summary; 'Findings by rule' = $byRule; 'Findings' = $findings }
if ($collection.Count) { $sections['Collection'] = $collection.ToArray() }
ConvertTo-TcHtmlReport -Title "Security event review $stamp" -Now $Now -Section $sections | Set-Content -LiteralPath $html -Encoding UTF8

foreach ($f in $findings) { Write-Host ('{0,-5} {1,-21} {2,-22} {3}' -f $f.Status, $f.Rule, $f.Target, $f.Detail) }
Write-Host ("{0} event(s), {1} finding(s) -> {2}" -f @($events).Count, $findings.Count, $html)
$findings
exit (Get-TcExitCode -Result (@($findings) + @($collection.ToArray())))
