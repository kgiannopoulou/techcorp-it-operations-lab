#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Unit tests for every function of the TechCorp.Backup module (Milestone 10).
# The rules are tested with objects; the engine is tested on real files in TestDrive.

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Backup/TechCorp.Backup.psd1') -Force

    function New-TestSnapshot([string]$Id, [datetime]$Time, [string]$Status = 'Complete', [switch]$Suspicious) {
        [pscustomobject]@{ Id = $Id; Job = 'T'; Time = $Time; Status = $Status; Suspicious = [bool]$Suspicious; Anomaly = $(if ($Suspicious) { 'test anomaly' } else { '' }); Errors = $(if ($Status -eq 'Partial') { 2 } else { 0 }) }
    }
    function New-TestRow([string]$Path, [string]$Sha256) { [pscustomobject]@{ Path = $Path; Length = 1; LastWriteUtcTicks = 1; Sha256 = $Sha256 } }
    function Set-TestFile([string]$Path, [string]$Text) {
        $dir = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        [IO.File]::WriteAllText($Path, $Text)
    }
    function Get-TestHash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
    function Get-TestObjectPath([string]$Repository, [string]$Sha256) { Join-Path (Join-Path (Join-Path $Repository 'objects') $Sha256.Substring(0, 2)) $Sha256 }
    function Undo-TestObject([string]$Path) {
        $b = [IO.File]::ReadAllBytes($Path); $b[0] = $b[0] -bxor 0xFF; [IO.File]::WriteAllBytes($Path, $b)
    }
    $T0 = [datetime]'2027-03-15T07:00:00'
}

Describe 'Compare-TcBackupManifest' {
    It 'reports added, removed and modified paths, sorted' {
        $ref = @((New-TestRow 'a.txt' '1'), (New-TestRow 'b.txt' '2'), (New-TestRow 'c.txt' '3'))
        $dif = @((New-TestRow 'a.txt' '1'), (New-TestRow 'b.txt' '9'), (New-TestRow 'd.txt' '4'))
        $c = @(Compare-TcBackupManifest -Reference $ref -Difference $dif)
        ($c | ForEach-Object { "$($_.Path)=$($_.Change)" }) -join ',' | Should -Be 'b.txt=Modified,c.txt=Removed,d.txt=Added'
    }
    It 'treats an empty reference as everything added' {
        @(Compare-TcBackupManifest -Reference @() -Difference @((New-TestRow 'a' '1'))).Change | Should -Be 'Added'
        @(Compare-TcBackupManifest -Reference @() -Difference @()).Count | Should -Be 0
    }
}

Describe 'Get-TcSnapshotAnomaly' {
    BeforeAll {
        $base = @(1..40 | ForEach-Object { New-TestRow ('Departments/Sales/doc{0:00}.docx' -f $_) "h$_" })
    }
    It 'is quiet for a first backup and for a normal day of edits' {
        (Get-TcSnapshotAnomaly -Previous @() -Current $base).Suspicious | Should -BeFalse
        $edited = @($base | ForEach-Object { if ($_.Path -like '*doc0[1-5]*') { New-TestRow $_.Path 'new' } else { $_ } })
        $a = Get-TcSnapshotAnomaly -Previous $base -Current $edited
        $a.Suspicious | Should -BeFalse
        $a.ModifiedOrRemoved | Should -Be 5
    }
    It 'flags five or more files with a ransomware extension' {
        $locked = @($base | Select-Object -First 5 | ForEach-Object { New-TestRow "$($_.Path).locked" 'x' }) + @($base | Select-Object -Skip 5)
        $a = Get-TcSnapshotAnomaly -Previous $base -Current $locked
        $a.Suspicious | Should -BeTrue
        $a.ExtensionHits | Should -Be 5
        $a.Reason | Should -Match 'ransomware extension'
    }
    It 'does not flag four renamed files on their own' {
        $locked = @($base | Select-Object -First 4 | ForEach-Object { New-TestRow "$($_.Path).encrypted" 'x' }) + @($base | Select-Object -Skip 4)
        (Get-TcSnapshotAnomaly -Previous $base -Current $locked).Suspicious | Should -BeFalse
    }
    It 'flags a ransom note that appears together with changed files' -ForEach @(
        @{ Note = 'Departments/Sales/READ_ME.txt' }
        @{ Note = 'Departments/Sales/HOW_TO_DECRYPT_FILES.html' }
        @{ Note = 'Company/restore-my-files.txt' }
    ) {
        $current = @($base | Select-Object -Skip 1) + (New-TestRow $Note 'n')
        $a = Get-TcSnapshotAnomaly -Previous $base -Current $current
        $a.Suspicious | Should -BeTrue
        $a.Reason | Should -Match 'ransom note'
    }
    It 'ignores a README that comes without any damage' {
        (Get-TcSnapshotAnomaly -Previous $base -Current (@($base) + (New-TestRow 'IT/README.txt' 'n'))).Suspicious | Should -BeFalse
    }
    It 'flags mass deletion or modification by ratio' {
        $a = Get-TcSnapshotAnomaly -Previous $base -Current @($base | Select-Object -First 20)
        $a.Suspicious | Should -BeTrue
        $a.ChangeRatio | Should -Be 0.5
        $a.Reason | Should -Match '50% of the previous files'
    }
    It 'needs a minimum number of changed files before the ratio counts' {
        $small = @($base | Select-Object -First 10)
        (Get-TcSnapshotAnomaly -Previous $small -Current @($small | Select-Object -First 5)).Suspicious | Should -BeFalse
    }
}

