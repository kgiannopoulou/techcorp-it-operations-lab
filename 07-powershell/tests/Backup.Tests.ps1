#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Milestone 10 backup scripts, run end to end on real files in TestDrive.

BeforeAll {
    $Backup = Join-Path $PSScriptRoot '../backup'
    Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Backup/TechCorp.Backup.psd1') -Force
    function Set-TestFile([string]$Path, [string]$Text) {
        $dir = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        [IO.File]::WriteAllText($Path, $Text)
    }
    function New-TestShare([string]$Path) {
        foreach ($i in 1..8) {
            Set-TestFile (Join-Path $Path "Departments/Sales/offer$i.docx") "offer $i"
            Set-TestFile (Join-Path $Path "Company/doc$i.txt") "doc $i"
        }
    }
}

Describe 'Invoke-TechCorpRestoreDrill.ps1' {
    BeforeAll {
        $sandbox = Join-Path $TestDrive 'restore-drill'
        $md = Join-Path $TestDrive 'report/restore-drill.md'
        $rows = @(& (Join-Path $Backup 'Invoke-TechCorpRestoreDrill.ps1') -SandboxPath $sandbox -OutputFolder (Join-Path $TestDrive 'out') -Date '2027-03-15' -MarkdownPath $md 6>$null)
        $exit = $LASTEXITCODE
    }
    It 'recovers from all six automated failure simulations' {
        $exit | Should -Be 0
        $rows.Count | Should -Be 6
        @($rows.SimID) | Should -Be @('FS-01', 'FS-02', 'FS-03', 'FS-04', 'FS-05', 'FS-06')
        @($rows | Where-Object Status -ne 'PASS').Count | Should -Be 0
    }
    It 'detects the ransomware in the backup itself and restores from before the infection' {
        $r = $rows | Where-Object SimID -eq 'FS-04'
        $r.Detected | Should -Match 'ransomware extension'
        $r.Detected | Should -Match 'ransom note'
        $r.RestorePoint | Should -Be 'BJ-04-TC-FS01-20270315-110000'
        $r.DataLossHours | Should -Be 2.17
    }
    It 'finds the rotten backup object and repairs it from the offsite copy' {
        ($rows | Where-Object SimID -eq 'FS-05').Detected | Should -Match '1 corrupt object'
    }
    It 'loses only the work since the last offsite copy when the whole site is lost' {
        $r = $rows | Where-Object SimID -eq 'FS-06'
        $r.RestorePoint | Should -Be 'BJ-04-TC-FS01-20270314-190000'
        $r.DataLossHours | Should -Be 21
        $r.Verified | Should -Match '^(\d+)/\1$'
    }
    It 'is reproducible: the same seed gives the same files' {
        $again = @(& (Join-Path $Backup 'Invoke-TechCorpRestoreDrill.ps1') -SandboxPath $sandbox -OutputFolder (Join-Path $TestDrive 'out2') -Date '2027-03-15' 6>$null)
        ($again | ForEach-Object Verified) -join ',' | Should -Be (($rows | ForEach-Object Verified) -join ',')
    }
    It 'writes the markdown report and the CSV, and removes the sandbox' {
        $text = Get-Content -LiteralPath $md -Raw
        $text | Should -Match '# Restore Drill 2027-03-15'
        $text | Should -Match '6 of 6 failure simulations recovered within target'
        @(Select-String -LiteralPath $md -Pattern '^\| FS-0\d ').Count | Should -Be 6
        Join-Path $TestDrive 'out/restore-drill-2027-03-15.csv' | Should -Exist
        $sandbox | Should -Not -Exist
    }
    It 'refuses to clean a folder it did not create' {
        $foreign = Join-Path $TestDrive 'foreign'
        Set-TestFile (Join-Path $foreign 'important.txt') 'keep me'
        { & (Join-Path $Backup 'Invoke-TechCorpRestoreDrill.ps1') -SandboxPath $foreign -OutputFolder (Join-Path $TestDrive 'out3') 6>$null } | Should -Throw '*refusing to clean*'
        Join-Path $foreign 'important.txt' | Should -Exist
    }
    It 'refuses to write its report inside the sandbox it deletes' {
        $box = Join-Path $TestDrive 'box'
        { & (Join-Path $Backup 'Invoke-TechCorpRestoreDrill.ps1') -SandboxPath $box -OutputFolder (Join-Path $box 'reports') 6>$null } | Should -Throw '*inside the sandbox*'
    }
}

