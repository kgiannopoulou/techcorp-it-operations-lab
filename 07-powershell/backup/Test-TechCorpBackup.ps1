<#
.SYNOPSIS
    Daily backup check: are the backups there, restorable, recent enough for
    the RPO, copied offsite - and is anything in them suspicious? Read-only.

.DESCRIPTION
    Checks, as PASS / WARN / FAIL rows:

      Repository   every snapshot in -Repository (and -CopyRepository) can be
                   restored: all objects present; with -Full every object is
                   re-hashed (weekly - finds silent corruption)
      Backup job   per job in the repository: last good snapshot vs the job's
                   RPO from backup-jobs.csv (BR-21), partial runs, and FAIL
                   when the newest snapshot is suspicious (ransomware / mass
                   deletion caught by the backup itself)
      Offsite copy per job: the newest snapshot in -CopyRepository is not older
                   than -CopyRpoHours (the copy runs nightly)
      Suite job    with -JobHistoryCsv (export of the NAS backup suite / M365
                   backup job history: JobID, EndTime, Result): every job in
                   backup-jobs.csv that this script does not run had a
                   successful run within its RPO

    Writes CSV + HTML to -OutputFolder. Exit code 0 / 1 / 2 (PASS / WARN / FAIL)
    for the daily check and monitoring.

.EXAMPLE
    .\Test-TechCorpBackup.ps1 -Repository \\TC-NAS01\backup\files -CopyRepository \\TC-NAS01\offsite-staging\files -JobHistoryCsv \\TC-NAS01\reports\job-history.csv

.EXAMPLE
    ./Test-TechCorpBackup.ps1 -Repository ./output/restore-drill/sandbox/nas-primary -Full -Now '2027-03-15 16:00'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repository,
    [string]$CopyRepository,
    [switch]$Full,
    [string]$JobHistoryCsv,
    [ValidateRange(1, 8760)][double]$DefaultRpoHours = 24,
    [ValidateRange(1, 8760)][double]$CopyRpoHours = 26,
    [string]$OutputFolder = (Join-Path (Get-Location) 'output/reports'),
    [datetime]$Now = (Get-Date)
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Admin/TechCorp.Admin.psd1') -Force
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Backup/TechCorp.Backup.psd1') -Force

$jobs = @(Import-TcData backup-jobs)
$results = New-Object System.Collections.Generic.List[object]

function Get-JobRpo([string]$JobName, [double]$Default) {
    if ($JobName -match '^(BJ-\d{2})-') {
        $row = @($jobs | Where-Object JobID -eq $Matches[1])
        if ($row.Count -eq 1) { return [double]$row[0].RpoHours }
    }
    return $Default
}

foreach ($r in Test-TcBackupRepository -Repository $Repository -Name 'primary' -Full:$Full) { $results.Add($r) }
$primaryOk = Test-Path -LiteralPath (Join-Path $Repository 'repository.json')
$copyOk = $false
if ($CopyRepository) {
    foreach ($r in Test-TcBackupRepository -Repository $CopyRepository -Name 'copy' -Full:$Full) { $results.Add($r) }
    $copyOk = Test-Path -LiteralPath (Join-Path $CopyRepository 'repository.json')
}

if ($primaryOk) {
    $snapshots = @(Get-TcBackupSnapshot -Repository $Repository)
    foreach ($group in @($snapshots | Group-Object Job)) {
        $results.Add((Get-TcBackupJobStatus -JobId $group.Name -RpoHours (Get-JobRpo $group.Name $DefaultRpoHours) -Snapshot @($group.Group) -Now $Now))
        if ($CopyRepository) {
            $copies = @(if ($copyOk) { Get-TcBackupSnapshot -Repository $CopyRepository -Job $group.Name })
            $c = Get-TcBackupJobStatus -JobId $group.Name -RpoHours $CopyRpoHours -Snapshot $copies -Now $Now
            $results.Add((New-TcResult 'Offsite copy' $group.Name $c.Status ($c.Detail -replace 'RPO', 'copy target')))
        }
    }
}

if ($JobHistoryCsv) {
    $history = @(Import-Csv -LiteralPath $JobHistoryCsv -Encoding UTF8)
    foreach ($j in $jobs | Where-Object { $_.LabMethod -notlike '*Backup-TechCorpData.ps1*' }) {
        $runs = @($history | Where-Object JobID -eq $j.JobID | ForEach-Object {
                [pscustomobject]@{ Time = (ConvertTo-TcDate $_.EndTime); Result = $_.Result }
            } | Sort-Object Time)
        $rpo = [double]$j.RpoHours
        $ok = @($runs | Where-Object Result -eq 'Success')
        if ($runs.Count -eq 0) { $results.Add((New-TcResult 'Suite job' "$($j.JobID) $($j.System)" 'FAIL' "no run in the job history - $($j.Name)")); continue }
        if ($ok.Count -eq 0) { $results.Add((New-TcResult 'Suite job' "$($j.JobID) $($j.System)" 'FAIL' "no successful run - last result $($runs[-1].Result)")); continue }
        $age = ($Now - $ok[-1].Time).TotalHours
        $text = '{0}: last success {1:yyyy-MM-dd HH:mm} ({2:N1} h ago, RPO {3} h)' -f $j.Name, $ok[-1].Time, $age, $rpo
        $status = if ($age -gt 1.5 * $rpo) { 'FAIL' } elseif ($age -gt $rpo -or $runs[-1].Result -ne 'Success') { 'WARN' } else { 'PASS' }
        if ($runs[-1].Result -ne 'Success') { $text += " - newest run: $($runs[-1].Result)" }
        $results.Add((New-TcResult 'Suite job' "$($j.JobID) $($j.System)" $status $text))
    }
}

$all = $results.ToArray()
if (-not (Test-Path -LiteralPath $OutputFolder)) { New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null }
$base = Join-Path $OutputFolder ('backup-check-{0}' -f $Now.ToString('yyyy-MM-dd'))
$all | Export-Csv -LiteralPath "$base.csv" -NoTypeInformation -Encoding UTF8
ConvertTo-TcHtmlReport -Title "Backup check $($Now.ToString('yyyy-MM-dd HH:mm'))" -Now $Now -Section ([ordered]@{
        'Findings'   = @($all | Where-Object Status -ne 'PASS')
        'All checks' = $all
    }) | Set-Content -LiteralPath "$base.html" -Encoding UTF8

foreach ($r in $all | Where-Object Status -ne 'PASS') { Write-Host ('{0,-5} {1,-12} {2,-30} {3}' -f $r.Status, $r.Check, $r.Target, $r.Detail) }
Write-Host ("Backup check: {0} check(s), {1} finding(s) -> {2}.html" -f $all.Count, @($all | Where-Object Status -ne 'PASS').Count, $base)
$all
exit (Get-TcExitCode -Result $all)