Describe 'ConvertFrom-TcRetention' {
    It 'parses the notation of backup-jobs.csv' {
        $r = ConvertFrom-TcRetention 'D14;W8;M12;L30'
        $r.Daily | Should -Be 14; $r.Weekly | Should -Be 8; $r.Monthly | Should -Be 12; $r.LockDays | Should -Be 30
        (ConvertFrom-TcRetention 'W12').Daily | Should -Be 0
    }
    It 'rejects bad or empty retention' -ForEach @(@{ T = 'D14;X2' }, @{ T = 'L30' }, @{ T = '14' }, @{ T = 'D0' }) {
        { ConvertFrom-TcRetention $T } | Should -Throw
    }
}

Describe 'Get-TcRetentionPlan' {
    BeforeAll {
        $start = [datetime]'2027-01-01T19:00:00'
        $daily = @(0..89 | ForEach-Object { New-TestSnapshot ('S{0:yyyyMMdd}' -f $start.AddDays($_)) $start.AddDays($_) })   # 1 Jan .. 31 Mar
        $plan = @(Get-TcRetentionPlan -Snapshot $daily -Daily 7 -Weekly 4 -Monthly 3 -Now ([datetime]'2027-03-31T20:00:00'))
        $keep = @($plan | Where-Object Action -eq 'Keep' | ForEach-Object Id)
    }
    It 'returns one row per snapshot, newest first' {
        $plan.Count | Should -Be 90
        $plan[0].Id | Should -Be 'S20270331'
        $plan[0].Reason | Should -Match 'newest'
    }
    It 'keeps 7 daily, the newest of 4 ISO weeks and of 3 months (11 snapshots)' {
        $keep.Count | Should -Be 11
        foreach ($d in 25..31) { $keep | Should -Contain ('S202703{0:00}' -f $d) }
        $keep | Should -Contain 'S20270321'   # Sunday = newest of week 11
        $keep | Should -Contain 'S20270314'   # week 10
        $keep | Should -Contain 'S20270228'   # February
        $keep | Should -Contain 'S20270131'   # January
        $keep | Should -Not -Contain 'S20270313'
        $keep | Should -Not -Contain 'S20270101'
    }
    It 'never removes a snapshot inside the lock period' {
        $p = @(Get-TcRetentionPlan -Snapshot $daily -Daily 1 -Weekly 0 -Monthly 0 -MinimumAgeDays 30 -Now ([datetime]'2027-03-31T20:00:00'))
        ($p | Where-Object Id -eq 'S20270305').Action | Should -Be 'Keep'
        ($p | Where-Object Id -eq 'S20270305').Reason | Should -Match 'locked until 2027-04-04'
        ($p | Where-Object Id -eq 'S20270225').Action | Should -Be 'Remove'
    }
    It 'returns nothing for no snapshots' {
        @(Get-TcRetentionPlan -Snapshot @()).Count | Should -Be 0
    }
}

