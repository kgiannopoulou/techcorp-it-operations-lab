#Requires -Version 5.1
<#
    TechCorp.Backup - a small, verifiable file backup engine and the recovery
    rules around it (Milestone 10).

    Repository layout (a folder - on TC-NAS01 in production, any disk in the lab):

        repository.json                      format, name, created
        objects/<aa>/<sha256>                file contents, stored once (deduplicated)
        snapshots/<Job>-<yyyyMMdd-HHmmss>.csv  manifest: Path, Length, LastWriteUtcTicks, Sha256
        snapshots/<Job>-<yyyyMMdd-HHmmss>.json snapshot record - written LAST, so a
                                             snapshot without it is incomplete

    Every object is named after the SHA-256 of its content, so a restore can
    prove that what comes back is byte-for-byte what was backed up, a copy job
    can prove it copied good data, and a second repository (the offsite copy)
    can stand in for a damaged object of the first.

    Functions without I/O (retention, job status, anomaly, recovery objectives,
    manifest comparison) are pure and unit tested; the I/O functions are tested
    on real files in Pester's TestDrive.

    Windows PowerShell 5.1 and PowerShell 7 (Windows and Linux), ASCII only.
#>

Set-StrictMode -Version 3.0

$script:FormatVersion = 1
$script:TimeFormat = 'yyyy-MM-ddTHH:mm:ss'
$script:Invariant = [Globalization.CultureInfo]::InvariantCulture
$script:SuspiciousExtensions = @('.locked', '.encrypted', '.enc', '.crypt', '.crypted', '.crypto', '.cry', '.ransom', '.pay', '.lockbit', '.ryk')
$script:RansomNotePattern = '(?i)(^|/)(read_?me|how_?to|help|restore|decrypt)[^/]*(decrypt|restore|recover|files|read_?me)?[^/]*\.(txt|html?|hta)$'

# ================================================================== private helpers

function New-TcbResult {
    # Same shape as TechCorp.Admin's New-TcResult, kept private so this module has no dependency.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only')]
    [CmdletBinding()]
    param([string]$Check, [string]$Target, [string]$Status, [string]$Detail = '')
    [pscustomobject]@{ Check = $Check; Target = $Target; Status = $Status; Detail = $Detail }
}

function Resolve-TcbPath {
    # PowerShell's current location, not the process's: .NET file APIs resolve relative paths differently
    param([string]$Path)
    if (-not $Path) { return $Path }
    return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
}

function Get-TcbSha256 {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-TcbObjectPath {
    param([string]$Repository, [string]$Sha256)
    return [IO.Path]::Combine($Repository, 'objects', $Sha256.Substring(0, 2), $Sha256)
}

function Join-TcbRelativePath {
    # 'Departments/Finance/a.xlsx' -> <Root>\Departments\Finance\a.xlsx on any OS
    param([string]$Root, [string]$RelativePath)
    $path = $Root
    foreach ($part in $RelativePath.Split('/')) { $path = [IO.Path]::Combine($path, $part) }
    return $path
}

function Assert-TcbRepository {
    param([string]$Repository)
    $config = [IO.Path]::Combine($Repository, 'repository.json')
    if (-not (Test-Path -LiteralPath $config)) { throw "Not a TechCorp backup repository (no repository.json): $Repository" }
}

function ConvertFrom-TcbTime {
    # PowerShell 7's ConvertFrom-Json already turns ISO timestamps into [datetime]; 5.1 leaves a string
    param([object]$Value)
    if ($Value -is [datetime]) { return $Value }
    return [datetime]::ParseExact([string]$Value, $script:TimeFormat, $script:Invariant)
}

function Test-TcbWildcard {
    # True when the relative path matches any of the patterns ('Departments/HR/*', '*.xlsx').
    param([string]$RelativePath, [string[]]$Pattern)
    foreach ($p in $Pattern) {
        $p = $p.Replace('\', '/')
        if ($RelativePath -like $p) { return $true }
        if ($RelativePath -like ($p.TrimEnd('/') + '/*')) { return $true }   # a folder name means everything below it
    }
    return $false
}

# ================================================================== repository

function New-TcBackupRepository {
    <#
    .SYNOPSIS
        Creates a backup repository folder (repository.json, objects/, snapshots/), or returns the existing one.
    .EXAMPLE
        New-TcBackupRepository -Path \\TC-NAS01\backup\files -Name 'TC-NAS01 primary'
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$Name = 'TechCorp backup repository',
        [datetime]$Now = (Get-Date)
    )
    $Path = Resolve-TcbPath $Path
    $config = [IO.Path]::Combine($Path, 'repository.json')
    if (Test-Path -LiteralPath $config) {
        $existing = Get-Content -LiteralPath $config -Raw | ConvertFrom-Json
        if ($existing.Format -ne $script:FormatVersion) { throw "Repository format $($existing.Format) is not supported (expected $script:FormatVersion): $Path" }
        return $existing
    }
    if (Test-Path -LiteralPath $Path) {
        if (@(Get-ChildItem -LiteralPath $Path -Force).Count -gt 0) { throw "Folder is not empty and is not a backup repository: $Path" }
    }
    $record = [pscustomobject]@{ Format = $script:FormatVersion; Name = $Name; Created = $Now.ToString($script:TimeFormat, $script:Invariant) }
    if ($PSCmdlet.ShouldProcess($Path, 'Create backup repository')) {
        foreach ($sub in 'objects', 'snapshots') { New-Item -ItemType Directory -Path ([IO.Path]::Combine($Path, $sub)) -Force | Out-Null }
        $record | ConvertTo-Json | Set-Content -LiteralPath $config -Encoding UTF8
    }
    return $record
}

function Get-TcBackupSnapshot {
    <#
    .SYNOPSIS
        Lists the complete snapshots in a repository (oldest first), optionally for one job or one ID.
    .EXAMPLE
        Get-TcBackupSnapshot -Repository D:\Backup -Job FS01-Shares | Select-Object -Last 1
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [string]$Job,
        [string]$Id
    )
    $Repository = Resolve-TcbPath $Repository
    Assert-TcbRepository $Repository
    $folder = [IO.Path]::Combine($Repository, 'snapshots')
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($file in @(Get-ChildItem -LiteralPath $folder -Filter '*.json' -File)) {
        $s = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        if ($Job -and $s.Job -ne $Job) { continue }
        if ($Id -and $s.Id -ne $Id) { continue }
        $list.Add([pscustomobject]@{
                Id         = [string]$s.Id
                Job        = [string]$s.Job
                Source     = [string]$s.Source
                Time       = ConvertFrom-TcbTime $s.Time
                Files      = [int]$s.Files
                Bytes      = [long]$s.Bytes
                NewObjects = [int]$s.NewObjects
                NewBytes   = [long]$s.NewBytes
                Errors     = [int]$s.Errors
                Status     = [string]$s.Status
                Suspicious = [bool]$s.Suspicious
                Anomaly    = [string]$s.Anomaly
            })
    }
    return @($list.ToArray() | Sort-Object Time, Id)
}

