<#
.SYNOPSIS
    Restore drill: builds a synthetic copy of the TC-FS01 shares, backs it up
    for four simulated days, then breaks it six ways and recovers each time -
    every restored file proven by SHA-256, data loss and restore time
    measured against the RPO/RTO targets.

.DESCRIPTION
    Everything happens inside -SandboxPath (a folder this script creates and
    marks; it refuses to clean any folder without its marker). Nothing outside
    the sandbox is read or changed except the repository CSVs.

    Setup (simulated clock, real files):
      share/        the department folders from 03-windows-server/file-services/folders.csv,
                    filled with seeded synthetic documents (same -Seed = same files)
      nas-primary/  primary backup repository (TC-NAS01)
      offsite/      offsite copy (cloud object storage) - copied nightly only
      Backups at D-3 19:00 (first), D-2 19:00, D-1 19:00 (each copied offsite),
      D 07:00 and D 11:00, with users' changes in between.

    Failure simulations (09-backup-disaster-recovery/restore-testing/failure-simulations.csv,
    rows with Automated = Yes):
      FS-01  a file is deleted                        -> single-file restore
      FS-02  a department folder is deleted           -> folder restore, swap
      FS-03  a workbook is saved over                 -> previous version restore
      FS-04  ransomware renames + encrypts Sales; the 15:00 backup captures it
                                                       -> backup flags the snapshot, restore
                                                          from the last clean point, swap
      FS-05  a backup object rots on the NAS           -> full verify finds it, repaired
                                                          from the offsite copy
      FS-06  site loss: file server AND NAS destroyed  -> whole share restored from offsite

    Each simulation is PASS only when the failure was detected, the restore
    verified (every expected file present, same hash, nothing extra), and the
    data loss / restore time are within the targets in failure-simulations.csv.

    Restore time is the real wall-clock time of the restore on this computer
    for the synthetic data (a few MB) - it proves the procedure, not the
    production throughput (see the DR plan for the production estimate).

    Writes CSV + HTML to -OutputFolder and, with -MarkdownPath, a report in
    the 16-reports format. Exit code 0 = all simulations PASS, 2 = any FAIL.

.EXAMPLE
    ./07-powershell/backup/Invoke-TechCorpRestoreDrill.ps1

.EXAMPLE
    .\Invoke-TechCorpRestoreDrill.ps1 -Date 2027-03-15 -MarkdownPath ..\..\16-reports\backup\restore-drill-2027-03-15.md