Describe 'Get-TcBackupJobStatus' {
    It 'is <Expected> when <Case>' -ForEach @(
        @{ Case = 'the last good snapshot is 4 h old'; Hours = 4; Status = 'Complete'; Suspicious = $false; Expected = 'PASS' }
        @{ Case = 'it is 30 h old (RPO 24)'; Hours = 30; Status = 'Complete'; Suspicious = $false; Expected = 'WARN' }
        @{ Case = 'it is 40 h old (over 1.5 x RPO)'; Hours = 40; Status = 'Complete'; Suspicious = $false; Expected = 'FAIL' }
        @{ Case = 'the newest run was partial'; Hours = 2; Status = 'Partial'; Suspicious = $false; Expected = 'WARN' }
        @{ Case = 'the newest snapshot is suspicious'; Hours = 1; Status = 'Complete'; Suspicious = $true; Expected = 'FAIL' }
    ) {
        $now = $T0.AddDays(2)
        $snaps = @((New-TestSnapshot 'old' $now.AddHours(-20)), (New-TestSnapshot 'new' $now.AddHours(-$Hours) -Status $Status -Suspicious:$Suspicious))
        if ($Hours -gt 20) { $snaps = @($snaps[1]) }
        (Get-TcBackupJobStatus -JobId 'BJ-04' -RpoHours 24 -Snapshot $snaps -Now $now).Status | Should -Be $Expected
    }
    It 'fails with no snapshots and explains a suspicious one' {
        (Get-TcBackupJobStatus -JobId 'BJ-04' -RpoHours 24 -Snapshot @() -Now $T0).Detail | Should -Be 'no snapshot at all'
        $r = Get-TcBackupJobStatus -JobId 'BJ-04' -RpoHours 24 -Snapshot @(New-TestSnapshot 'x' $T0 -Suspicious) -Now $T0
        $r.Detail | Should -Match 'PB-04'
    }
}

Describe 'Find-TcRestorePoint' {
    BeforeAll {
        $snaps = @(
            (New-TestSnapshot 'a' $T0)
            (New-TestSnapshot 'b' $T0.AddHours(4))
            (New-TestSnapshot 'c' $T0.AddHours(8) -Status 'Partial')
            (New-TestSnapshot 'd' $T0.AddHours(12) -Suspicious)
        )
    }
    It 'picks the newest complete, clean snapshot before the damage' {
        (Find-TcRestorePoint -Snapshot $snaps -Before $T0.AddHours(13)).Id | Should -Be 'b'
        (Find-TcRestorePoint -Snapshot $snaps -Before $T0.AddHours(3)).Id | Should -Be 'a'
        (Find-TcRestorePoint -Snapshot $snaps).Id | Should -Be 'b'
    }
    It 'takes a suspicious snapshot only when asked' {
        (Find-TcRestorePoint -Snapshot $snaps -IncludeSuspicious).Id | Should -Be 'd'
    }
    It 'returns nothing when no snapshot is old enough' {
        Find-TcRestorePoint -Snapshot $snaps -Before $T0 | Should -BeNullOrEmpty
    }
}

Describe 'Measure-TcRecoveryObjective' {
    It 'measures data loss and restore time against the targets' {
        $m = Measure-TcRecoveryObjective -FailureTime $T0.AddHours(6).AddMinutes(10) -RestorePointTime $T0.AddHours(4) -RecoveryMinutes 45 -RpoHours 24 -RtoHours 4
        $m.DataLossHours | Should -Be 2.17
        $m.RecoveryHours | Should -Be 0.75
        $m.Status | Should -Be 'PASS'
    }
    It 'fails when the RPO or the RTO is missed' {
        (Measure-TcRecoveryObjective -FailureTime $T0.AddHours(30) -RestorePointTime $T0 -RecoveryMinutes 10 -RpoHours 24 -RtoHours 4).RpoMet | Should -BeFalse
        (Measure-TcRecoveryObjective -FailureTime $T0.AddHours(1) -RestorePointTime $T0 -RecoveryMinutes 300 -RpoHours 24 -RtoHours 4).Status | Should -Be 'FAIL'
    }
    It 'refuses a restore point taken after the failure' {
        { Measure-TcRecoveryObjective -FailureTime $T0 -RestorePointTime $T0.AddHours(1) -RecoveryMinutes 1 -RpoHours 24 -RtoHours 4 } | Should -Throw '*after the failure*'
    }
}

