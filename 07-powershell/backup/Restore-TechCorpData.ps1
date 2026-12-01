<#
.SYNOPSIS
    Restores files or folders from a TechCorp backup snapshot into a new folder,
    proves every file by its SHA-256 and reports the restore time (RTO).

.DESCRIPTION
    RP-01 (single file / folder) and RP-06 (ransomware) in one script:

      - the snapshot is chosen by -SnapshotId, or as the newest complete and
        NOT suspicious snapshot of -Job taken before -Before (the time the
        damage started) - a snapshot that already contains encrypted files is
        never picked automatically;
      - -Include limits the restore ('Departments/Finance', '*.xlsx');
      - the destination must be a new or empty folder unless -Force: restore
        next to the damaged data, let the owner check a sample, then swap
        (PB-04 step 3). Restoring over the original source needs -Force AND
        -ReplaceOriginal;
      - objects that are damaged on the primary repository are read from
        -FallbackRepository (the offsite copy) by their hash.

    Writes a restore record (CSV) for the ticket and the restore-test log.
    Exit code 0 = everything restored and verified, 2 = something failed.

.EXAMPLE
    .\Restore-TechCorpData.ps1 -Repository \\TC-NAS01\backup\files -Job BJ-04-TC-FS01 -Before '2027-03-15 13:10' -Include 'Departments/Sales' -Destination D:\Restore\INC-2027-0007 -Ticket INC-2027-0007

.EXAMPLE
    ./Restore-TechCorpData.ps1 -Repository ./output/backup-repo -SnapshotId LAB-Share-20270315-110000 -Include 'Company/Holiday plan.docx' -Destination ./output/restore -WhatIf
#>
[CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Before')]
param(
    [Parameter(Mandatory)][string]$Repository,
    [Parameter(Mandatory, ParameterSetName = 'Id')][string]$SnapshotId,
    [Parameter(Mandatory, ParameterSetName = 'Before')][string]$Job,
    [Parameter(ParameterSetName = 'Before')][datetime]$Before = [datetime]::MaxValue,
    [Parameter(Mandatory)][string]$Destination,
    [string[]]$Include = @(),
    [string]$FallbackRepository,
    [ValidatePattern('^[A-Z]{2,4}-\d{4}-\d{4}$')][string]$Ticket,
    [switch]$Force,
    [switch]$ReplaceOriginal,
    [string]$OutputFolder = (Join-Path (Get-Location) 'output/restores'),
    [datetime]$Now = (Get-Date)
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Admin/TechCorp.Admin.psd1') -Force
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Backup/TechCorp.Backup.psd1') -Force

if ($PSCmdlet.ParameterSetName -eq 'Id') {
    $snap = @(Get-TcBackupSnapshot -Repository $Repository -Id $SnapshotId)
    if ($snap.Count -ne 1) { throw "Snapshot $SnapshotId not found in $Repository" }
    $snap = $snap[0]
    if ($snap.Suspicious) { Write-Warning "Snapshot $SnapshotId is flagged suspicious ($($snap.Anomaly)) - restoring it on explicit request" }
}
else {
    $all = @(Get-TcBackupSnapshot -Repository $Repository -Job $Job)
    $snap = Find-TcRestorePoint -Snapshot $all -Before $Before
    if (-not $snap) { throw "No complete, clean snapshot of job $Job before $Before" }
    $skipped = @($all | Where-Object { $_.Time -lt $Before -and $_.Time -gt $snap.Time })
    if ($skipped.Count -gt 0) { Write-Warning ("Skipped newer snapshot(s) that are suspicious or partial: {0}" -f (@($skipped.Id) -join ', ')) }
}

$destFull = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$sourceFull = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($snap.Source)
if ($destFull.TrimEnd('\', '/') -eq $sourceFull.TrimEnd('\', '/') -and -not ($Force -and $ReplaceOriginal)) {
    throw "Destination is the original folder $($snap.Source). Restore to a new folder first; to overwrite in place use -Force -ReplaceOriginal."
}
if ((Test-Path -LiteralPath $destFull) -and -not $Force -and @(Get-ChildItem -LiteralPath $destFull -Force).Count -gt 0) {
    throw "Destination $destFull is not empty. Use a new folder (or -Force to merge)."
}

$scope = if ($Include.Count -gt 0) { $Include -join ', ' } else { 'everything' }
if (-not $PSCmdlet.ShouldProcess($destFull, "Restore $scope from $($snap.Id) ($($snap.Time.ToString('yyyy-MM-dd HH:mm')))")) { return }

$restore = Restore-TcBackupSnapshot -Repository $Repository -SnapshotId $snap.Id -Destination $destFull -Include $Include -FallbackRepository $FallbackRepository -Force:$Force -Confirm:$false
$manifest = @(Get-TcBackupManifest -Repository $Repository -SnapshotId $snap.Id)
if ($Include.Count -gt 0) {
    $manifest = @($manifest | Where-Object { $p = $_.Path; @($Include | Where-Object { $p -like $_.Replace('\', '/') -or $p -like ($_.Replace('\', '/').TrimEnd('/') + '/*') }).Count -gt 0 })
}
$check = Test-TcRestoredData -Path $destFull -Manifest $manifest

$results = New-Object System.Collections.Generic.List[object]
$results.Add((New-TcResult 'Restore' $snap.Id $(if ($restore.Failed -eq 0) { 'PASS' } else { 'FAIL' }) ('{0} restored, {1} already correct, {2} from the fallback copy, {3} failed; {4:N1} MB in {5} s' -f $restore.Restored, $restore.Unchanged, $restore.FromFallback, $restore.Failed, ($restore.Bytes / 1MB), $restore.Seconds)))
foreach ($p in @($restore.Problems | Select-Object -First 10)) { $results.Add((New-TcResult 'Restore' $snap.Id 'FAIL' $p)) }
$verifyStatus = if ($check.Missing + $check.Different -eq 0) { 'PASS' } else { 'FAIL' }
$results.Add((New-TcResult 'Verify' $destFull $verifyStatus ('{0}/{1} files match the snapshot hashes{2}' -f $check.Verified, $check.Expected, $(if ($check.Examples) { " - $($check.Examples)" } else { '' }))))

if (-not (Test-Path -LiteralPath $OutputFolder)) { New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null }
$record = [pscustomobject]@{
    Time          = $Now.ToString('yyyy-MM-dd HH:mm')
    Ticket        = $Ticket
    Repository    = $Repository
    SnapshotId    = $snap.Id
    RestorePoint  = $snap.Time.ToString('yyyy-MM-dd HH:mm')
    Scope         = $scope
    Destination   = $destFull
    Files         = $restore.Restored + $restore.Unchanged
    Verified      = $check.Verified
    FromFallback  = $restore.FromFallback
    Failed        = $restore.Failed + $check.Missing + $check.Different
    Seconds       = $restore.Seconds
    By            = [Environment]::UserName
}
$name = if ($Ticket) { "restore-$Ticket.csv" } else { 'restore-{0}.csv' -f $Now.ToString('yyyyMMdd-HHmmss') }
$record | Export-Csv -LiteralPath (Join-Path $OutputFolder $name) -NoTypeInformation -Encoding UTF8

$all = $results.ToArray()
foreach ($r in $all) { Write-Host ('{0,-5} {1,-8} {2}' -f $r.Status, $r.Check, $r.Detail) }
Write-Host "Restore point: $($snap.Id) - next: owner checks a sample, then swap the folders (RP-01 / RP-06)."
$all
exit (Get-TcExitCode -Result $all)