Describe 'Backup-TechCorpData.ps1' {
    BeforeAll {
        $share = Join-Path $TestDrive 'share'
        $repo = Join-Path $TestDrive 'nas'
        $copy = Join-Path $TestDrive 'offsite'
        $log = Join-Path $TestDrive 'backup.log'
        New-TestShare $share
    }
    It 'backs up, copies offsite and applies retention (exit 0)' {
        $r = @(& (Join-Path $Backup 'Backup-TechCorpData.ps1') -Source $share -Job 'LAB-Share' -Repository $repo -CopyTo $copy -ApplyRetention -LogPath $log -Now '2027-03-15 07:00' 6>$null)
        $LASTEXITCODE | Should -Be 0
        @($r.Check) | Should -Be @('Backup', 'Copy', 'Retention')
        @(Get-TcBackupSnapshot -Repository $copy).Id | Should -Be 'LAB-Share-20270315-070000'
        Get-Content $log -Raw | Should -Match '\[CHANGE\] Snapshot LAB-Share-20270315-070000'
    }
    It 'applies the GFS retention to old snapshots' {
        foreach ($d in 1..5) { & (Join-Path $Backup 'Backup-TechCorpData.ps1') -Source $share -Job 'LAB-Share' -Repository $repo -Retention 'D3' -LogPath $log -Now ([datetime]'2027-03-15 07:00').AddDays($d) 6>$null | Out-Null }
        $r = @(& (Join-Path $Backup 'Backup-TechCorpData.ps1') -Source $share -Job 'LAB-Share' -Repository $repo -Retention 'D3' -ApplyRetention -LogPath $log -Now '2027-03-21 07:00' 6>$null)
        ($r | Where-Object Check -eq 'Retention').Detail | Should -Match '4 snapshot\(s\) removed'
        @(Get-TcBackupSnapshot -Repository $repo).Count | Should -Be 3
    }
    It 'runs a job from backup-jobs.csv with its job name' {
        $r = @(& (Join-Path $Backup 'Backup-TechCorpData.ps1') -JobId BJ-04 -SourceOverride $share -Repository $repo -LogPath $log -Now '2027-03-22 07:00' 6>$null)
        $LASTEXITCODE | Should -Be 0
        $r[0].Detail | Should -Match '^BJ-04-TC-FS01-20270322-070000'
    }
    It 'refuses a job that the NAS backup suite runs' {
        { & (Join-Path $Backup 'Backup-TechCorpData.ps1') -JobId BJ-01 -Repository $repo 6>$null } | Should -Throw '*not by this script*'
    }
    It 'changes nothing with -WhatIf' {
        $new = Join-Path $TestDrive 'nas-whatif'
        & (Join-Path $Backup 'Backup-TechCorpData.ps1') -Source $share -Job 'LAB-Share' -Repository $new -WhatIf 6>$null | Out-Null
        $new | Should -Not -Exist
    }
    It 'fails (exit 2) when the new snapshot looks like ransomware' {
        $s2 = Join-Path $TestDrive 'share2'
        New-TestShare $s2
        $r2 = Join-Path $TestDrive 'nas2'
        & (Join-Path $Backup 'Backup-TechCorpData.ps1') -Source $s2 -Job 'LAB-Share' -Repository $r2 -LogPath $log -Now '2027-03-15 07:00' 6>$null | Out-Null
        foreach ($f in Get-ChildItem (Join-Path $s2 'Departments/Sales') -File) { Rename-Item $f.FullName ($f.Name + '.locked') }
        $r = @(& (Join-Path $Backup 'Backup-TechCorpData.ps1') -Source $s2 -Job 'LAB-Share' -Repository $r2 -LogPath $log -Now '2027-03-15 11:00' 6>$null)
        $LASTEXITCODE | Should -Be 2
        $r[0].Detail | Should -Match 'SUSPICIOUS'
        Get-Content $log -Raw | Should -Match '\[ERROR\] Snapshot LAB-Share-20270315-110000 suspicious'
    }
}