function Get-TcBackupManifest {
    <#
    .SYNOPSIS
        Reads the file list of one snapshot: Path (relative, '/'), Length, LastWriteUtcTicks, Sha256.
    .EXAMPLE
        Get-TcBackupManifest -Repository D:\Backup -SnapshotId FS01-Shares-20270315-110000
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$SnapshotId
    )
    $Repository = Resolve-TcbPath $Repository
    $path = [IO.Path]::Combine($Repository, 'snapshots', "$SnapshotId.csv")
    if (-not (Test-Path -LiteralPath $path)) { throw "Snapshot manifest not found: $SnapshotId" }
    return @(Import-Csv -LiteralPath $path -Encoding UTF8 | ForEach-Object {
            [pscustomobject]@{ Path = $_.Path; Length = [long]$_.Length; LastWriteUtcTicks = [long]$_.LastWriteUtcTicks; Sha256 = $_.Sha256 }
        })
}

# ================================================================== pure rules

function Compare-TcBackupManifest {
    <#
    .SYNOPSIS
        Compares two manifests (or a manifest with the live files) and returns Added / Removed / Modified paths.
    .EXAMPLE
        Compare-TcBackupManifest -Reference $monday -Difference $tuesday | Group-Object Change
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Reference,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Difference
    )
    $ref = @{}
    foreach ($r in $Reference) { $ref[$r.Path] = $r }
    $seen = @{}
    $out = New-Object System.Collections.Generic.List[object]
    foreach ($d in $Difference) {
        $seen[$d.Path] = $true
        if (-not $ref.ContainsKey($d.Path)) { $out.Add([pscustomobject]@{ Path = $d.Path; Change = 'Added' }) }
        elseif ($ref[$d.Path].Sha256 -ne $d.Sha256) { $out.Add([pscustomobject]@{ Path = $d.Path; Change = 'Modified' }) }
    }
    foreach ($r in $Reference) { if (-not $seen.ContainsKey($r.Path)) { $out.Add([pscustomobject]@{ Path = $r.Path; Change = 'Removed' }) } }
    return @($out.ToArray() | Sort-Object Path)
}

function Get-TcSnapshotAnomaly {
    <#
    .SYNOPSIS
        Decides whether a new snapshot looks like ransomware or mass deletion compared with the previous one.
    .DESCRIPTION
        Suspicious when any of these is true:
          - 5 or more files with a known ransomware extension (.locked, .encrypted, ...)
          - a ransom-note file appeared (READ_ME.txt, HOW_TO_DECRYPT.html, ...) together with renamed/changed files
          - 30 % or more of the previous files were modified or removed, and at least 20 files
        A suspicious snapshot is kept (it is evidence) but never chosen as a restore point.
    .EXAMPLE
        Get-TcSnapshotAnomaly -Previous $before -Current $after
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Previous,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Current,
        [ValidateRange(0.05, 1.0)][double]$ChangeRatio = 0.3,
        [ValidateRange(1, 100000)][int]$MinimumChanged = 20
    )
    $changes = @(Compare-TcBackupManifest -Reference $Previous -Difference $Current)
    $added = @($changes | Where-Object Change -eq 'Added')
    $lost = @($changes | Where-Object { $_.Change -in 'Modified', 'Removed' })
    $ratio = if ($Previous.Count -gt 0) { [math]::Round($lost.Count / $Previous.Count, 3) } else { 0 }
    $extensionHits = @($Current | Where-Object { [IO.Path]::GetExtension($_.Path).ToLowerInvariant() -in $script:SuspiciousExtensions })
    $notes = @($added | Where-Object { $_.Path -match $script:RansomNotePattern })

    $reasons = New-Object System.Collections.Generic.List[string]
    if ($extensionHits.Count -ge 5) { $reasons.Add("$($extensionHits.Count) file(s) with a ransomware extension (e.g. $($extensionHits[0].Path))") }
    if ($notes.Count -gt 0 -and $lost.Count -gt 0) { $reasons.Add("ransom note $($notes[0].Path)") }
    if ($ratio -ge $ChangeRatio -and $lost.Count -ge $MinimumChanged) { $reasons.Add([string]::Format($script:Invariant, '{0:0}% of the previous files modified or removed ({1})', ($ratio * 100), $lost.Count)) }

    return [pscustomobject]@{
        Suspicious    = $reasons.Count -gt 0
        Reason        = ($reasons.ToArray() -join '; ')
        Added         = $added.Count
        ModifiedOrRemoved = $lost.Count
        ChangeRatio   = $ratio
        ExtensionHits = $extensionHits.Count
    }
}

