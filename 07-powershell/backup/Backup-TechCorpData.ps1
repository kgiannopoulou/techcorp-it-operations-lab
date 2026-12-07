<#
.SYNOPSIS
    Runs a file backup job: new hash-verified snapshot of a folder, optional
    offsite copy, retention clean-up - one log line per step and an exit code.

.DESCRIPTION
    Uses the TechCorp.Backup engine (07-powershell/modules/TechCorp.Backup):
    content-addressed objects named by SHA-256, one manifest per snapshot,
    unchanged files not read again. With -JobId the source folder, job name
    and retention come from 09-backup-disaster-recovery/backup-strategy/backup-jobs.csv
    (BJ-04 = the TC-FS01 department shares); -Source / -Job run an ad-hoc job.

    Steps, in this order:
      1. Backup  -> snapshot <Job>-<yyyyMMdd-HHmmss> in -Repository
      2. Copy    -> with -CopyTo, every snapshot not yet in the second repository
                    (offsite copy, 3-2-1); objects are verified on arrival
      3. Retain  -> with -ApplyRetention, the job's GFS retention on -Repository
                    (the copy is never pruned here - it has its own lock period)

    PASS = complete snapshot; WARN = partial (unreadable files) or copy problems;
    FAIL = the snapshot looks like ransomware / mass deletion (Get-TcSnapshotAnomaly)
    or the backup failed. Exit code 0 / 1 / 2 for the scheduled task.

    Production runs the NAS backup suite for this job; this script is the
    lab implementation of the same job and what the restore drills use.

.EXAMPLE
    .\Backup-TechCorpData.ps1 -JobId BJ-04 -Repository \\TC-NAS01\backup\files -CopyTo \\TC-NAS01\offsite-staging\files -ApplyRetention

.EXAMPLE
    ./Backup-TechCorpData.ps1 -Source ./lab-share -Job LAB-Share -Repository ./output/backup-repo -WhatIf
#>
[CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Job')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Job')][ValidatePattern('^BJ-\d{2}$')][string]$JobId,
    [Parameter(ParameterSetName = 'Job')][string]$SourceOverride,
    [Parameter(Mandatory, ParameterSetName = 'AdHoc')][string]$Source,
    [Parameter(Mandatory, ParameterSetName = 'AdHoc')][string]$Job,
    [Parameter(ParameterSetName = 'AdHoc')][string]$Retention = 'D14;W8;M12',
    [Parameter(Mandatory)][string]$Repository,
    [string]$CopyTo,
    [switch]$ApplyRetention,
    [string[]]$Exclude = @('*.tmp', '*/~$*', '~$*', '*/Thumbs.db', 'Thumbs.db'),
    [string]$LogPath = (Join-Path (Get-Location) 'output/logs/backup.log'),
    [datetime]$Now = (Get-Date)
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Admin/TechCorp.Admin.psd1') -Force
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Backup/TechCorp.Backup.psd1') -Force

if ($PSCmdlet.ParameterSetName -eq 'Job') {
    $row = @(Import-TcData backup-jobs | Where-Object JobID -eq $JobId)
    if ($row.Count -ne 1) { throw "Job $JobId is not in backup-jobs.csv" }
    if ($row[0].LabMethod -notlike '*Backup-TechCorpData.ps1*') { throw "$JobId ($($row[0].Name)) is run by '$($row[0].Method)', not by this script" }
    $Job = '{0}-{1}' -f $JobId, $row[0].System
    $Source = if ($SourceOverride) { $SourceOverride } else { $row[0].Source }
    $Retention = $row[0].Retention
    $target = $JobId
}
else { $target = $Job }
$policy = ConvertFrom-TcRetention $Retention

$results = New-Object System.Collections.Generic.List[object]
Write-TcLog -Path $LogPath -Now $Now -Message "Backup $target ($Job): $Source -> $Repository" | Out-Null

$what = "Back up $Source to $Repository as job $Job" + $(if ($CopyTo) { ", copy to $CopyTo" } else { '' }) + $(if ($ApplyRetention) { ", apply retention $Retention" } else { '' })
if (-not $PSCmdlet.ShouldProcess($Repository, $what)) { return }
# module functions do not see this script's -WhatIf/-Confirm preference: the decision above covers the whole job
New-TcBackupRepository -Path $Repository -Name "TechCorp $Job" -Now $Now -Confirm:$false | Out-Null