#>
[CmdletBinding()]
param(
    [string]$SandboxPath = (Join-Path (Get-Location) 'output/restore-drill'),
    [datetime]$Date = (Get-Date).Date,
    [ValidateRange(1, 1000000)][int]$Seed = 2027,
    [ValidateRange(5, 60)][int]$FilesPerFolder = 10,
    [string]$OutputFolder = (Join-Path (Get-Location) 'output/reports'),
    [string]$MarkdownPath,
    [switch]$KeepSandbox
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Admin/TechCorp.Admin.psd1') -Force
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Backup/TechCorp.Backup.psd1') -Force

$inv = [Globalization.CultureInfo]::InvariantCulture
$day = $Date.Date
$marker = '.techcorp-restore-drill'

# ------------------------------------------------------------------ sandbox
$SandboxPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($SandboxPath).TrimEnd([char]92, [char]47)
foreach ($keep in @($OutputFolder, $MarkdownPath) | Where-Object { $_ }) {
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($keep).TrimEnd([char]92, [char]47)
    if ($full -eq $SandboxPath -or $full.StartsWith($SandboxPath + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Output '$keep' is inside the sandbox $SandboxPath, which is deleted at the end - choose another folder."
    }
}
if (Test-Path -LiteralPath $SandboxPath) {
    if (-not (Test-Path -LiteralPath (Join-Path $SandboxPath $marker))) {
        throw "$SandboxPath exists and was not created by this script (no $marker file) - refusing to clean it."
    }
    Remove-Item -LiteralPath $SandboxPath -Recurse -Force
}
New-Item -ItemType Directory -Path $SandboxPath -Force | Out-Null
Set-Content -LiteralPath (Join-Path $SandboxPath $marker) -Value 'Created by Invoke-TechCorpRestoreDrill.ps1 - safe to delete.' -Encoding ASCII
$share = Join-Path $SandboxPath 'share'
$primary = Join-Path $SandboxPath 'nas-primary'
$offsite = Join-Path $SandboxPath 'offsite'
$restoreRoot = Join-Path $SandboxPath 'restore'
$quarantine = Join-Path $SandboxPath 'quarantine'
$job = 'BJ-04-TC-FS01'

$sims = @{}
foreach ($s in Import-TcData failure-simulations | Where-Object Automated -eq 'Yes') { $sims[$s.SimID] = $s }
foreach ($id in 'FS-01', 'FS-02', 'FS-03', 'FS-04', 'FS-05', 'FS-06') { if (-not $sims.ContainsKey($id)) { throw "failure-simulations.csv has no automated row $id" } }

# ------------------------------------------------------------------ synthetic share
$rng = New-Object System.Random $Seed
$words = @('budget', 'invoice', 'client', 'proposal', 'review', 'quarter', 'project', 'release', 'contract', 'meeting', 'forecast',
    'payroll', 'policy', 'ticket', 'roadmap', 'campaign', 'supplier', 'training', 'report', 'minutes', 'estimate', 'sprint')
$extensions = @('.docx', '.xlsx', '.pdf', '.pptx', '.txt', '.csv')

function Get-DrillText([int]$Bytes) {
    $sb = New-Object System.Text.StringBuilder
    while ($sb.Length -lt $Bytes) {
        $line = (1..12 | ForEach-Object { $words[$rng.Next($words.Count)] }) -join ' '
        [void]$sb.AppendLine("TechCorp synthetic document - $line - $($rng.Next(100000, 999999))")
    }
    return $sb.ToString()
}
function Write-DrillFile([string]$Path, [string]$Text) {
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}
function Get-ShareFile([string]$Folder) {
    $root = Join-Path $share $Folder
    return @(Get-ChildItem -LiteralPath $root -File | Sort-Object Name)
}

$folders = @(Import-TcData folders | ForEach-Object { $_.Folder.Replace('\', '/') })
foreach ($f in $folders) {
    $leaf = ($f.Split('/'))[-1]
    for ($i = 1; $i -le $FilesPerFolder; $i++) {
        $name = '{0} {1} {2:00}{3}' -f $leaf, $words[$rng.Next($words.Count)], $i, $extensions[$rng.Next($extensions.Count)]
        Write-DrillFile (Join-Path (Join-Path $share $f) $name) (Get-DrillText ($rng.Next(2, 40) * 1KB))
    }
}

function Invoke-DrillWork([int]$Changes, [int]$NewFiles, [int]$Deletes) {
    # a few hours of office work: edits, new files, deletions
    $all = @(Get-ChildItem -LiteralPath $share -Recurse -File | Sort-Object FullName)
    for ($i = 0; $i -lt $Changes; $i++) { $f = $all[$rng.Next($all.Count)]; Write-DrillFile $f.FullName (Get-DrillText ($rng.Next(2, 40) * 1KB)) }
    for ($i = 0; $i -lt $NewFiles; $i++) {
        $folder = $folders[$rng.Next($folders.Count)]
        Write-DrillFile (Join-Path (Join-Path $share $folder) ('new {0} {1}.docx' -f $words[$rng.Next($words.Count)], $rng.Next(1000, 9999))) (Get-DrillText ($rng.Next(2, 20) * 1KB))
    }
    $all = @(Get-ChildItem -LiteralPath $share -Recurse -File | Sort-Object FullName)
    for ($i = 0; $i -lt $Deletes; $i++) { Remove-Item -LiteralPath $all[$rng.Next($all.Count)].FullName -Force -ErrorAction SilentlyContinue }
}

# ------------------------------------------------------------------ four days of backups
New-TcBackupRepository -Path $primary -Name 'TC-NAS01 (drill)' -Now $day.AddDays(-3) -Confirm:$false | Out-Null
$schedule = @(
    @{ Time = $day.AddDays(-3).AddHours(19); Copy = $true; Work = @(0, 0, 0) }
    @{ Time = $day.AddDays(-2).AddHours(19); Copy = $true; Work = @(12, 4, 2) }
    @{ Time = $day.AddDays(-1).AddHours(19); Copy = $true; Work = @(12, 4, 2) }
    @{ Time = $day.AddHours(7); Copy = $false; Work = @(3, 1, 0) }
    @{ Time = $day.AddHours(11); Copy = $false; Work = @(8, 2, 1) }
)
$history = New-Object System.Collections.Generic.List[object]
foreach ($step in $schedule) {
    Invoke-DrillWork -Changes $step.Work[0] -NewFiles $step.Work[1] -Deletes $step.Work[2]
    $snap = Invoke-TcBackup -Repository $primary -Source $share -Job $job -Now $step.Time -Confirm:$false
    $copyText = ''
    if ($step.Copy) {
        $c = Copy-TcBackupRepository -Source $primary -Destination $offsite -Now $step.Time -Confirm:$false
        $copyText = "offsite +$($c.Objects) objects"
    }
    $history.Add([pscustomobject]@{ Snapshot = $snap.Id; Time = $snap.Time.ToString('yyyy-MM-dd HH:mm', $inv); Files = $snap.Files; NewObjects = $snap.NewObjects; MB = [math]::Round($snap.Bytes / 1MB, 2); Suspicious = $snap.Suspicious; Copy = $copyText })
}

$results = New-Object System.Collections.Generic.List[object]
function Add-DrillResult {
    param($Sim, [datetime]$Injected, [string]$Detected, $RestorePoint, [double]$Seconds, $Verify, [string]$Note = '')
    $rp = if ($RestorePoint -is [datetime]) { $RestorePoint } else { $RestorePoint.Time }
    $m = Measure-TcRecoveryObjective -FailureTime $Injected -RestorePointTime $rp -RecoveryMinutes ($Seconds / 60) -RpoHours ([double]$Sim.RpoHours) -RtoHours ([double]$Sim.RtoHours)
    $ok = $Detected -and $Verify.Match -and $m.Status -eq 'PASS'
    $results.Add([pscustomobject]@{
            SimID         = $Sim.SimID
            Simulation    = $Sim.Title
            Injected      = $Injected.ToString('ddd HH:mm', $inv)
            Detected      = $(if ($Detected) { $Detected } else { 'NOT detected' })
            RestorePoint  = $(if ($RestorePoint -is [datetime]) { '(no restore point needed)' } else { $RestorePoint.Id })
            DataLossHours = $m.DataLossHours
            RpoHours      = $m.RpoHours
            RestoreSec    = [math]::Round($Seconds, 2)
            RtoHours      = $m.RtoHours
            Verified      = ('{0}/{1}' -f $Verify.Verified, $Verify.Expected)
            Status        = $(if ($ok) { 'PASS' } else { 'FAIL' })
            Note          = $(if ($Verify.Examples) { "$Note $($Verify.Examples)".Trim() } else { $Note })
        })
}
function Test-DrillFile([string]$Root, [object[]]$Rows) {
    # verify only the given manifest rows (single-file restores)
    $bad = @($Rows | Where-Object {
            $p = $Root; foreach ($part in $_.Path.Split('/')) { $p = Join-Path $p $part }
            -not (Test-Path -LiteralPath $p) -or (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() -ne $_.Sha256
        })
    [pscustomobject]@{ Expected = $Rows.Count; Verified = $Rows.Count - $bad.Count; Match = $bad.Count -eq 0; Examples = (@($bad | ForEach-Object { $_.Path }) -join '; ') }
}
function Get-DrillSnapshot { @(Get-TcBackupSnapshot -Repository $primary -Job $job) }

# ------------------------------------------------------------------ FS-01 deleted file
$t = $day.AddHours(11).AddMinutes(20)
$victim = (Get-ShareFile 'Company')[0]
$rel = 'Company/' + $victim.Name
Remove-Item -LiteralPath $victim.FullName -Force
$detected = if (-not (Test-Path -LiteralPath $victim.FullName)) { "user ticket: '$($victim.Name)' gone" } else { '' }
$point = Find-TcRestorePoint -Snapshot (Get-DrillSnapshot) -Before $t
$r = Restore-TcBackupSnapshot -Repository $primary -SnapshotId $point.Id -Destination $share -Include $rel -Confirm:$false
$rows = @(Get-TcBackupManifest -Repository $primary -SnapshotId $point.Id | Where-Object Path -eq $rel)
Add-DrillResult $sims['FS-01'] $t $detected $point $r.Seconds (Test-DrillFile $share $rows) 'restored in place (file did not exist)'

# ------------------------------------------------------------------ FS-02 deleted folder
$t = $day.AddHours(11).AddMinutes(40)
$folder = 'Departments/HR'
Remove-Item -LiteralPath (Join-Path $share 'Departments/HR') -Recurse -Force
$detected = if (-not (Test-Path -LiteralPath (Join-Path $share 'Departments/HR'))) { 'HR: drive mapping shows empty folder' } else { '' }
$point = Find-TcRestorePoint -Snapshot (Get-DrillSnapshot) -Before $t
$target = Join-Path $restoreRoot 'FS-02'
$r = Restore-TcBackupSnapshot -Repository $primary -SnapshotId $point.Id -Destination $target -Include $folder -Confirm:$false
$manifest = @(Get-TcBackupManifest -Repository $primary -SnapshotId $point.Id)
$v = Test-TcRestoredData -Path $target -Manifest $manifest -Prefix $folder
Move-Item -LiteralPath (Join-Path $target 'Departments/HR') -Destination (Join-Path $share 'Departments/HR')
$v2 = Test-TcRestoredData -Path $share -Manifest $manifest -Prefix $folder
Add-DrillResult $sims['FS-02'] $t $detected $point $r.Seconds $(if ($v.Match) { $v2 } else { $v }) 'restored to a new folder, verified, swapped in'

# ------------------------------------------------------------------ FS-03 saved over
$t = $day.AddHours(12).AddMinutes(5)
$victim = (Get-ShareFile 'Departments/Finance')[0]
$rel = 'Departments/Finance/' + $victim.Name
$before = (Get-FileHash -LiteralPath $victim.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
Write-DrillFile $victim.FullName 'Sheet1 cleared by mistake and saved.'
$detected = if ((Get-FileHash -LiteralPath $victim.FullName -Algorithm SHA256).Hash.ToLowerInvariant() -ne $before) { 'owner: totals gone after save' } else { '' }
$point = Find-TcRestorePoint -Snapshot (Get-DrillSnapshot) -Before $t
$target = Join-Path $restoreRoot 'FS-03'
$r = Restore-TcBackupSnapshot -Repository $primary -SnapshotId $point.Id -Destination $target -Include $rel -Confirm:$false
Copy-Item -LiteralPath (Join-Path $target $rel) -Destination $victim.FullName -Force
$rows = @(Get-TcBackupManifest -Repository $primary -SnapshotId $point.Id | Where-Object Path -eq $rel)
Add-DrillResult $sims['FS-03'] $t $detected $point $r.Seconds (Test-DrillFile $share $rows) 'previous version restored beside it, copied back after the owner checked it'

# ------------------------------------------------------------------ FS-04 ransomware
$t = $day.AddHours(13).AddMinutes(10)
$sales = Join-Path $share 'Departments/Sales'
foreach ($f in @(Get-ChildItem -LiteralPath $sales -Recurse -File)) {
    $junk = New-Object byte[] ([math]::Max(1024, [int]$f.Length))
    $rng.NextBytes($junk)
    [IO.File]::WriteAllBytes($f.FullName, $junk)          # contents unreadable ...
    Rename-Item -LiteralPath $f.FullName -NewName ($f.Name + '.locked')   # ... and renamed, like the real thing - no real malware
}
Write-DrillFile (Join-Path $sales 'READ_ME_TO_RESTORE_FILES.txt') 'Your files are locked. (Synthetic ransom note - TechCorp restore drill.)'
$infected = Invoke-TcBackup -Repository $primary -Source $share -Job $job -Now $day.AddHours(15) -Confirm:$false   # the scheduled 15:00 run
$history.Add([pscustomobject]@{ Snapshot = $infected.Id; Time = $infected.Time.ToString('yyyy-MM-dd HH:mm', $inv); Files = $infected.Files; NewObjects = $infected.NewObjects; MB = [math]::Round($infected.Bytes / 1MB, 2); Suspicious = $infected.Suspicious; Copy = '' })
$status = Get-TcBackupJobStatus -JobId $job -RpoHours 24 -Snapshot (Get-DrillSnapshot) -Now $day.AddHours(15).AddMinutes(5)
$detected = if ($infected.Suspicious -and $status.Status -eq 'FAIL') { "15:00 backup flagged: $($infected.Anomaly)" } else { '' }
$point = Find-TcRestorePoint -Snapshot (Get-DrillSnapshot) -Before $t
New-Item -ItemType Directory -Path $quarantine -Force | Out-Null
Move-Item -LiteralPath $sales -Destination (Join-Path $quarantine 'Sales-encrypted')     # evidence, not deleted
$target = Join-Path $restoreRoot 'FS-04'
$r = Restore-TcBackupSnapshot -Repository $primary -SnapshotId $point.Id -Destination $target -Include 'Departments/Sales' -Confirm:$false
$manifest = @(Get-TcBackupManifest -Repository $primary -SnapshotId $point.Id)
$v = Test-TcRestoredData -Path $target -Manifest $manifest -Prefix 'Departments/Sales'
Move-Item -LiteralPath (Join-Path $target 'Departments/Sales') -Destination $sales
$v2 = Test-TcRestoredData -Path $share -Manifest $manifest -Prefix 'Departments/Sales'
$locked = @(Get-ChildItem -LiteralPath $share -Recurse -File -Filter '*.locked').Count
if ($locked -gt 0) { $v2.Match = $false; $v2.Examples = "$locked .locked file(s) still in the share" }
Add-DrillResult $sims['FS-04'] $t $detected $point $r.Seconds $(if ($v.Match) { $v2 } else { $v }) "restore point chosen before the infection; $($infected.Id) kept as evidence, never restored"
$after = Invoke-TcBackup -Repository $primary -Source $share -Job $job -Now $day.AddHours(15).AddMinutes(30) -Confirm:$false
$history.Add([pscustomobject]@{ Snapshot = $after.Id; Time = $after.Time.ToString('yyyy-MM-dd HH:mm', $inv); Files = $after.Files; NewObjects = $after.NewObjects; MB = [math]::Round($after.Bytes / 1MB, 2); Suspicious = $after.Suspicious; Copy = 'after recovery' })

# ------------------------------------------------------------------ FS-05 bit rot on the NAS
$t = $day.AddHours(15).AddMinutes(40)
$first = @(Get-DrillSnapshot)[0]
$current = @(Get-TcBackupManifest -Repository $primary -SnapshotId $after.Id)
$unchanged = @(Get-TcBackupManifest -Repository $primary -SnapshotId $first.Id | Where-Object { $h = $_.Sha256; @($current | Where-Object Sha256 -eq $h).Count -gt 0 } | Sort-Object Path)
$rot = $unchanged[0]
$objectPath = Join-Path (Join-Path (Join-Path $primary 'objects') $rot.Sha256.Substring(0, 2)) $rot.Sha256
$bytes = [IO.File]::ReadAllBytes($objectPath)
for ($i = 0; $i -lt [math]::Min(16, $bytes.Length); $i++) { $bytes[$i] = $bytes[$i] -bxor 0xFF }
[IO.File]::WriteAllBytes($objectPath, $bytes)
$watch = [Diagnostics.Stopwatch]::StartNew()
$damage = @(Test-TcBackupObject -Repository $primary -Full)
$detected = if (@($damage | Where-Object { $_.Sha256 -eq $rot.Sha256 -and $_.Problem -eq 'Corrupt' }).Count -eq 1) { "weekly full verify: 1 corrupt object ($($rot.Path))" } else { '' }
$target = Join-Path $restoreRoot 'FS-05'
$r = Restore-TcBackupSnapshot -Repository $primary -SnapshotId $after.Id -Destination $target -Include $rot.Path -FallbackRepository $offsite -Confirm:$false
$repair = @(Repair-TcBackupObject -Repository $primary -From $offsite -Confirm:$false)
$watch.Stop()
$v = Test-DrillFile $target @($rot)
if ($r.FromFallback -ne 1 -or @($repair | Where-Object Result -eq 'Repaired').Count -ne 1 -or @(Test-TcBackupObject -Repository $primary -Full).Count -ne 0) { $v.Match = $false; $v.Examples = 'fallback restore or repair did not happen' }
Add-DrillResult $sims['FS-05'] $t $detected $t $watch.Elapsed.TotalSeconds $v 'file read from the offsite copy by hash; NAS object repaired; full verify clean'

# ------------------------------------------------------------------ FS-06 site loss
$t = $day.AddHours(16)
$lastPrimary = @(Get-DrillSnapshot)[-1]
Remove-Item -LiteralPath $share -Recurse -Force
Remove-Item -LiteralPath $primary -Recurse -Force
$detected = if (-not (Test-Path -LiteralPath $share) -and -not (Test-Path -LiteralPath $primary)) { 'TC-FS01 and TC-NAS01 unreachable (daily check FAIL)' } else { '' }
$point = Find-TcRestorePoint -Snapshot @(Get-TcBackupSnapshot -Repository $offsite -Job $job) -Before $t
$target = Join-Path $restoreRoot 'FS-06-new-server'
$r = Restore-TcBackupSnapshot -Repository $offsite -SnapshotId $point.Id -Destination $target -Confirm:$false
$v = Test-TcRestoredData -Path $target -Manifest @(Get-TcBackupManifest -Repository $offsite -SnapshotId $point.Id)
Add-DrillResult $sims['FS-06'] $t $detected $point $r.Seconds $v ("{0} files restored from the offsite copy (last night's copy); everything after {1} lost with the NAS - its newest snapshot was {2}" -f $v.Verified, $point.Time.ToString('ddd HH:mm', $inv), $lastPrimary.Id)

# ------------------------------------------------------------------ report
$all = $results.ToArray()
$snapshotsTable = $history.ToArray()
if (-not (Test-Path -LiteralPath $OutputFolder)) { New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null }
$base = Join-Path $OutputFolder ('restore-drill-{0}' -f $day.ToString('yyyy-MM-dd', $inv))
$all | Export-Csv -LiteralPath "$base.csv" -NoTypeInformation -Encoding UTF8
ConvertTo-TcHtmlReport -Title "Restore drill $($day.ToString('yyyy-MM-dd', $inv))" -Section ([ordered]@{
        'Failure simulations' = $all
        'Backups taken'       = $snapshotsTable
    }) | Set-Content -LiteralPath "$base.html" -Encoding UTF8

if ($MarkdownPath) {
    $md = New-Object System.Collections.Generic.List[string]
    $passed = @($all | Where-Object Status -eq 'PASS').Count
    $platform = if ($PSVersionTable.PSEdition -eq 'Core') { "PowerShell $($PSVersionTable.PSVersion) ($([Runtime.InteropServices.RuntimeInformation]::OSDescription))" } else { "Windows PowerShell $($PSVersionTable.PSVersion)" }
    $md.Add("# Restore Drill $($day.ToString('yyyy-MM-dd', $inv)): Synthetic File Share")
    $md.Add('')
    $md.Add('| Field | Value |')
    $md.Add('|---|---|')
    $md.Add("| Report ID | BCK-RPT-$($day.ToString('yyyyMMdd', $inv)) |")
    $md.Add('| Report type | Maintenance - restore test (BR-24) |')
    $md.Add("| Period / date | $($day.ToString('yyyy-MM-dd', $inv)) (simulated clock D-3 19:00 -> D 16:00) |")
    $md.Add('| Author | IT Specialist |')
    $md.Add('| Audience | Operations Manager |')
    $md.Add("| Generated by | ``Invoke-TechCorpRestoreDrill.ps1 -Seed $Seed -FilesPerFolder $FilesPerFolder`` on $platform |")
    $md.Add('')
    $md.Add('## Executive summary')
    $md.Add('')
    $md.Add("$passed of $($all.Count) failure simulations recovered within target. A synthetic copy of the TC-FS01 department shares was backed up on the job BJ-04 schedule, then broken six ways - deletion, overwrite, ransomware, backup corruption and loss of the whole site - and recovered with the restore scripts. Every restored file was proven by its SHA-256 hash against the backup manifest.")
    $md.Add('')
    $md.Add('**Scope and honesty note:** this drill ran on generated files on the author''s PC, not on the lab servers - it proves the backup data, the restore procedure and the RPO arithmetic, not production restore speed. Lab restores of VMs, AD and Microsoft 365 are logged separately when performed.')
    $md.Add('')
    $md.Add('## Metrics')
    $md.Add('')
    $md.Add('| Sim | Failure | Injected | Detected by | Restore point | Data loss (h) | RPO (h) | Restore (s) | RTO (h) | Files verified | Result |')
    $md.Add('|---|---|---|---|---|---:|---:|---:|---:|---:|---|')
    foreach ($x in $all) {
        $md.Add(('| {0} | {1} | {2} | {3} | `{4}` | {5} | {6} | {7} | {8} | {9} | {10} |' -f $x.SimID, $x.Simulation, $x.Injected, ($x.Detected -replace '\|', '/'), $x.RestorePoint,
                $x.DataLossHours.ToString($inv), $x.RpoHours.ToString($inv), $x.RestoreSec.ToString($inv), $x.RtoHours.ToString($inv), $x.Verified, $x.Status))
    }
    $md.Add('')
    $md.Add('## Details')
    $md.Add('')
    $md.Add('Backups taken by the drill (job BJ-04, primary repository = TC-NAS01, offsite copy nightly):')
    $md.Add('')
    $md.Add('| Snapshot | Time | Files | New objects | MB | Suspicious | Copy |')
    $md.Add('|---|---|---:|---:|---:|---|---|')
    foreach ($h in $snapshotsTable) { $md.Add(('| `{0}` | {1} | {2} | {3} | {4} | {5} | {6} |' -f $h.Snapshot, $h.Time, $h.Files, $h.NewObjects, $h.MB.ToString($inv), $(if ($h.Suspicious) { '**yes**' } else { 'no' }), $h.Copy)) }
    $md.Add('')
    $md.Add('Notes per simulation:')
    $md.Add('')
    foreach ($x in $all) { $md.Add("- **$($x.SimID)** - $($x.Note)") }
    $md.Add('')
    $md.Add('## Issues and risks')
    $md.Add('')
    $md.Add('| Issue / risk | Impact | Action | Owner |')
    $md.Add('|---|---|---|---|')
    $fs06 = @($all | Where-Object SimID -eq 'FS-06')[0]
    $md.Add("| Site loss (FS-06) lost $($fs06.DataLossHours.ToString($inv)) h of work against an RPO of $($fs06.RpoHours.ToString($inv)) h: the offsite copy runs only at night | A site loss late in the day comes close to the RPO | Second offsite copy at 13:00 on working days (BCK-CHG-004) | IT Specialist |")
    $md.Add('| Restore times are for a few MB of synthetic files | Says nothing about restoring 1 TB from the cloud | Production estimate in the DR plan; full VM restore in the lab (FS-09) | IT Specialist |')
    $md.Add('')
    $md.Add('## Recommendations / next steps')
    $md.Add('')
    $md.Add('1. Keep the drill in CI (every push) so a change to the backup engine that breaks a restore fails the build.')
    $md.Add('2. Perform the lab-only simulations (FS-07 ... FS-12) once the lab VMs exist and log them in `restore-test-log.csv`.')
    $md.Add('')
    $md.Add('## Attachments / evidence')
    $md.Add('')
    $md.Add('- Raw output: `output/reports/restore-drill-<date>.csv` and `.html` (git-ignored; regenerated by the command above)')
    $md.Add('- Simulations: [failure-simulations.csv](../../09-backup-disaster-recovery/restore-testing/failure-simulations.csv) - log: [restore-test-log.csv](../../09-backup-disaster-recovery/restore-testing/restore-test-log.csv)')
    $mdDir = Split-Path -Parent $MarkdownPath
    if ($mdDir -and -not (Test-Path -LiteralPath $mdDir)) { New-Item -ItemType Directory -Path $mdDir -Force | Out-Null }
    [IO.File]::WriteAllText($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($MarkdownPath), (($md.ToArray() -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding $false))
}

if (-not $KeepSandbox) { Remove-Item -LiteralPath $SandboxPath -Recurse -Force }

foreach ($x in $all) { Write-Host ('{0,-5} {1} {2,-48} loss {3,5} h / RPO {4} h  restore {5,6} s  verified {6}' -f $x.Status, $x.SimID, $x.Simulation, $x.DataLossHours, $x.RpoHours, $x.RestoreSec, $x.Verified) }
Write-Host ("Restore drill: {0}/{1} simulations PASS -> {2}.html" -f @($all | Where-Object Status -eq 'PASS').Count, $all.Count, $base)
$all
exit (Get-TcExitCode -Result $all)