function Get-TcRetentionPlan {
    <#
    .SYNOPSIS
        Grandfather-father-son retention: which snapshots to keep and which to remove, with the reason.
    .DESCRIPTION
        Keeps the newest snapshot of each of the last -Daily calendar days, of each of the
        last -Weekly ISO weeks and of each of the last -Monthly months, plus always the
        newest snapshot. A snapshot younger than -MinimumAgeDays is never removed (on the
        offsite copy that is the immutability period). Returns one row per snapshot.
    .EXAMPLE
        Get-TcRetentionPlan -Snapshot (Get-TcBackupSnapshot -Repository D:\Backup -Job FS01-Shares) -Daily 14 -Weekly 8 -Monthly 12
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Snapshot,
        [ValidateRange(0, 3650)][int]$Daily = 14,
        [ValidateRange(0, 520)][int]$Weekly = 8,
        [ValidateRange(0, 120)][int]$Monthly = 12,
        [ValidateRange(0, 3650)][int]$MinimumAgeDays = 0,
        [datetime]$Now = (Get-Date)
    )
    $sorted = @($Snapshot | Sort-Object Time -Descending)
    $reasons = @{}
    foreach ($s in $sorted) { $reasons[$s.Id] = New-Object System.Collections.Generic.List[string] }
    if ($sorted.Count -eq 0) { return @() }
    $reasons[$sorted[0].Id].Add('newest')

    $calendar = $script:Invariant.Calendar
    $buckets = @(
        @{ Name = 'daily'; Count = $Daily; Key = { param($t) $t.ToString('yyyy-MM-dd', $script:Invariant) } }
        @{ Name = 'weekly'; Count = $Weekly; Key = { param($t)
                # ISO 8601 week: the week belongs to the year of its Thursday
                $thursday = $t.Date.AddDays(3 - ((([int]$t.DayOfWeek) + 6) % 7))
                '{0}-W{1:00}' -f $thursday.Year, $calendar.GetWeekOfYear($thursday, [Globalization.CalendarWeekRule]::FirstFourDayWeek, [DayOfWeek]::Monday) } }
        @{ Name = 'monthly'; Count = $Monthly; Key = { param($t) $t.ToString('yyyy-MM', $script:Invariant) } }
    )
    foreach ($b in $buckets) {
        $taken = New-Object System.Collections.Generic.List[string]
        foreach ($s in $sorted) {
            if ($taken.Count -ge $b.Count) { break }
            $key = & $b.Key $s.Time
            if ($taken -contains $key) { continue }
            $taken.Add($key)
            $reasons[$s.Id].Add("$($b.Name) $key")
        }
    }
    foreach ($s in $sorted) {
        if ($reasons[$s.Id].Count -eq 0 -and ($Now - $s.Time).TotalDays -lt $MinimumAgeDays) { $reasons[$s.Id].Add("locked until $($s.Time.AddDays($MinimumAgeDays).ToString('yyyy-MM-dd', $script:Invariant))") }
    }
    return @($sorted | ForEach-Object {
            $r = $reasons[$_.Id]
            [pscustomobject]@{ Id = $_.Id; Time = $_.Time; Action = $(if ($r.Count -gt 0) { 'Keep' } else { 'Remove' }); Reason = ($r.ToArray() -join ', ') }
        })
}

function ConvertFrom-TcRetention {
    <#
    .SYNOPSIS
        Parses the retention notation of backup-jobs.csv ('D14;W8;M12;L30') into Daily, Weekly, Monthly, LockDays.
    .EXAMPLE
        ConvertFrom-TcRetention 'D14;W8;M12'
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Text)
    $r = [ordered]@{ Daily = 0; Weekly = 0; Monthly = 0; LockDays = 0 }
    $names = @{ D = 'Daily'; W = 'Weekly'; M = 'Monthly'; L = 'LockDays' }
    foreach ($part in $Text.Split(';')) {
        if ($part -notmatch '^([DWML])(\d+)$') { throw "Bad retention part '$part' in '$Text' (expected e.g. D14;W8;M12;L30)" }
        $r[$names[$Matches[1]]] = [int]$Matches[2]
    }
    if ($r.Daily + $r.Weekly + $r.Monthly -eq 0) { throw "Retention '$Text' keeps nothing" }
    return [pscustomobject]$r
}

function Get-TcBackupJobStatus {
    <#
    .SYNOPSIS
        Checks one backup job against its RPO: age of the last good snapshot, partial runs, suspicious content.
    .DESCRIPTION
        PASS  last good snapshot within the RPO
        WARN  last run was partial (some files unreadable) or the last good one is older than the RPO
              by less than 50 %
        FAIL  no good snapshot within 1.5 x RPO, none at all, or the newest snapshot is suspicious
              (possible ransomware - the backups after it must not be trusted)
    .EXAMPLE
        Get-TcBackupJobStatus -JobId BJ-04 -RpoHours 4 -Snapshot $snapshots -Now (Get-Date)
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$JobId,
        [Parameter(Mandatory)][ValidateRange(1, 8760)][double]$RpoHours,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Snapshot,
        [datetime]$Now = (Get-Date)
    )
    $sorted = @($Snapshot | Sort-Object Time)
    if ($sorted.Count -eq 0) { return New-TcbResult 'Backup job' $JobId 'FAIL' 'no snapshot at all' }
    $newest = $sorted[-1]
    if ($newest.Suspicious) { return New-TcbResult 'Backup job' $JobId 'FAIL' "newest snapshot $($newest.Id) is suspicious: $($newest.Anomaly) - investigate (PB-04) before trusting any later backup" }
    $good = @($sorted | Where-Object { $_.Status -eq 'Complete' -and -not $_.Suspicious })
    if ($good.Count -eq 0) { return New-TcbResult 'Backup job' $JobId 'FAIL' 'no complete snapshot' }
    $age = ($Now - $good[-1].Time).TotalHours
    $text = '{0} snapshot(s); last good {1} ({2:N1} h ago, RPO {3} h)' -f $sorted.Count, $good[-1].Id, $age, $RpoHours
    if ($age -gt 1.5 * $RpoHours) { return New-TcbResult 'Backup job' $JobId 'FAIL' "$text - RPO missed" }
    if ($age -gt $RpoHours) { return New-TcbResult 'Backup job' $JobId 'WARN' "$text - RPO exceeded" }
    if ($newest.Status -ne 'Complete') { return New-TcbResult 'Backup job' $JobId 'WARN' "$text - newest run $($newest.Id) was $($newest.Status) ($($newest.Errors) unreadable file(s))" }
    return New-TcbResult 'Backup job' $JobId 'PASS' $text
}