Describe 'Restore-TechCorpData.ps1' {
    BeforeAll {
        $share = Join-Path $TestDrive 'share'
        $repo = Join-Path $TestDrive 'nas'
        New-TestShare $share
        New-TcBackupRepository -Path $repo | Out-Null
        Invoke-TcBackup -Repository $repo -Source $share -Job 'LAB-Share' -Now '2027-03-15 07:00' | Out-Null
        Invoke-TcBackup -Repository $repo -Source $share -Job 'LAB-Share' -Now '2027-03-15 11:00' | Out-Null
        foreach ($f in Get-ChildItem (Join-Path $share 'Departments/Sales') -File) { [IO.File]::WriteAllText($f.FullName, 'xx'); Rename-Item $f.FullName ($f.Name + '.locked') }
        Invoke-TcBackup -Repository $repo -Source $share -Job 'LAB-Share' -Now '2027-03-15 15:00' | Out-Null   # captures the damage
    }
    It 'picks the last clean snapshot before the damage, restores and verifies (exit 0)' {
        $dest = Join-Path $TestDrive 'restore-sales'
        $r = @(& (Join-Path $Backup 'Restore-TechCorpData.ps1') -Repository $repo -Job 'LAB-Share' -Before '2027-03-15 16:00' -Include 'Departments/Sales' -Destination $dest -Ticket 'INC-2027-0007' -OutputFolder (Join-Path $TestDrive 'records') -WarningVariable warn -WarningAction SilentlyContinue 6>$null)
        $LASTEXITCODE | Should -Be 0
        $r[0].Target | Should -Be 'LAB-Share-20270315-110000'
        ($r | Where-Object Check -eq 'Verify').Detail | Should -Match '^8/8 files match'
        "$warn" | Should -Match 'LAB-Share-20270315-150000'
        [IO.File]::ReadAllText((Join-Path $dest 'Departments/Sales/offer1.docx')) | Should -Be 'offer 1'
        $rec = Import-Csv (Join-Path $TestDrive 'records/restore-INC-2027-0007.csv')
        $rec.SnapshotId | Should -Be 'LAB-Share-20270315-110000'
        $rec.Verified | Should -Be '8'
    }
    It 'restores a named snapshot' {
        $dest = Join-Path $TestDrive 'restore-id'
        & (Join-Path $Backup 'Restore-TechCorpData.ps1') -Repository $repo -SnapshotId 'LAB-Share-20270315-070000' -Destination $dest -OutputFolder (Join-Path $TestDrive 'records') 6>$null | Out-Null
        $LASTEXITCODE | Should -Be 0
        @(Get-ChildItem $dest -Recurse -File).Count | Should -Be 16
    }
    It 'refuses a non-empty destination and the original folder' {
        $dest = Join-Path $TestDrive 'busy'
        Set-TestFile (Join-Path $dest 'x.txt') 'x'
        { & (Join-Path $Backup 'Restore-TechCorpData.ps1') -Repository $repo -Job 'LAB-Share' -Destination $dest 6>$null } | Should -Throw '*not empty*'
        { & (Join-Path $Backup 'Restore-TechCorpData.ps1') -Repository $repo -Job 'LAB-Share' -Destination $share -Force 6>$null } | Should -Throw '*original folder*'
    }
    It 'says so when no clean snapshot exists' {
        { & (Join-Path $Backup 'Restore-TechCorpData.ps1') -Repository $repo -Job 'LAB-Share' -Before '2027-03-15 06:00' -Destination (Join-Path $TestDrive 'early') 6>$null } | Should -Throw '*No complete, clean snapshot*'
    }
    It 'changes nothing with -WhatIf' {
        $dest = Join-Path $TestDrive 'restore-whatif'
        & (Join-Path $Backup 'Restore-TechCorpData.ps1') -Repository $repo -Job 'LAB-Share' -Destination $dest -WhatIf 6>$null | Out-Null
        $dest | Should -Not -Exist
    }
}