try {
    $snap = Invoke-TcBackup -Repository $Repository -Source $Source -Job $Job -Exclude $Exclude -Now $Now -Confirm:$false
}
catch {
    Write-TcLog -Path $LogPath -Now $Now -Level ERROR -Message "Backup $target failed: $($_.Exception.Message)" | Out-Null
    $results.Add((New-TcResult 'Backup' $target 'FAIL' $_.Exception.Message))
    $snap = $null
}
if ($snap) {
    $detail = '{0}: {1} files, {2:N1} MB, {3} new object(s) ({4:N1} MB)' -f $snap.Id, $snap.Files, ($snap.Bytes / 1MB), $snap.NewObjects, ($snap.NewBytes / 1MB)
    if ($snap.Suspicious) {
        $results.Add((New-TcResult 'Backup' $target 'FAIL' "$detail - SUSPICIOUS: $($snap.Anomaly). Follow PB-04; do not restore from this snapshot"))
        Write-TcLog -Path $LogPath -Now $Now -Level ERROR -Message "Snapshot $($snap.Id) suspicious: $($snap.Anomaly)" | Out-Null
    }
    elseif ($snap.Status -ne 'Complete') {
        $results.Add((New-TcResult 'Backup' $target 'WARN' "$detail - $($snap.Errors) file(s) could not be read"))
        Write-TcLog -Path $LogPath -Now $Now -Level WARN -Message "Snapshot $($snap.Id) partial: $($snap.Errors) unreadable file(s)" | Out-Null
    }
    else {
        $results.Add((New-TcResult 'Backup' $target 'PASS' $detail))
        Write-TcLog -Path $LogPath -Now $Now -Level CHANGE -Message "Snapshot $detail" | Out-Null
    }
}

if ($CopyTo -and $snap) {
    try {
        $copy = Copy-TcBackupRepository -Source $Repository -Destination $CopyTo -Job $Job -Now $Now -Confirm:$false
        $status = if ($copy.Problems.Count -gt 0) { 'WARN' } else { 'PASS' }
        $text = '{0} snapshot(s), {1} object(s), {2:N1} MB copied to {3}' -f $copy.Snapshots, $copy.Objects, ($copy.Bytes / 1MB), $CopyTo
        if ($copy.Problems.Count -gt 0) { $text += ' - ' + (@($copy.Problems | Select-Object -First 3) -join '; ') }
        $results.Add((New-TcResult 'Copy' $target $status $text))
        Write-TcLog -Path $LogPath -Now $Now -Level $(if ($status -eq 'PASS') { 'CHANGE' } else { 'WARN' }) -Message "Copy: $text" | Out-Null
    }
    catch {
        $results.Add((New-TcResult 'Copy' $target 'FAIL' $_.Exception.Message))
        Write-TcLog -Path $LogPath -Now $Now -Level ERROR -Message "Copy failed: $($_.Exception.Message)" | Out-Null
    }
}

if ($ApplyRetention -and $snap) {
    $plan = @(Get-TcRetentionPlan -Snapshot @(Get-TcBackupSnapshot -Repository $Repository -Job $Job) -Daily $policy.Daily -Weekly $policy.Weekly -Monthly $policy.Monthly -MinimumAgeDays $policy.LockDays -Now $Now)
    $remove = @($plan | Where-Object Action -eq 'Remove' | ForEach-Object { $_.Id })
    if ($remove.Count -gt 0) {
        $r = Remove-TcBackupSnapshot -Repository $Repository -SnapshotId $remove -Prune -Confirm:$false
        $results.Add((New-TcResult 'Retention' $target 'PASS' ('{0}: {1} snapshot(s) removed, {2} object(s) / {3:N1} MB freed, {4} kept' -f $Retention, $r.Snapshots, $r.Objects, ($r.BytesFreed / 1MB), ($plan.Count - $remove.Count))))
        Write-TcLog -Path $LogPath -Now $Now -Level CHANGE -Message "Retention removed $($remove -join ', ')" | Out-Null
    }
    else { $results.Add((New-TcResult 'Retention' $target 'PASS' "$Retention`: nothing to remove ($($plan.Count) kept)")) }
}

$all = $results.ToArray()
foreach ($r in $all) { Write-Host ('{0,-5} {1,-10} {2}' -f $r.Status, $r.Check, $r.Detail) }
$all
exit (Get-TcExitCode -Result $all)