function Find-TcRestorePoint {
    <#
    .SYNOPSIS
        Picks the snapshot to restore: the newest complete, non-suspicious one taken before a point in time.
    .EXAMPLE
        Find-TcRestorePoint -Snapshot $snapshots -Before '2027-03-15 13:10'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Snapshot,
        [datetime]$Before = [datetime]::MaxValue,
        [switch]$IncludeSuspicious
    )
    $candidates = @($Snapshot | Where-Object { $_.Time -lt $Before -and $_.Status -eq 'Complete' -and ($IncludeSuspicious -or -not $_.Suspicious) } | Sort-Object Time)
    if ($candidates.Count -eq 0) { return $null }
    return $candidates[-1]
}

function Measure-TcRecoveryObjective {
    <#
    .SYNOPSIS
        Compares an actual recovery with the targets: data lost (failure - restore point) vs RPO, downtime vs RTO.
    .EXAMPLE
        Measure-TcRecoveryObjective -FailureTime '2027-03-15 13:10' -RestorePointTime '2027-03-15 11:00' -RecoveryMinutes 35 -RpoHours 24 -RtoHours 4
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][datetime]$FailureTime,
        [Parameter(Mandatory)][datetime]$RestorePointTime,
        [Parameter(Mandatory)][ValidateRange(0, 1000000)][double]$RecoveryMinutes,
        [Parameter(Mandatory)][double]$RpoHours,
        [Parameter(Mandatory)][double]$RtoHours
    )
    $lossHours = [math]::Round(($FailureTime - $RestorePointTime).TotalHours, 2)
    if ($lossHours -lt 0) { throw 'The restore point is after the failure - it may contain the damage.' }
    $rtoHoursUsed = [math]::Round($RecoveryMinutes / 60, 2)
    [pscustomobject]@{
        DataLossHours = $lossHours
        RpoHours      = $RpoHours
        RpoMet        = $lossHours -le $RpoHours
        RecoveryHours = $rtoHoursUsed
        RtoHours      = $RtoHours
        RtoMet        = $rtoHoursUsed -le $RtoHours
        Status        = $(if ($lossHours -le $RpoHours -and $rtoHoursUsed -le $RtoHours) { 'PASS' } else { 'FAIL' })
    }
}

# ================================================================== backup, verify, copy, restore