Describe 'Backup engine on real files' {
    BeforeAll {
        $src = Join-Path $TestDrive 'share'
        $repo = Join-Path $TestDrive 'repo'
        $copy = Join-Path $TestDrive 'copy'
        Set-TestFile (Join-Path $src 'Company/policy.txt') 'policy v1'
        Set-TestFile (Join-Path $src 'Company/policy-copy.txt') 'policy v1'          # same content -> one object
        Set-TestFile (Join-Path $src 'Departments/Finance/budget.xlsx') 'budget 2027'
        Set-TestFile (Join-Path $src 'Departments/HR/contracts.docx') 'contracts'
        Set-TestFile (Join-Path $src 'Departments/HR/scratch.tmp') 'temp'
        New-TcBackupRepository -Path $repo -Name 'test' -Now $T0 | Out-Null
        $s1 = Invoke-TcBackup -Repository $repo -Source $src -Job 'T' -Exclude '*.tmp' -Now $T0
    }
    It 'creates the repository layout' {
        Join-Path $repo 'repository.json' | Should -Exist
        Join-Path $repo 'objects' | Should -Exist
        Join-Path $repo 'snapshots' | Should -Exist
        (New-TcBackupRepository -Path $repo).Name | Should -Be 'test'       # existing repository is returned, not recreated
    }
    It 'refuses to turn a folder with other files into a repository' {
        Set-TestFile (Join-Path $TestDrive 'notrepo/file.txt') 'x'
        { New-TcBackupRepository -Path (Join-Path $TestDrive 'notrepo') } | Should -Throw '*not empty*'
    }
    It 'backs up every file except the excluded ones and stores identical content once' {
        $s1.Files | Should -Be 4
        $s1.NewObjects | Should -Be 3
        $s1.Status | Should -Be 'Complete'
        $s1.Suspicious | Should -BeFalse
        $s1.Id | Should -Be 'T-20270315-070000'
        @(Get-TcBackupManifest -Repository $repo -SnapshotId $s1.Id).Path | Should -Not -Contain 'Departments/HR/scratch.tmp'
    }
    It 'names every object by the SHA-256 of its content' {
        foreach ($m in Get-TcBackupManifest -Repository $repo -SnapshotId $s1.Id) {
            Get-TestHash (Get-TestObjectPath $repo $m.Sha256) | Should -Be $m.Sha256
            Get-TestHash (Join-Path $src $m.Path) | Should -Be $m.Sha256
        }
    }
    It 'stores nothing new when nothing changed, and only the changed file otherwise' {
        $s2 = Invoke-TcBackup -Repository $repo -Source $src -Job 'T' -Exclude '*.tmp' -Now $T0.AddHours(4)
        $s2.NewObjects | Should -Be 0
        Set-TestFile (Join-Path $src 'Departments/Finance/budget.xlsx') 'budget 2027 - revised'
        $s3 = Invoke-TcBackup -Repository $repo -Source $src -Job 'T' -Exclude '*.tmp' -Now $T0.AddHours(8)
        $s3.NewObjects | Should -Be 1
        $c = @(Compare-TcBackupManifest -Reference (Get-TcBackupManifest -Repository $repo -SnapshotId $s2.Id) -Difference (Get-TcBackupManifest -Repository $repo -SnapshotId $s3.Id))
        $c.Path | Should -Be 'Departments/Finance/budget.xlsx'
        $c.Change | Should -Be 'Modified'
        @(Get-TcBackupSnapshot -Repository $repo -Job 'T').Count | Should -Be 3
    }
    It 'refuses a duplicate snapshot time and a repository inside the source' {
        { Invoke-TcBackup -Repository $repo -Source $src -Job 'T' -Now $T0 } | Should -Throw '*already exists*'
        $inner = Join-Path $src 'backup'
        New-TcBackupRepository -Path $inner | Out-Null
        { Invoke-TcBackup -Repository $inner -Source $src -Job 'T' -Now $T0 } | Should -Throw '*inside the source*'
        Remove-Item -LiteralPath $inner -Recurse -Force
    }
    It 'restores into a new folder with the original timestamps, proven by hash' {
        $dest = Join-Path $TestDrive 'restore1'
        $r = Restore-TcBackupSnapshot -Repository $repo -SnapshotId $s1.Id -Destination $dest
        $r.Restored | Should -Be 4
        $r.Failed | Should -Be 0
        [IO.File]::ReadAllText((Join-Path $dest 'Departments/Finance/budget.xlsx')) | Should -Be 'budget 2027'
        $m = @(Get-TcBackupManifest -Repository $repo -SnapshotId $s1.Id | Where-Object Path -eq 'Company/policy.txt')[0]
        (Get-Item (Join-Path $dest 'Company/policy.txt')).LastWriteTimeUtc.Ticks | Should -Be $m.LastWriteUtcTicks
        (Test-TcRestoredData -Path $dest -Manifest @(Get-TcBackupManifest -Repository $repo -SnapshotId $s1.Id)).Match | Should -BeTrue
    }
    It 'restores only the included folder' {
        $dest = Join-Path $TestDrive 'restore2'
        $r = Restore-TcBackupSnapshot -Repository $repo -SnapshotId $s1.Id -Destination $dest -Include 'Departments/HR'
        $r.Restored | Should -Be 1
        Join-Path $dest 'Company' | Should -Not -Exist
        { Restore-TcBackupSnapshot -Repository $repo -SnapshotId $s1.Id -Destination $dest -Include 'Nope/*' } | Should -Throw '*Nothing in snapshot*'
    }
    It 'leaves a correct file alone and overwrites a different one only with -Force' {
        $dest = Join-Path $TestDrive 'restore3'
        Restore-TcBackupSnapshot -Repository $repo -SnapshotId $s1.Id -Destination $dest | Out-Null
        Set-TestFile (Join-Path $dest 'Company/policy.txt') 'damaged'
        $r = Restore-TcBackupSnapshot -Repository $repo -SnapshotId $s1.Id -Destination $dest
        $r.Unchanged | Should -Be 3
        $r.Failed | Should -Be 1
        $r.Problems[0] | Should -Match 'exists with different content'
        (Restore-TcBackupSnapshot -Repository $repo -SnapshotId $s1.Id -Destination $dest -Force).Restored | Should -Be 1
        [IO.File]::ReadAllText((Join-Path $dest 'Company/policy.txt')) | Should -Be 'policy v1'
    }
    It 'changes nothing with -WhatIf' {
        $dest = Join-Path $TestDrive 'restore-whatif'
        Restore-TcBackupSnapshot -Repository $repo -SnapshotId $s1.Id -Destination $dest -WhatIf | Out-Null
        $dest | Should -Not -Exist
    }
    It 'reports a restored folder that differs from the snapshot' {
        $dest = Join-Path $TestDrive 'restore4'
        Restore-TcBackupSnapshot -Repository $repo -SnapshotId $s1.Id -Destination $dest | Out-Null
        Set-TestFile (Join-Path $dest 'Departments/HR/extra.txt') 'x'
        Remove-Item (Join-Path $dest 'Company/policy.txt')
        $v = Test-TcRestoredData -Path $dest -Manifest @(Get-TcBackupManifest -Repository $repo -SnapshotId $s1.Id)
        $v.Match | Should -BeFalse
        $v.Missing | Should -Be 1
        $v.Extra | Should -Be 1
        (Test-TcRestoredData -Path $dest -Manifest @(Get-TcBackupManifest -Repository $repo -SnapshotId $s1.Id) -Prefix 'Departments/Finance').Match | Should -BeTrue
    }
}