Describe 'Test-TechCorpBackup.ps1' {
    BeforeAll {
        $share = Join-Path $TestDrive 'share'
        $repo = Join-Path $TestDrive 'nas'
        $copy = Join-Path $TestDrive 'offsite'
        $out = Join-Path $TestDrive 'reports'
        New-TestShare $share
        New-TcBackupRepository -Path $repo | Out-Null
        Invoke-TcBackup -Repository $repo -Source $share -Job 'BJ-04-TC-FS01' -Now '2027-03-14 19:00' | Out-Null
        Copy-TcBackupRepository -Source $repo -Destination $copy | Out-Null
        Invoke-TcBackup -Repository $repo -Source $share -Job 'BJ-04-TC-FS01' -Now '2027-03-15 07:00' | Out-Null
    }
    It 'passes a healthy, current and copied backup (exit 0)' {
        $r = @(& (Join-Path $Backup 'Test-TechCorpBackup.ps1') -Repository $repo -CopyRepository $copy -Full -OutputFolder $out -Now '2027-03-15 08:00' 6>$null)
        $LASTEXITCODE | Should -Be 0
        ($r | Where-Object Check -eq 'Backup job').Detail | Should -Match 'RPO 24 h'
        ($r | Where-Object Check -eq 'Offsite copy').Status | Should -Be 'PASS'
        Join-Path $out 'backup-check-2027-03-15.html' | Should -Exist
    }
    It 'fails when the backups stopped two days ago and the offsite copy is stale' {
        $r = @(& (Join-Path $Backup 'Test-TechCorpBackup.ps1') -Repository $repo -CopyRepository $copy -OutputFolder $out -Now '2027-03-17 08:00' 6>$null)
        $LASTEXITCODE | Should -Be 2
        ($r | Where-Object Check -eq 'Backup job').Status | Should -Be 'FAIL'
        ($r | Where-Object Check -eq 'Offsite copy').Detail | Should -Match 'copy target 26 h'
    }
    It 'fails when the offsite repository is unreachable' {
        $r = @(& (Join-Path $Backup 'Test-TechCorpBackup.ps1') -Repository $repo -CopyRepository (Join-Path $TestDrive 'missing') -OutputFolder $out -Now '2027-03-15 08:00' 6>$null)
        $LASTEXITCODE | Should -Be 2
        @($r | Where-Object { $_.Check -eq 'Repository' -and $_.Status -eq 'FAIL' }).Count | Should -Be 1
    }
    It 'checks the NAS suite and M365 jobs from a job-history export' {
        $csv = Join-Path $TestDrive 'history.csv'
        @('JobID,EndTime,Result', 'BJ-01,2027-03-14T21:20:00,Success', 'BJ-02,2027-03-13T21:20:00,Success', 'BJ-03,2027-03-14T21:50:00,Warning', 'BJ-08,2027-03-14T23:30:00,Failed') | Set-Content $csv
        $r = @(& (Join-Path $Backup 'Test-TechCorpBackup.ps1') -Repository $repo -JobHistoryCsv $csv -OutputFolder $out -Now '2027-03-15 08:00' 6>$null)
        $suite = @($r | Where-Object Check -eq 'Suite job')
        ($suite | Where-Object Target -like 'BJ-01*').Status | Should -Be 'PASS'
        ($suite | Where-Object Target -like 'BJ-02*').Status | Should -Be 'WARN'
        ($suite | Where-Object Target -like 'BJ-03*').Detail | Should -Match 'no successful run'
        ($suite | Where-Object Target -like 'BJ-09*').Detail | Should -Match 'no run in the job history'
        @($suite | Where-Object Target -like 'BJ-04*').Count | Should -Be 0     # BJ-04 is checked from the repository itself
    }
    It 'finds silent corruption with -Full' {
        $m = @(Get-TcBackupManifest -Repository $repo -SnapshotId 'BJ-04-TC-FS01-20270315-070000')[0]
        $obj = Join-Path (Join-Path (Join-Path $repo 'objects') $m.Sha256.Substring(0, 2)) $m.Sha256
        [IO.File]::WriteAllText($obj, 'rotten')
        & (Join-Path $Backup 'Test-TechCorpBackup.ps1') -Repository $repo -OutputFolder $out -Now '2027-03-15 08:00' 6>$null | Out-Null
        $LASTEXITCODE | Should -Be 0
        $r = @(& (Join-Path $Backup 'Test-TechCorpBackup.ps1') -Repository $repo -Full -OutputFolder $out -Now '2027-03-15 08:00' 6>$null)
        $LASTEXITCODE | Should -Be 2
        @($r | Where-Object { $_.Check -eq 'Snapshot' -and $_.Detail -match 'Corrupt' }).Count | Should -Be 2
    }
}