function Invoke-TcBackup {
    <#
    .SYNOPSIS
        Backs up a folder into a repository as a new snapshot (incremental: unchanged files are not read again).
    .DESCRIPTION
        A file whose length and last-write time equal the previous snapshot's entry
        reuses that entry's hash (like restic / robocopy /XO). Every other file is
        copied into objects/ and hashed **from the copy**, so the stored hash
        describes exactly the bytes in the repository. Unreadable files (locked,
        access denied) are listed in Errors and make the snapshot 'Partial'. The
        new snapshot is compared with the previous one by Get-TcSnapshotAnomaly.
    .EXAMPLE
        Invoke-TcBackup -Repository \\TC-NAS01\backup\files -Source D:\Shares -Job FS01-Shares
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9-]{0,39}$')][string]$Job,
        [string[]]$Exclude = @(),
        [datetime]$Now = (Get-Date)
    )
    $Repository = Resolve-TcbPath $Repository
    $Source = Resolve-TcbPath $Source
    Assert-TcbRepository $Repository
    if (-not (Test-Path -LiteralPath $Source -PathType Container)) { throw "Source folder not found: $Source" }
    $sourceRoot = (Resolve-Path -LiteralPath $Source).ProviderPath.TrimEnd('\', '/')
    $repoRoot = (Resolve-Path -LiteralPath $Repository).ProviderPath.TrimEnd('\', '/')
    if (($repoRoot + [IO.Path]::DirectorySeparatorChar).StartsWith($sourceRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'The repository is inside the source folder - it would back itself up.'
    }
    $id = '{0}-{1}' -f $Job, $Now.ToString('yyyyMMdd-HHmmss', $script:Invariant)
    $snapDir = [IO.Path]::Combine($repoRoot, 'snapshots')
    if (Test-Path -LiteralPath ([IO.Path]::Combine($snapDir, "$id.json"))) { throw "Snapshot $id already exists" }

    $previous = Find-TcRestorePoint -Snapshot @(Get-TcBackupSnapshot -Repository $repoRoot -Job $Job) -IncludeSuspicious
    $previousManifest = @()
    $byPath = @{}
    if ($previous) {
        $previousManifest = @(Get-TcBackupManifest -Repository $repoRoot -SnapshotId $previous.Id)
        foreach ($p in $previousManifest) { $byPath[$p.Path] = $p }
    }
    if (-not $PSCmdlet.ShouldProcess("$Source -> $repoRoot", "Back up as snapshot $id")) { return }

    $manifest = New-Object System.Collections.Generic.List[object]
    $errors = New-Object System.Collections.Generic.List[string]
    $newObjects = 0; [long]$newBytes = 0; [long]$bytes = 0
    $tempDir = [IO.Path]::Combine($repoRoot, 'objects', 'tmp')
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

    foreach ($f in @(Get-ChildItem -LiteralPath $sourceRoot -Recurse -File -Force -ErrorAction SilentlyContinue -ErrorVariable listErrors)) {
        $rel = $f.FullName.Substring($sourceRoot.Length).TrimStart('\', '/').Replace('\', '/')
        if ($Exclude.Count -gt 0 -and (Test-TcbWildcard $rel $Exclude)) { continue }
        $ticks = $f.LastWriteTimeUtc.Ticks
        $old = $byPath[$rel]
        if ($old -and $old.Length -eq $f.Length -and $old.LastWriteUtcTicks -eq $ticks -and (Test-Path -LiteralPath (Get-TcbObjectPath $repoRoot $old.Sha256))) {
            $manifest.Add([pscustomobject]@{ Path = $rel; Length = $f.Length; LastWriteUtcTicks = $ticks; Sha256 = $old.Sha256 })
            $bytes += $f.Length
            continue
        }
        $temp = [IO.Path]::Combine($tempDir, [guid]::NewGuid().ToString('N'))
        try {
            [IO.File]::Copy($f.FullName, $temp, $true)
            $hash = Get-TcbSha256 $temp
            $target = Get-TcbObjectPath $repoRoot $hash
            if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $temp -Force }
            else {
                $dir = Split-Path -Parent $target
                if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
                [IO.File]::Move($temp, $target)
                $newObjects++; $newBytes += $f.Length
            }
            $manifest.Add([pscustomobject]@{ Path = $rel; Length = $f.Length; LastWriteUtcTicks = $ticks; Sha256 = $hash })
            $bytes += $f.Length
        }
        catch {
            $errors.Add("${rel}: $($_.Exception.Message)")
            if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
        }
    }
    foreach ($e in @($listErrors)) { if ($e) { $errors.Add("listing: $($e.Exception.Message)") } }

    $anomaly = Get-TcSnapshotAnomaly -Previous $previousManifest -Current $manifest.ToArray()
    $manifest.ToArray() | Sort-Object Path | Export-Csv -LiteralPath ([IO.Path]::Combine($snapDir, "$id.csv")) -NoTypeInformation -Encoding UTF8
    $record = [pscustomobject]@{
        Id         = $id
        Job        = $Job
        Source     = $sourceRoot
        Time       = $Now.ToString($script:TimeFormat, $script:Invariant)
        Files      = $manifest.Count
        Bytes      = $bytes
        NewObjects = $newObjects
        NewBytes   = $newBytes
        Errors     = $errors.Count
        ErrorList  = @($errors.ToArray() | Select-Object -First 50)
        Status     = $(if ($errors.Count -gt 0) { 'Partial' } else { 'Complete' })
        Suspicious = $anomaly.Suspicious
        Anomaly    = $anomaly.Reason
        Previous   = $(if ($previous) { $previous.Id } else { '' })
    }
    # the record is written last: a snapshot without it is incomplete and ignored
    $record | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath ([IO.Path]::Combine($snapDir, "$id.json")) -Encoding UTF8
    return @(Get-TcBackupSnapshot -Repository $repoRoot -Id $id)[0]
}

function Test-TcBackupObject {
    <#
    .SYNOPSIS
        Finds damaged backup data: objects that snapshots need but are missing, and (with -Full) objects whose content no longer matches their hash.
    .DESCRIPTION
        Returns one row per bad object: Sha256, Problem (Missing / Corrupt), Snapshots, Paths.
        No rows = every snapshot can be restored. -Full reads every object once (slow on
        a real NAS - run it weekly; the quick check runs daily).
    .EXAMPLE
        Test-TcBackupObject -Repository \\TC-NAS01\backup\files -Full
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [string]$SnapshotId,
        [switch]$Full
    )
    $Repository = Resolve-TcbPath $Repository
    Assert-TcbRepository $Repository
    $snapshots = @(if ($SnapshotId) { Get-TcBackupSnapshot -Repository $Repository -Id $SnapshotId } else { Get-TcBackupSnapshot -Repository $Repository })
    $needed = @{}
    foreach ($s in $snapshots) {
        foreach ($m in Get-TcBackupManifest -Repository $Repository -SnapshotId $s.Id) {
            if (-not $needed.ContainsKey($m.Sha256)) { $needed[$m.Sha256] = @{ Snapshots = New-Object System.Collections.Generic.List[string]; Paths = New-Object System.Collections.Generic.List[string] } }
            $entry = $needed[$m.Sha256]
            if (-not $entry.Snapshots.Contains($s.Id)) { $entry.Snapshots.Add($s.Id) }
            if (-not $entry.Paths.Contains($m.Path)) { $entry.Paths.Add($m.Path) }
        }
    }
    $bad = New-Object System.Collections.Generic.List[object]
    foreach ($hash in @($needed.Keys | Sort-Object)) {
        $path = Get-TcbObjectPath $Repository $hash
        $problem = $null
        if (-not (Test-Path -LiteralPath $path)) { $problem = 'Missing' }
        elseif ($Full -and (Get-TcbSha256 $path) -ne $hash) { $problem = 'Corrupt' }
        if ($problem) {
            $bad.Add([pscustomobject]@{ Sha256 = $hash; Problem = $problem; Snapshots = ($needed[$hash].Snapshots.ToArray() -join ';'); Paths = ($needed[$hash].Paths.ToArray() -join ';') })
        }
    }
    return @($bad.ToArray())
}

function Test-TcBackupRepository {
    <#
    .SYNOPSIS
        Integrity check of a repository as PASS/WARN/FAIL rows: every snapshot restorable, no incomplete snapshots, temp files.
    .EXAMPLE
        Test-TcBackupRepository -Repository \\TC-NAS01\backup\files -Full | Where-Object Status -ne PASS
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [string]$Name = $Repository,
        [switch]$Full
    )
    $Repository = Resolve-TcbPath $Repository
    $results = New-Object System.Collections.Generic.List[object]
    if (-not (Test-Path -LiteralPath ([IO.Path]::Combine($Repository, 'repository.json')))) {
        $results.Add((New-TcbResult 'Repository' $Name 'FAIL' 'not reachable or not a backup repository'))
        return $results.ToArray()
    }
    $snapshots = @(Get-TcBackupSnapshot -Repository $Repository)
    $bad = @(Test-TcBackupObject -Repository $Repository -Full:$Full)
    foreach ($s in $snapshots) {
        $hit = @($bad | Where-Object { ($_.Snapshots.Split(';')) -contains $s.Id })
        if ($hit.Count -eq 0) { $results.Add((New-TcbResult 'Snapshot' "$Name $($s.Id)" 'PASS' ('{0} files, {1:N1} MB, every object present{2}' -f $s.Files, ($s.Bytes / 1MB), $(if ($Full) { ' and hash-verified' } else { '' })))) }
        else {
            $paths = @($hit | ForEach-Object { $_.Paths.Split(';') } | Select-Object -First 3)
            $results.Add((New-TcbResult 'Snapshot' "$Name $($s.Id)" 'FAIL' ('{0} damaged object(s) ({1}) - e.g. {2}' -f $hit.Count, (@($hit.Problem | Sort-Object -Unique) -join '/'), ($paths -join ', '))))
        }
    }
    $folder = [IO.Path]::Combine($Repository, 'snapshots')
    foreach ($csv in @(Get-ChildItem -LiteralPath $folder -Filter '*.csv' -File)) {
        if (-not (Test-Path -LiteralPath ([IO.Path]::ChangeExtension($csv.FullName, '.json')))) {
            $results.Add((New-TcbResult 'Snapshot' "$Name $($csv.BaseName)" 'WARN' 'incomplete (no record) - an interrupted backup; ignored for restores'))
        }
    }
    $tmp = [IO.Path]::Combine($Repository, 'objects', 'tmp')
    if ((Test-Path -LiteralPath $tmp) -and @(Get-ChildItem -LiteralPath $tmp -File).Count -gt 0) {
        $results.Add((New-TcbResult 'Repository' $Name 'WARN' 'leftover temporary files from an interrupted backup'))
    }
    if ($snapshots.Count -eq 0) { $results.Add((New-TcbResult 'Repository' $Name 'WARN' 'no snapshots')) }
    return $results.ToArray()
}