Describe 'Copy, verify and repair' {
    BeforeEach {
        $src = Join-Path $TestDrive 'share'
        $repo = Join-Path $TestDrive 'repo'
        $copy = Join-Path $TestDrive 'copy'
        foreach ($p in $src, $repo, $copy) { if (Test-Path $p) { Remove-Item $p -Recurse -Force } }
        Set-TestFile (Join-Path $src 'a.txt') 'alpha'
        Set-TestFile (Join-Path $src 'b/b.txt') 'bravo'
        New-TcBackupRepository -Path $repo | Out-Null
        $snap = Invoke-TcBackup -Repository $repo -Source $src -Job 'T' -Now $T0
        $bHash = @(Get-TcBackupManifest -Repository $repo -SnapshotId $snap.Id | Where-Object Path -eq 'b/b.txt')[0].Sha256
    }
    It 'copies every snapshot once and verifies the copy' {
        $c = Copy-TcBackupRepository -Source $repo -Destination $copy
        $c.Snapshots | Should -Be 1
        $c.Objects | Should -Be 2
        @(Test-TcBackupObject -Repository $copy -Full).Count | Should -Be 0
        (Copy-TcBackupRepository -Source $repo -Destination $copy).Snapshots | Should -Be 0
    }
    It 'finds a corrupt object only with -Full, and a missing one always' {
        Undo-TestObject (Get-TestObjectPath $repo $bHash)
        @(Test-TcBackupObject -Repository $repo).Count | Should -Be 0
        $bad = @(Test-TcBackupObject -Repository $repo -Full)
        $bad.Count | Should -Be 1
        $bad[0].Problem | Should -Be 'Corrupt'
        $bad[0].Paths | Should -Be 'b/b.txt'
        Remove-Item (Get-TestObjectPath $repo $bHash)
        @(Test-TcBackupObject -Repository $repo)[0].Problem | Should -Be 'Missing'
        @(Test-TcBackupRepository -Repository $repo -Name 'nas' | Where-Object Status -eq 'FAIL').Count | Should -Be 1
    }
    It 'does not copy a corrupt object and skips the snapshot that needs it' {
        Undo-TestObject (Get-TestObjectPath $repo $bHash)
        $c = Copy-TcBackupRepository -Source $repo -Destination $copy
        $c.Snapshots | Should -Be 0
        $c.Problems[0] | Should -Match 'corrupt in the source'
    }
    It 'restores a damaged object from the fallback repository and repairs the primary' {
        Copy-TcBackupRepository -Source $repo -Destination $copy | Out-Null
        Undo-TestObject (Get-TestObjectPath $repo $bHash)
        $dest = Join-Path $TestDrive 'r'
        if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
        (Restore-TcBackupSnapshot -Repository $repo -SnapshotId $snap.Id -Destination $dest).Failed | Should -Be 1
        Remove-Item $dest -Recurse -Force
        $r = Restore-TcBackupSnapshot -Repository $repo -SnapshotId $snap.Id -Destination $dest -FallbackRepository $copy
        $r.Failed | Should -Be 0
        $r.FromFallback | Should -Be 1
        $fix = @(Repair-TcBackupObject -Repository $repo -From $copy)
        $fix.Result | Should -Be 'Repaired'
        @(Test-TcBackupObject -Repository $repo -Full).Count | Should -Be 0
    }
    It 'cannot repair what the other repository does not have' {
        Undo-TestObject (Get-TestObjectPath $repo $bHash)
        New-TcBackupRepository -Path $copy | Out-Null
        @(Repair-TcBackupObject -Repository $repo -From $copy).Result | Should -Be 'Unrepairable'
    }
    It 'ignores an incomplete snapshot and warns about it' {
        Copy-Item (Join-Path $repo "snapshots/$($snap.Id).csv") (Join-Path $repo 'snapshots/T-20270316-070000.csv')
        @(Get-TcBackupSnapshot -Repository $repo).Count | Should -Be 1
        @(Test-TcBackupRepository -Repository $repo | Where-Object { $_.Status -eq 'WARN' -and $_.Detail -match 'incomplete' }).Count | Should -Be 1
    }
    It 'reports an unreachable repository' {
        (Test-TcBackupRepository -Repository (Join-Path $TestDrive 'nothing') -Name 'gone').Status | Should -Be 'FAIL'
    }
    It 'removes snapshots and prunes only the objects nobody needs' {
        Set-TestFile (Join-Path $src 'a.txt') 'alpha 2'
        $s2 = Invoke-TcBackup -Repository $repo -Source $src -Job 'T' -Now $T0.AddDays(1)
        $r = Remove-TcBackupSnapshot -Repository $repo -SnapshotId $snap.Id -Prune -Confirm:$false
        $r.Snapshots | Should -Be 1
        $r.Objects | Should -Be 1                      # old 'alpha'; 'bravo' is still in the newer snapshot
        @(Test-TcBackupObject -Repository $repo -Full).Count | Should -Be 0
        @(Get-TcBackupSnapshot -Repository $repo).Id | Should -Be $s2.Id
        { Remove-TcBackupSnapshot -Repository $repo -SnapshotId 'nope' -Confirm:$false } | Should -Throw '*not found*'
    }
    It 'flags a backup of encrypted files as suspicious' {
        foreach ($i in 1..5) { Set-TestFile (Join-Path $src "c/file$i.docx.locked") "junk $i" }
        Set-TestFile (Join-Path $src 'c/READ_ME.txt') 'pay'
        Remove-Item (Join-Path $src 'a.txt')
        $s2 = Invoke-TcBackup -Repository $repo -Source $src -Job 'T' -Now $T0.AddHours(4)
        $s2.Suspicious | Should -BeTrue
        (Find-TcRestorePoint -Snapshot @(Get-TcBackupSnapshot -Repository $repo -Job 'T')).Id | Should -Be $snap.Id
    }
}