function Copy-TcBackupRepository {
    <#
    .SYNOPSIS
        Backup copy job (3-2-1): copies snapshots and their objects to a second repository, verifying every object on arrival.
    .DESCRIPTION
        Never deletes anything in the destination (the offsite copy has its own retention
        and lock). An object that is damaged in the source is not copied; snapshots that
        need it are skipped and reported - copying bad data would only hide the problem.
    .EXAMPLE
        Copy-TcBackupRepository -Source \\TC-NAS01\backup\files -Destination X:\offsite\files
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination,
        [string]$Job,
        [datetime]$Now = (Get-Date)
    )
    $Source = Resolve-TcbPath $Source
    $Destination = Resolve-TcbPath $Destination
    Assert-TcbRepository $Source
    New-TcBackupRepository -Path $Destination -Name 'TechCorp offsite copy' -Now $Now -WhatIf:$false | Out-Null
    $have = @{}
    foreach ($s in Get-TcBackupSnapshot -Repository $Destination) { $have[$s.Id] = $true }
    $copied = 0; $objects = 0; [long]$bytes = 0
    $problems = New-Object System.Collections.Generic.List[string]
    $verified = @{}
    $sourceSnapshots = @(if ($Job) { Get-TcBackupSnapshot -Repository $Source -Job $Job } else { Get-TcBackupSnapshot -Repository $Source })
    foreach ($s in $sourceSnapshots) {
        if ($have.ContainsKey($s.Id)) { continue }
        if (-not $PSCmdlet.ShouldProcess($s.Id, "Copy to $Destination")) { continue }
        $ok = $true
        foreach ($m in Get-TcBackupManifest -Repository $Source -SnapshotId $s.Id) {
            if ($verified.ContainsKey($m.Sha256)) { if (-not $verified[$m.Sha256]) { $ok = $false }; continue }
            $target = Get-TcbObjectPath $Destination $m.Sha256
            if (Test-Path -LiteralPath $target) { $verified[$m.Sha256] = $true; continue }
            $from = Get-TcbObjectPath $Source $m.Sha256
            if (-not (Test-Path -LiteralPath $from)) { $problems.Add("$($s.Id): object for $($m.Path) missing in source"); $verified[$m.Sha256] = $false; $ok = $false; continue }
            $dir = Split-Path -Parent $target
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            $temp = "$target.part"
            [IO.File]::Copy($from, $temp, $true)
            if ((Get-TcbSha256 $temp) -ne $m.Sha256) {
                Remove-Item -LiteralPath $temp -Force
                $problems.Add("$($s.Id): object for $($m.Path) is corrupt in the source - not copied")
                $verified[$m.Sha256] = $false; $ok = $false; continue
            }
            [IO.File]::Move($temp, $target)
            $verified[$m.Sha256] = $true; $objects++; $bytes += $m.Length
        }
        if (-not $ok) { continue }
        foreach ($ext in '.csv', '.json') {
            Copy-Item -LiteralPath ([IO.Path]::Combine($Source, 'snapshots', "$($s.Id)$ext")) -Destination ([IO.Path]::Combine($Destination, 'snapshots', "$($s.Id)$ext")) -Force
        }
        $copied++
    }
    return [pscustomobject]@{ Snapshots = $copied; Objects = $objects; Bytes = $bytes; Problems = $problems.ToArray() }
}

function Repair-TcBackupObject {
    <#
    .SYNOPSIS
        Replaces missing or corrupt objects in one repository with verified good copies from another (e.g. the offsite copy).
    .EXAMPLE
        Repair-TcBackupObject -Repository \\TC-NAS01\backup\files -From X:\offsite\files
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$From
    )
    $Repository = Resolve-TcbPath $Repository
    $From = Resolve-TcbPath $From
    Assert-TcbRepository $From
    $repaired = New-Object System.Collections.Generic.List[object]
    foreach ($b in Test-TcBackupObject -Repository $Repository -Full) {
        $good = Get-TcbObjectPath $From $b.Sha256
        $status = 'Unrepairable'
        if ((Test-Path -LiteralPath $good) -and (Get-TcbSha256 $good) -eq $b.Sha256) {
            if ($PSCmdlet.ShouldProcess($b.Sha256, "Replace $($b.Problem.ToLowerInvariant()) object from $From")) {
                $target = Get-TcbObjectPath $Repository $b.Sha256
                $dir = Split-Path -Parent $target
                if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
                Copy-Item -LiteralPath $good -Destination $target -Force
                $status = 'Repaired'
            }
            else { $status = 'WouldRepair' }
        }
        $repaired.Add([pscustomobject]@{ Sha256 = $b.Sha256; Problem = $b.Problem; Paths = $b.Paths; Result = $status })
    }
    return @($repaired.ToArray())
}

function Restore-TcBackupSnapshot {
    <#
    .SYNOPSIS
        Restores a snapshot (or part of it) to a folder and proves every restored file by its SHA-256.
    .DESCRIPTION
        -Include limits the restore to paths/folders ('Departments/HR', '*.xlsx').
        An existing file with the right content is left alone; an existing file with
        different content is only overwritten with -Force. Objects that are missing or
        corrupt in the repository are taken from -FallbackRepository (the offsite copy)
        when given - objects are named by content, so any snapshot there will do.
        Returns a summary with per-file problems; restored files get their original
        last-write time back.
    .EXAMPLE
        Restore-TcBackupSnapshot -Repository \\TC-NAS01\backup\files -SnapshotId FS01-Shares-20270315-110000 -Destination D:\Restore\HD-2027-0101 -Include 'Departments/Finance/Budget 2027.xlsx'
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$SnapshotId,
        [Parameter(Mandatory)][string]$Destination,
        [string[]]$Include = @(),
        [string]$FallbackRepository,
        [switch]$Force
    )
    $Repository = Resolve-TcbPath $Repository
    $Destination = Resolve-TcbPath $Destination
    $FallbackRepository = Resolve-TcbPath $FallbackRepository
    Assert-TcbRepository $Repository
    $started = [Diagnostics.Stopwatch]::StartNew()
    $manifest = @(Get-TcBackupManifest -Repository $Repository -SnapshotId $SnapshotId)
    if ($Include.Count -gt 0) { $manifest = @($manifest | Where-Object { Test-TcbWildcard $_.Path $Include }) }
    if ($manifest.Count -eq 0) { throw "Nothing in snapshot $SnapshotId matches '$($Include -join ', ')'" }
    $restored = 0; $unchanged = 0; $fromFallback = 0; [long]$bytes = 0
    $problems = New-Object System.Collections.Generic.List[string]
    $verifiedObjects = @{}
    foreach ($m in $manifest) {
        $target = Join-TcbRelativePath $Destination $m.Path
        if (Test-Path -LiteralPath $target) {
            if ((Get-TcbSha256 $target) -eq $m.Sha256) { $unchanged++; continue }
            if (-not $Force) { $problems.Add("$($m.Path): exists with different content (use -Force or restore to a new folder)"); continue }
        }
        $object = Get-TcbObjectPath $Repository $m.Sha256
        $usedFallback = $false
        if (-not $verifiedObjects.ContainsKey($m.Sha256)) {
            $verifiedObjects[$m.Sha256] = (Test-Path -LiteralPath $object) -and ((Get-TcbSha256 $object) -eq $m.Sha256)
        }
        if (-not $verifiedObjects[$m.Sha256]) {
            $alt = if ($FallbackRepository) { Get-TcbObjectPath $FallbackRepository $m.Sha256 } else { $null }
            if ($alt -and (Test-Path -LiteralPath $alt) -and (Get-TcbSha256 $alt) -eq $m.Sha256) { $object = $alt; $usedFallback = $true }
            else { $problems.Add("$($m.Path): backup object missing or corrupt$(if ($FallbackRepository) { ' in both repositories' })"); continue }
        }
        if (-not $PSCmdlet.ShouldProcess($target, "Restore from $SnapshotId")) { continue }
        $dir = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $temp = "$target.tc-restore"
        [IO.File]::Copy($object, $temp, $true)
        if ((Get-TcbSha256 $temp) -ne $m.Sha256) { Remove-Item -LiteralPath $temp -Force; $problems.Add("$($m.Path): copy did not verify"); continue }
        if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Force }
        [IO.File]::Move($temp, $target)
        [IO.File]::SetLastWriteTimeUtc($target, [datetime]::new($m.LastWriteUtcTicks, [DateTimeKind]::Utc))
        $restored++; $bytes += $m.Length
        if ($usedFallback) { $fromFallback++ }
    }
    $started.Stop()
    return [pscustomobject]@{
        SnapshotId   = $SnapshotId
        Destination  = $Destination
        Selected     = $manifest.Count
        Restored     = $restored
        Unchanged    = $unchanged
        FromFallback = $fromFallback
        Failed       = $problems.Count
        Bytes        = $bytes
        Seconds      = [math]::Round($started.Elapsed.TotalSeconds, 2)
        Problems     = $problems.ToArray()
    }
}

function Test-TcRestoredData {
    <#
    .SYNOPSIS
        Proves a restored folder against a snapshot manifest: every expected file present with the same SHA-256, nothing extra.
    .EXAMPLE
        Test-TcRestoredData -Path D:\Restore\Sales -Manifest $manifest -Prefix 'Departments/Sales'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Manifest,
        [string]$Prefix = ''
    )
    $Path = Resolve-TcbPath $Path
    $prefixText = $Prefix.Trim('/')
    $expected = @{}
    foreach ($m in $Manifest) {
        if ($prefixText -and -not $m.Path.StartsWith("$prefixText/", [StringComparison]::OrdinalIgnoreCase)) { continue }
        $expected[$m.Path] = $m.Sha256
    }
    $missing = 0; $different = 0; $extra = 0
    $examples = New-Object System.Collections.Generic.List[string]
    foreach ($rel in $expected.Keys) {
        $file = Join-TcbRelativePath $Path $rel
        if (-not (Test-Path -LiteralPath $file)) { $missing++; if ($examples.Count -lt 3) { $examples.Add("missing $rel") }; continue }
        if ((Get-TcbSha256 $file) -ne $expected[$rel]) { $different++; if ($examples.Count -lt 3) { $examples.Add("different $rel") } }
    }
    $scope = if ($prefixText) { Join-TcbRelativePath $Path $prefixText } else { $Path }
    if (Test-Path -LiteralPath $scope) {
        $root = (Resolve-Path -LiteralPath $Path).ProviderPath.TrimEnd('\', '/')
        foreach ($f in @(Get-ChildItem -LiteralPath $scope -Recurse -File -Force)) {
            $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
            if (-not $expected.ContainsKey($rel)) { $extra++; if ($examples.Count -lt 3) { $examples.Add("extra $rel") } }
        }
    }
    [pscustomobject]@{
        Expected  = $expected.Count
        Verified  = $expected.Count - $missing - $different
        Missing   = $missing
        Different = $different
        Extra     = $extra
        Match     = ($missing + $different + $extra) -eq 0
        Examples  = ($examples.ToArray() -join '; ')
    }
}

function Remove-TcBackupSnapshot {
    <#
    .SYNOPSIS
        Deletes snapshots (record first, then manifest) and, with -Prune, the objects no snapshot needs any more.
    .EXAMPLE
        Get-TcRetentionPlan -Snapshot $s | Where-Object Action -eq Remove | ForEach-Object { Remove-TcBackupSnapshot -Repository $r -SnapshotId $_.Id }
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)][string]$Repository,
        [string[]]$SnapshotId = @(),
        [switch]$Prune
    )
    $Repository = Resolve-TcbPath $Repository
    Assert-TcbRepository $Repository
    $removed = 0; $objects = 0; [long]$freed = 0
    foreach ($id in $SnapshotId) {
        $json = [IO.Path]::Combine($Repository, 'snapshots', "$id.json")
        if (-not (Test-Path -LiteralPath $json)) { throw "Snapshot not found: $id" }
        if ($PSCmdlet.ShouldProcess($id, 'Delete snapshot')) {
            Remove-Item -LiteralPath $json -Force
            Remove-Item -LiteralPath ([IO.Path]::Combine($Repository, 'snapshots', "$id.csv")) -Force -ErrorAction SilentlyContinue
            $removed++
        }
    }
    if ($Prune) {
        $needed = @{}
        foreach ($csv in @(Get-ChildItem -LiteralPath ([IO.Path]::Combine($Repository, 'snapshots')) -Filter '*.csv' -File)) {
            foreach ($row in Import-Csv -LiteralPath $csv.FullName -Encoding UTF8) { $needed[$row.Sha256] = $true }
        }
        foreach ($o in @(Get-ChildItem -LiteralPath ([IO.Path]::Combine($Repository, 'objects')) -Recurse -File)) {
            if ($o.Directory.Name -eq 'tmp' -or -not $needed.ContainsKey($o.Name)) {
                if ($PSCmdlet.ShouldProcess($o.Name, 'Delete unreferenced object')) { $freed += $o.Length; Remove-Item -LiteralPath $o.FullName -Force; $objects++ }
            }
        }
    }
    return [pscustomobject]@{ Snapshots = $removed; Objects = $objects; BytesFreed = $freed }
}

Export-ModuleMember -Function @(
    'New-TcBackupRepository', 'Get-TcBackupSnapshot', 'Get-TcBackupManifest', 'Compare-TcBackupManifest',
    'Get-TcSnapshotAnomaly', 'Get-TcRetentionPlan', 'ConvertFrom-TcRetention', 'Get-TcBackupJobStatus',
    'Find-TcRestorePoint', 'Measure-TcRecoveryObjective', 'Invoke-TcBackup', 'Test-TcBackupObject',
    'Test-TcBackupRepository', 'Copy-TcBackupRepository', 'Repair-TcBackupObject', 'Restore-TcBackupSnapshot',
    'Test-TcRestoredData', 'Remove-TcBackupSnapshot'
)
