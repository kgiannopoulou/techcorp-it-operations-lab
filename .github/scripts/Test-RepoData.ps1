<#
.SYNOPSIS
    Validates the repository's source data and internal Markdown links.

.DESCRIPTION
    Checks that the CSV "single sources of truth" are consistent with each other:
      - 00-company-overview/data/employees.csv
      - 01-office-deployment/equipment-inventory/hardware-inventory.csv
      - 02-network-infrastructure/ip-addressing/vlan-subnets.csv
      - 02-network-infrastructure/switching/switch-port-plan.csv (+ tc-sw01.cfg)
    and that every relative link in every Markdown file points to a file that exists.

    Runs on Windows PowerShell 5.1 and PowerShell 7+ (used by GitHub Actions).

.EXAMPLE
    ./.github/scripts/Test-RepoData.ps1
    Exit code 0 = all checks passed, 1 = at least one failure.
#>
[CmdletBinding()]
param(
    [string]$Root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
)

$ErrorActionPreference = 'Stop'
$script:Failures = New-Object System.Collections.Generic.List[string]

function Add-Failure([string]$Message) { $script:Failures.Add($Message) }

function ConvertTo-UInt32Ip([string]$Ip) {
    $bytes = ([System.Net.IPAddress]::Parse($Ip)).GetAddressBytes()
    [Array]::Reverse($bytes)
    return [BitConverter]::ToUInt32($bytes, 0)
}

function Test-IpInSubnet([string]$Ip, [string]$Cidr) {
    $net, $len = $Cidr.Split('/')
    $mask = if ([int]$len -eq 0) { [uint32]0 } else { [uint32]([math]::Pow(2, 32) - [math]::Pow(2, 32 - [int]$len)) }
    return ((ConvertTo-UInt32Ip $Ip) -band $mask) -eq ((ConvertTo-UInt32Ip $net) -band $mask)
}

$employeesPath = Join-Path $Root '00-company-overview/data/employees.csv'
$inventoryPath = Join-Path $Root '01-office-deployment/equipment-inventory/hardware-inventory.csv'
$vlanPath      = Join-Path $Root '02-network-infrastructure/ip-addressing/vlan-subnets.csv'

$employees = @(Import-Csv $employeesPath)
$inventory = @(Import-Csv $inventoryPath)
$vlans     = @(Import-Csv $vlanPath)

# ---------- Employees ----------
if ($employees.Count -ne 20) { Add-Failure "employees.csv: expected 20 employees, found $($employees.Count)" }

foreach ($col in 'EmployeeID', 'Username', 'AssetTag') {
    $employees | Group-Object $col | Where-Object Count -gt 1 | ForEach-Object {
        Add-Failure "employees.csv: duplicate $col '$($_.Name)'"
    }
}

$usernames = @{}
$employees | ForEach-Object { $usernames[$_.Username] = $_ }

foreach ($e in $employees) {
    $expected = ('{0}.{1}' -f $e.FirstName, $e.LastName).ToLowerInvariant()
    if ($e.Username -ne $expected) { Add-Failure "employees.csv: $($e.EmployeeID) username '$($e.Username)' should be '$expected'" }
    if ($e.Username.Length -gt 20) { Add-Failure "employees.csv: $($e.Username) exceeds 20 characters (sAMAccountName limit)" }
    if ($e.Manager -and -not $usernames.ContainsKey($e.Manager)) { Add-Failure "employees.csv: $($e.EmployeeID) manager '$($e.Manager)' does not exist" }
}

# ---------- Inventory ----------
$inventory | Group-Object AssetTag | Where-Object Count -gt 1 | ForEach-Object {
    Add-Failure "hardware-inventory.csv: duplicate AssetTag '$($_.Name)'"
}

$byTag = @{}
$inventory | ForEach-Object { $byTag[$_.AssetTag] = $_ }

foreach ($e in $employees) {
    $asset = $byTag[$e.AssetTag]
    if (-not $asset) { Add-Failure "inventory: employee $($e.Username) has laptop $($e.AssetTag) which is not in the inventory"; continue }
    if ($asset.AssignedTo -ne $e.Username) { Add-Failure "inventory: $($e.AssetTag) is assigned to '$($asset.AssignedTo)' but employees.csv says '$($e.Username)'" }
}

foreach ($a in $inventory) {
    if ($a.Hostname -and $a.Hostname.Length -gt 15) { Add-Failure "inventory: hostname '$($a.Hostname)' exceeds 15 characters (NetBIOS limit)" }
    if ($a.Hostname -and $a.Hostname -cne $a.Hostname.ToUpperInvariant()) { Add-Failure "inventory: hostname '$($a.Hostname)' must be upper-case" }
    if ($a.AssetTag -notmatch '^TC-[A-Z0-9]+(-\d{3})?$') { Add-Failure "inventory: asset tag '$($a.AssetTag)' does not follow naming convention" }
}

# ---------- IP plan ----------
$subnetByVlan = @{}
foreach ($v in $vlans) { if ($v.Subnet -match '/') { $subnetByVlan[$v.VLAN] = $v.Subnet } }

$static = @($inventory | Where-Object { $_.IPAddress -match '^\d+\.\d+\.\d+\.\d+$' })
$static | Group-Object IPAddress | Where-Object Count -gt 1 | ForEach-Object {
    Add-Failure "inventory: IP $($_.Name) used by more than one asset ($(($_.Group.AssetTag) -join ', '))"
}
foreach ($a in $static) {
    $cidr = $subnetByVlan[$a.VLAN]
    if (-not $cidr) { Add-Failure "inventory: $($a.AssetTag) is on VLAN '$($a.VLAN)' which is not defined in vlan-subnets.csv"; continue }
    if (-not (Test-IpInSubnet $a.IPAddress $cidr)) { Add-Failure "inventory: $($a.AssetTag) IP $($a.IPAddress) is outside VLAN $($a.VLAN) subnet $cidr" }
}

# ---------- Switch port plan vs VLANs, inventory and generated config ----------
$portPlanPath = Join-Path $Root '02-network-infrastructure/switching/switch-port-plan.csv'
$switchCfgPath = Join-Path $Root '02-network-infrastructure/switching/tc-sw01.cfg'
$ports = @(Import-Csv $portPlanPath)
$validVlans = @($vlans | ForEach-Object { $_.VLAN })
if ($ports.Count -ne 48) { Add-Failure "switch-port-plan.csv: expected 48 ports, found $($ports.Count)" }
$ports | Group-Object Port | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "switch-port-plan.csv: duplicate port $($_.Name)" }

$cfgText = Get-Content -Raw -Encoding UTF8 $switchCfgPath
$cfgBlocks = @{}
foreach ($m in [regex]::Matches($cfgText, '(?ms)^interface (Gi1/0/\d+)\r?\n(.*?)^!')) { $cfgBlocks[$m.Groups[1].Value] = $m.Groups[2].Value }

foreach ($p in $ports) {
    if ($p.Mode -notin 'access', 'trunk', 'lacp') { Add-Failure "switch-port-plan.csv: port $($p.Port) has invalid mode '$($p.Mode)'"; continue }
    $used = @()
    if ($p.Mode -eq 'trunk') { $used += $p.NativeVLAN; $used += $p.AllowedVLANs.Split(',') } else { $used += $p.AccessVLAN }
    foreach ($v in $used) { if ($v -notin $validVlans) { Add-Failure "switch-port-plan.csv: port $($p.Port) uses VLAN '$v' not defined in vlan-subnets.csv" } }
    if ($p.Device -and -not $byTag.ContainsKey($p.Device)) { Add-Failure "switch-port-plan.csv: port $($p.Port) device '$($p.Device)' is not in hardware-inventory.csv" }

    $block = $cfgBlocks[$p.Interface]
    if (-not $block) { Add-Failure "tc-sw01.cfg: no 'interface $($p.Interface)' block"; continue }
    if ($p.Mode -eq 'trunk') {
        if ($block -notmatch "switchport trunk allowed vlan $([regex]::Escape($p.AllowedVLANs))\s") { Add-Failure "tc-sw01.cfg: $($p.Interface) allowed VLANs differ from port plan ($($p.AllowedVLANs))" }
        if ($block -notmatch "switchport trunk native vlan $($p.NativeVLAN)\s") { Add-Failure "tc-sw01.cfg: $($p.Interface) native VLAN differs from port plan ($($p.NativeVLAN))" }
    }
    elseif ($block -notmatch "switchport access vlan $($p.AccessVLAN)\s") { Add-Failure "tc-sw01.cfg: $($p.Interface) access VLAN differs from port plan ($($p.AccessVLAN))" }
    if (($p.AdminState -eq 'down') -ne ($block -match '(?m)^ shutdown\s*$')) { Add-Failure "tc-sw01.cfg: $($p.Interface) admin state differs from port plan ($($p.AdminState))" }
}

# ---------- Security data (M9): control register, hardening baseline, ASR rules, privileged access ----------
$brText = Get-Content -Raw -Encoding UTF8 (Join-Path $Root '00-company-overview/business-requirements.md')
$knownBr = @{}
foreach ($m in [regex]::Matches($brText, '\|\s*(BR-\d{2})\s*\|')) { $knownBr[$m.Groups[1].Value] = $true }
$gpoSettings = @(Import-Csv (Join-Path $Root '03-windows-server/group-policy/gpo-registry-settings.csv'))
$adGroups = @(Import-Csv (Join-Path $Root '03-windows-server/users-and-groups/ad-groups.csv'))
$adminAccounts = @(Import-Csv (Join-Path $Root '03-windows-server/users-and-groups/admin-accounts.csv'))
$cloudAdmins = @(Import-Csv (Join-Path $Root '05-microsoft-365/tenant/cloud-admins.csv'))

$controls = @(Import-Csv (Join-Path $Root '08-cybersecurity/security-controls.csv'))
$controls | Group-Object ControlID | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "security-controls.csv: duplicate ControlID $($_.Name)" }
foreach ($c in $controls) {
    if ($c.ControlID -notmatch '^SEC-\d{2}$') { Add-Failure "security-controls.csv: bad ControlID '$($c.ControlID)'" }
    if ($c.Status -notin 'Automated check', 'Designed', 'Planned') { Add-Failure "security-controls.csv: $($c.ControlID) status '$($c.Status)' (Automated check / Designed / Planned)" }
    foreach ($br in $c.Requirement.Split(';')) { if (-not $knownBr.ContainsKey($br)) { Add-Failure "security-controls.csv: $($c.ControlID) requirement '$br' is not in business-requirements.md" } }
    foreach ($n in $c.CIS.Split(';')) { if ($n -notmatch '^\d+$' -or [int]$n -lt 1 -or [int]$n -gt 18) { Add-Failure "security-controls.csv: $($c.ControlID) CIS control '$n' must be 1-18" } }
    if (-not (Test-Path (Join-Path $Root $c.Verification))) { Add-Failure "security-controls.csv: $($c.ControlID) verification '$($c.Verification)' does not exist" }
}

$baseline = @(Import-Csv (Join-Path $Root '08-cybersecurity/hardening/hardening-baseline.csv'))
$baseline | Group-Object CheckID | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "hardening-baseline.csv: duplicate CheckID $($_.Name)" }
$mpToGpo = @{ MAPSReporting = 'SpynetReporting'; SubmitSamplesConsent = 'SubmitSamplesConsent'; CloudBlockLevel = 'MpCloudBlockLevel'; PUAProtection = 'PUAProtection'; EnableNetworkProtection = 'EnableNetworkProtection' }
foreach ($b in $baseline) {
    $id = $b.CheckID
    if ($id -notmatch '^HB-\d{2}$') { Add-Failure "hardening-baseline.csv: bad CheckID '$id'" }
    if ($b.Type -notin 'Registry', 'Service', 'DefenderStatus', 'DefenderPreference') { Add-Failure "hardening-baseline.csv: $id type '$($b.Type)'" }
    if ($b.Operator -notin 'eq', 'le', 'ge') { Add-Failure "hardening-baseline.csv: $id operator '$($b.Operator)'" }
    if ($b.Severity -notin 'High', 'Medium') { Add-Failure "hardening-baseline.csv: $id severity '$($b.Severity)'" }
    if ($b.AbsentOk -notin 'Yes', 'No') { Add-Failure "hardening-baseline.csv: $id AbsentOk must be Yes or No" }
    foreach ($a in $b.AppliesTo.Split(';')) { if ($a -notin 'All', 'Workstation', 'Server', 'DomainController') { Add-Failure "hardening-baseline.csv: $id applies to unknown role '$a'" } }
    if (-not $knownBr.ContainsKey($b.Requirement)) { Add-Failure "hardening-baseline.csv: $id requirement '$($b.Requirement)' unknown" }
    if ($b.Type -eq 'Registry' -and $b.Path -notmatch '^HKLM\\') { Add-Failure "hardening-baseline.csv: $id registry path must start with HKLM\" }
    if ($b.Source -like 'GPO *') {
        $gpo = $b.Source.Substring(4)
        if ($b.Type -eq 'Registry') { $match = @($gpoSettings | Where-Object { $_.GPO -eq $gpo -and $_.Key -eq $b.Path -and $_.ValueName -eq $b.Name }) }
        elseif ($b.Type -eq 'DefenderPreference' -and $mpToGpo.ContainsKey($b.Name)) { $match = @($gpoSettings | Where-Object { $_.GPO -eq $gpo -and $_.ValueName -eq $mpToGpo[$b.Name] }) }
        else { $match = @(); Add-Failure "hardening-baseline.csv: $id ($($b.Type)) cannot come from a GPO registry value" }
        if ($match.Count -ne 1) { Add-Failure "hardening-baseline.csv: $id expects $gpo to set $($b.Name) - found $($match.Count) row(s) in gpo-registry-settings.csv" }
        elseif ($b.Operator -eq 'eq' -and $match[0].Value -ne $b.Expected) { Add-Failure "hardening-baseline.csv: $id expects $($b.Expected) but $gpo sets $($match[0].Value)" }
        elseif ($b.Operator -eq 'le' -and [int]$match[0].Value -gt [int]$b.Expected) { Add-Failure "hardening-baseline.csv: $id expects <= $($b.Expected) but $gpo sets $($match[0].Value)" }
        elseif ($b.Operator -eq 'ge' -and [int]$match[0].Value -lt [int]$b.Expected) { Add-Failure "hardening-baseline.csv: $id expects >= $($b.Expected) but $gpo sets $($match[0].Value)" }
    }
}

$asrRules = @(Import-Csv (Join-Path $Root '08-cybersecurity/endpoint-protection/asr-rules.csv'))
$asrRules | Group-Object RuleId | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "asr-rules.csv: duplicate rule $($_.Name)" }
$asrGpo = @($gpoSettings | Where-Object { $_.GPO -eq 'C-AllComputers-Defender' -and $_.Key -like '*\ASR\Rules' })
$asrAction = @{ Block = '1'; Audit = '2'; Warn = '6' }
foreach ($r in $asrRules) {
    if ($r.RuleId -cnotmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { Add-Failure "asr-rules.csv: '$($r.RuleId)' is not a lower-case GUID" }
    if (-not $asrAction.ContainsKey($r.Mode)) { Add-Failure "asr-rules.csv: $($r.RuleId) mode '$($r.Mode)' (Block / Audit / Warn)"; continue }
    $g = @($asrGpo | Where-Object ValueName -eq $r.RuleId)
    if ($g.Count -ne 1 -or $g[0].Value -ne $asrAction[$r.Mode]) { Add-Failure "asr-rules.csv: $($r.RuleId) ($($r.Mode)) is not set to $($asrAction[$r.Mode]) in C-AllComputers-Defender" }
}
foreach ($g in $asrGpo) { if ($g.ValueName -notin $asrRules.RuleId) { Add-Failure "gpo-registry-settings.csv: ASR rule $($g.ValueName) is not in asr-rules.csv" } }

$privileged = @(Import-Csv (Join-Path $Root '08-cybersecurity/access-control/privileged-access.csv'))
$privileged | Group-Object { "$($_.Directory)|$($_.Group)" } | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "privileged-access.csv: duplicate $($_.Name)" }
$adminNames = @($adminAccounts | ForEach-Object Username) + 'Administrator'
foreach ($p in $privileged) {
    $members = @($p.ApprovedMembers.Split(';') | Where-Object { $_ })
    if (-not $usernames.ContainsKey($p.Owner)) { Add-Failure "privileged-access.csv: $($p.Group) owner '$($p.Owner)' is not an employee" }
    if ($p.Directory -eq 'AD') {
        foreach ($m in $members) { if ($m -notin $adminNames) { Add-Failure "privileged-access.csv: AD $($p.Group) approves '$m' - only Administrator and admin-accounts.csv accounts may be privileged" } }
        $defined = @($adGroups | Where-Object Name -eq $p.Group)
        if ($defined.Count -eq 1) {
            $planned = @($defined[0].Members.Split(';') | Where-Object { $_ } | Sort-Object)
            if (($planned -join ';') -ne (@($members | Sort-Object) -join ';')) { Add-Failure "privileged-access.csv: $($p.Group) approves '$($p.ApprovedMembers)' but ad-groups.csv plans '$($defined[0].Members)'" }
        }
    }
    elseif ($p.Directory -eq 'Entra') {
        foreach ($m in $members) {
            $admin = @($cloudAdmins | Where-Object Account -eq $m)
            if ($admin.Count -ne 1 -or $p.Group -notin $admin[0].Roles.Split(';')) { Add-Failure "privileged-access.csv: Entra '$($p.Group)' approves '$m' but cloud-admins.csv does not give it that role" }
        }
    }
    else { Add-Failure "privileged-access.csv: directory '$($p.Directory)' must be AD or Entra" }
}
foreach ($a in $cloudAdmins) {
    foreach ($role in $a.Roles.Split(';')) {
        $row = @($privileged | Where-Object { $_.Directory -eq 'Entra' -and $_.Group -eq $role })
        if ($row.Count -ne 1 -or $a.Account -notin $row[0].ApprovedMembers.Split(';')) { Add-Failure "cloud-admins.csv: $($a.Account) holds '$role' which privileged-access.csv does not approve" }
    }
}

# ---------- Backup data (M10): job register, failure simulations, restore-test log ----------
$hostNames = @{}
foreach ($a in $inventory) { if ($a.Hostname) { $hostNames[$a.Hostname] = $true } }
function Get-RetentionMaxAge([string]$Text) {
    # D14;W8;M12;L30 -> longest age in days a restore point can reach, or -1 when malformed
    $d = 0; $w = 0; $m = 0
    foreach ($part in $Text.Split(';')) {
        if ($part -notmatch '^([DWML])(\d+)$') { return -1 }
        switch ($Matches[1]) { 'D' { $d = [int]$Matches[2] } 'W' { $w = [int]$Matches[2] } 'M' { $m = [int]$Matches[2] } }
    }
    if ($d + $w + $m -eq 0) { return -1 }
    return [math]::Max($d, [math]::Max($w * 7, $m * 31))
}

$backupJobs = @(Import-Csv (Join-Path $Root '09-backup-disaster-recovery/backup-strategy/backup-jobs.csv'))
$backupJobs | Group-Object JobID | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "backup-jobs.csv: duplicate JobID $($_.Name)" }
$jobById = @{}
foreach ($j in $backupJobs) {
    $id = $j.JobID
    $jobById[$id] = $j
    if ($id -notmatch '^BJ-\d{2}$') { Add-Failure "backup-jobs.csv: bad JobID '$id'" }
    if ($j.System -ne 'M365' -and -not $hostNames.ContainsKey($j.System)) { Add-Failure "backup-jobs.csv: $id system '$($j.System)' is not in hardware-inventory.csv" }
    if ($j.Primary -like 'TC-*' -and -not $hostNames.ContainsKey($j.Primary)) { Add-Failure "backup-jobs.csv: $id primary target '$($j.Primary)' is not in hardware-inventory.csv" }
    foreach ($br in $j.Requirement.Split(';')) { if (-not $knownBr.ContainsKey($br)) { Add-Failure "backup-jobs.csv: $id requirement '$br' is not in business-requirements.md" } }
    $rpo = 0.0; $rto = 0.0
    if (-not [double]::TryParse($j.RpoHours, [ref]$rpo) -or $rpo -le 0) { Add-Failure "backup-jobs.csv: $id RpoHours '$($j.RpoHours)' must be a positive number" }
    if (-not [double]::TryParse($j.RtoHours, [ref]$rto) -or $rto -le 0) { Add-Failure "backup-jobs.csv: $id RtoHours '$($j.RtoHours)' must be a positive number" }
    if ($j.Requirement -match 'BR-21' -and $rpo -gt 24) { Add-Failure "backup-jobs.csv: $id claims BR-21 but its RPO is $rpo h (BR-21: <= 24 h)" }
    if ($j.Requirement -match 'BR-22' -and $rto -gt 8) { Add-Failure "backup-jobs.csv: $id claims BR-22 but its RTO is $rto h (BR-22: <= 1 business day)" }
    if (-not (Test-Path (Join-Path $Root $j.Runbook))) { Add-Failure "backup-jobs.csv: $id runbook '$($j.Runbook)' does not exist" }
    $keepDays = Get-RetentionMaxAge $j.Retention
    if ($keepDays -lt 0) { Add-Failure "backup-jobs.csv: $id retention '$($j.Retention)' is malformed (e.g. D14;W8;M12;L30)" }
    if ($j.CopyRetention -ne '-' -and (Get-RetentionMaxAge $j.CopyRetention) -lt 0) { Add-Failure "backup-jobs.csv: $id copy retention '$($j.CopyRetention)' is malformed" }
    if ($j.Data -match 'AD database|system state' -or $j.Name -match 'system state') {
        foreach ($r in @($j.Retention, $j.CopyRetention) | Where-Object { $_ -ne '-' }) {
            if ((Get-RetentionMaxAge $r) -ge 180) { Add-Failure "backup-jobs.csv: $id keeps AD data for $(Get-RetentionMaxAge $r) days ($r) - must stay below the 180-day tombstone lifetime" }
        }
    }
    if (-not $j.Schedule -or -not $j.LabMethod) { Add-Failure "backup-jobs.csv: $id needs a Schedule and a LabMethod" }
}

$simulations = @(Import-Csv (Join-Path $Root '09-backup-disaster-recovery/restore-testing/failure-simulations.csv'))
$simulations | Group-Object SimID | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "failure-simulations.csv: duplicate SimID $($_.Name)" }
$drillText = Get-Content -Raw -Encoding UTF8 (Join-Path $Root '07-powershell/backup/Invoke-TechCorpRestoreDrill.ps1')
$simById = @{}
foreach ($s in $simulations) {
    $id = $s.SimID
    $simById[$id] = $s
    if ($id -notmatch '^FS-\d{2}$') { Add-Failure "failure-simulations.csv: bad SimID '$id'" }
    if (-not (Test-Path (Join-Path $Root $s.Runbook))) { Add-Failure "failure-simulations.csv: $id runbook '$($s.Runbook)' does not exist" }
    foreach ($jid in $s.JobID.Split(';')) {
        if (-not $jobById.ContainsKey($jid)) { Add-Failure "failure-simulations.csv: $id job '$jid' is not in backup-jobs.csv"; continue }
        if ([double]$s.RpoHours -lt [double]$jobById[$jid].RpoHours) { Add-Failure "failure-simulations.csv: $id promises RPO $($s.RpoHours) h but job $jid only achieves $($jobById[$jid].RpoHours) h" }
    }
    if ($s.Automated -notin 'Yes', 'No') { Add-Failure "failure-simulations.csv: $id Automated must be Yes or No" }
    $expectedStatus = if ($s.Automated -eq 'Yes') { 'Automated drill' } else { 'Planned (lab)' }
    if ($s.Status -notin 'Automated drill', 'Planned (lab)', 'Performed (lab)') { Add-Failure "failure-simulations.csv: $id status '$($s.Status)'" }
    elseif ($s.Automated -eq 'Yes' -and $s.Status -ne $expectedStatus) { Add-Failure "failure-simulations.csv: $id is automated but its status is '$($s.Status)'" }
    if ($s.Automated -eq 'Yes' -and $drillText -notmatch "'$id'") { Add-Failure "failure-simulations.csv: $id is automated but Invoke-TechCorpRestoreDrill.ps1 does not implement it" }
}

$restoreLog = @(Import-Csv (Join-Path $Root '09-backup-disaster-recovery/restore-testing/restore-test-log.csv'))
$restoreLog | Group-Object TestID | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "restore-test-log.csv: duplicate TestID $($_.Name)" }
foreach ($t in $restoreLog) {
    $id = $t.TestID
    if ($id -notmatch '^RT-\d{4}-\d{3}$') { Add-Failure "restore-test-log.csv: bad TestID '$id'" }
    $date = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($t.Date, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$date)) { Add-Failure "restore-test-log.csv: $id date '$($t.Date)' is not yyyy-MM-dd" }
    if (-not $simById.ContainsKey($t.SimID)) { Add-Failure "restore-test-log.csv: $id simulation '$($t.SimID)' is not in failure-simulations.csv" }
    if (-not $jobById.ContainsKey($t.JobID)) { Add-Failure "restore-test-log.csv: $id job '$($t.JobID)' is not in backup-jobs.csv" }
    if ($t.Environment -notin 'Synthetic drill (author PC)', 'Synthetic drill (CI)', 'Lab', 'Production') { Add-Failure "restore-test-log.csv: $id environment '$($t.Environment)'" }
    if ($t.Result -notin 'PASS', 'FAIL') { Add-Failure "restore-test-log.csv: $id result '$($t.Result)' (PASS / FAIL)" }
    if ($t.FilesVerified -notmatch '^\d+/\d+$') { Add-Failure "restore-test-log.csv: $id FilesVerified '$($t.FilesVerified)' must be n/m" }
    elseif ($t.Result -eq 'PASS' -and ($t.FilesVerified.Split('/')[0] -ne $t.FilesVerified.Split('/')[1])) { Add-Failure "restore-test-log.csv: $id is PASS but only $($t.FilesVerified) files verified" }
    if (-not (Test-Path (Join-Path $Root $t.Evidence))) { Add-Failure "restore-test-log.csv: $id evidence '$($t.Evidence)' does not exist" }
}
foreach ($s in $simulations | Where-Object Automated -eq 'Yes') {
    if (-not @($restoreLog | Where-Object { $_.SimID -eq $s.SimID -and $_.Result -eq 'PASS' })) { Add-Failure "restore-test-log.csv: automated simulation $($s.SimID) has no passing test recorded" }
}

# ---------- Helpdesk data (M11): categories, SLAs, calendar, exercise tickets, exported evidence ----------
$hdConfig = Join-Path $Root '06-helpdesk/ticketing-system/config'
$hdCategories = @(Import-Csv (Join-Path $hdConfig 'categories.csv') -Encoding UTF8)
$hdSlas = @(Import-Csv (Join-Path $hdConfig 'priorities-slas.csv') -Encoding UTF8)
$hdExercise = @(Import-Csv (Join-Path $hdConfig 'exercise-tickets.csv') -Encoding UTF8)
if ((@($hdSlas.Priority) -join ',') -ne 'P1,P2,P3,P4') { Add-Failure "priorities-slas.csv: priorities must be exactly P1..P4 in order" }
if (@($hdSlas | Where-Object Default -eq 'Yes').Count -ne 1) { Add-Failure 'priorities-slas.csv: exactly one default priority' }
foreach ($h in @(Import-Csv (Join-Path $hdConfig 'public-holidays.csv') -Encoding UTF8)) {
    $date = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($h.Date, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$date)) { Add-Failure "public-holidays.csv: '$($h.Date)' is not yyyy-MM-dd" }
}
$hdExercise | Group-Object Ref | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "exercise-tickets.csv: duplicate ref $($_.Name)" }
foreach ($t in $hdExercise) {
    if (-not $usernames.ContainsKey($t.Requester)) { Add-Failure "exercise-tickets.csv: $($t.Ref) requester '$($t.Requester)' is not in employees.csv" }
    if ($t.Category -notin @($hdCategories.Category)) { Add-Failure "exercise-tickets.csv: $($t.Ref) category '$($t.Category)' is not in categories.csv" }
    if (($t.Priority -split ' ')[0] -notin @($hdSlas.Priority)) { Add-Failure "exercise-tickets.csv: $($t.Ref) priority '$($t.Priority)' has no SLA" }
    if (-not (Test-Path (Join-Path $Root (($t.Evidence -split '#')[0])))) { Add-Failure "exercise-tickets.csv: $($t.Ref) evidence '$($t.Evidence)' does not exist" }
    if ($t.Scenario -match '^SC-' -and -not (Get-ChildItem (Join-Path $Root '14-scenarios') -Recurse -Filter "$($t.Scenario.ToLowerInvariant())-*.md")) { Add-Failure "exercise-tickets.csv: $($t.Ref) scenario $($t.Scenario) has no file in 14-scenarios" }
}
$hdExport = Join-Path $Root '16-reports/helpdesk/tickets.csv'
if (Test-Path $hdExport) {
    $exported = @(Import-Csv $hdExport -Encoding UTF8)
    foreach ($ref in @($hdExercise.Ref)) { if ($ref -notin @($exported.Ref)) { Add-Failure "16-reports/helpdesk/tickets.csv: exercise $ref was never recorded in the helpdesk" } }
    foreach ($e in $exported) { if ($e.State -ne 'closed') { Add-Failure "16-reports/helpdesk/tickets.csv: $($e.Ref) #$($e.Number) is '$($e.State)', not closed" } }
} else { Add-Failure 'missing helpdesk evidence 16-reports/helpdesk/tickets.csv' }

# ---------- Identity and devices (M7): Conditional Access inputs, Intune profiles, update rings ----------
# (policy logic and BR-16 arithmetic: 07-powershell/microsoft-365/Test-TechCorpConditionalAccess.ps1)
$entraDir = Join-Path $Root '05-microsoft-365/entra-id'
$intuneDir = Join-Path $Root '05-microsoft-365/intune'
$cloudGroups = @(Import-Csv (Join-Path $entraDir 'cloud-groups.csv') -Encoding UTF8)
$gpoNames = @(Import-Csv (Join-Path $Root '03-windows-server/group-policy/gpo-plan.csv') | ForEach-Object { $_.Name })
$cloudGroups | Group-Object Group | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "cloud-groups.csv: duplicate group $($_.Name)" }
foreach ($g in $cloudGroups) {
    if (-not $usernames.ContainsKey($g.Owner)) { Add-Failure "cloud-groups.csv: $($g.Group) owner '$($g.Owner)' is not an employee" }
    foreach ($m in @($g.Members -split ';' | Where-Object { $_ })) {
        if ($g.Type -like '*devices*') { if (-not $byTag.ContainsKey($m)) { Add-Failure "cloud-groups.csv: $($g.Group) device '$m' is not in hardware-inventory.csv" } }
        elseif ($m -notin @($cloudAdmins.Account) -and -not $usernames.ContainsKey($m)) { Add-Failure "cloud-groups.csv: $($g.Group) member '$m' is neither an employee nor a cloud admin" }
    }
}
$caCases = @(Import-Csv (Join-Path $entraDir 'ca-test-cases.csv') -Encoding UTF8)
$caCases | Group-Object Id | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "ca-test-cases.csv: duplicate case $($_.Name)" }
foreach ($c in $caCases) {
    if ($c.Persona -eq 'Staff' -and -not $usernames.ContainsKey($c.User)) { Add-Failure "ca-test-cases.csv: $($c.Id) staff user '$($c.User)' is not an employee" }
    if ($c.Persona -in 'Admin', 'BreakGlass' -and $c.User -notin @($cloudAdmins.Account)) { Add-Failure "ca-test-cases.csv: $($c.Id) admin '$($c.User)' is not in cloud-admins.csv" }
    if ($c.ExpectedAccess -notin 'Granted', 'Denied') { Add-Failure "ca-test-cases.csv: $($c.Id) expected access '$($c.ExpectedAccess)'" }
    if ([bool]$c.App -eq [bool]$c.UserAction) { Add-Failure "ca-test-cases.csv: $($c.Id) needs either an App or a UserAction" }
}
foreach ($p in @(Import-Csv (Join-Path $intuneDir 'configuration-profiles.csv') -Encoding UTF8)) {
    if ($p.ReplacesGpo -ne '-' -and $p.ReplacesGpo -notin $gpoNames) { Add-Failure "configuration-profiles.csv: $($p.Name) replaces unknown GPO '$($p.ReplacesGpo)'" }
    foreach ($br in @($p.Requirements -split ';' | Where-Object { $_ -ne '-' })) { if ($br -notmatch '^BR-\d{2}$') { Add-Failure "configuration-profiles.csv: $($p.Name) requirement '$br'" } }
    if ($p.Assignment -like 'GG_*' -and $p.Assignment -notin @($cloudGroups.Group)) { Add-Failure "configuration-profiles.csv: $($p.Name) assigned to unknown group '$($p.Assignment)'" }
}
if ('C-Workstations-IntuneEnrolment' -notin $gpoNames) { Add-Failure 'gpo-plan.csv: C-Workstations-IntuneEnrolment (MDM auto-enrolment of the hybrid-joined fleet) is missing' }
$compliance = @(Import-Csv (Join-Path $intuneDir 'compliance-policies.csv') -Encoding UTF8)
foreach ($needed in 'Require BitLocker', 'Microsoft Defender Antimalware', 'Device threat risk level (Defender for Business)', 'Minimum OS version') {
    if (-not @($compliance | Where-Object Setting -eq $needed)) { Add-Failure "compliance-policies.csv: '$needed' missing (BR-12/13/16)" }
}
$minOs = @($compliance | Where-Object Setting -eq 'Minimum OS version')
$fuRing = @(Import-Csv (Join-Path $intuneDir 'update-rings.csv') -Encoding UTF8 | Where-Object Type -eq 'FeatureUpdate')
$osBuild = @{ '24H2' = '10.0.26100'; '25H2' = '10.0.26200' }
if ($minOs.Count -eq 1 -and $fuRing.Count -eq 1 -and $fuRing[0].TargetVersion -match '(\d{2}H\d)$' -and $osBuild[$Matches[1]] -ne $minOs[0].Value) {
    Add-Failure "compliance-policies.csv: minimum OS $($minOs[0].Value) does not match the feature update pin '$($fuRing[0].TargetVersion)'"
}
foreach ($r in @(Import-Csv (Join-Path $intuneDir 'update-rings.csv') -Encoding UTF8 | Where-Object { $_.Assignment -like 'GG_*' })) {
    if ($r.Assignment -notin @($cloudGroups.Group)) { Add-Failure "update-rings.csv: $($r.Name) assigned to unknown group '$($r.Assignment)'" }
}

# ---------- Operations (M12): monitoring checks, maintenance tasks, licence register ----------
$hdCategories = @(Import-Csv (Join-Path $Root '06-helpdesk/ticketing-system/config/categories.csv') -Encoding UTF8 | ForEach-Object { $_.Category })
$kbText = Get-Content -Raw (Join-Path $Root '06-helpdesk/knowledge-base.md') -Encoding UTF8
$inventoryIps = @($inventory | ForEach-Object { $_.IPAddress } | Where-Object { $_ })
$monChecks = @(Import-Csv (Join-Path $Root '10-monitoring-maintenance/monitoring/monitoring-checks.csv') -Encoding UTF8)
$monChecks | Group-Object Id | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "monitoring-checks.csv: duplicate check $($_.Name)" }
foreach ($m in $monChecks) {
    if ($m.Type -notin 'Ping', 'Tcp', 'Http', 'Dns') { Add-Failure "monitoring-checks.csv: $($m.Id) type '$($m.Type)'" }
    if ($m.Priority -notin 'P1', 'P2', 'P3', 'P4') { Add-Failure "monitoring-checks.csv: $($m.Id) priority '$($m.Priority)'" }
    if ($m.Category -notin $hdCategories) { Add-Failure "monitoring-checks.csv: $($m.Id) category '$($m.Category)' is not a helpdesk category" }
    if ($m.Kb -ne '-' -and $kbText -notmatch "\| $([regex]::Escape($m.Kb)) \|") { Add-Failure "monitoring-checks.csv: $($m.Id) KB '$($m.Kb)' is not in knowledge-base.md" }
    if ($m.Type -eq 'Tcp' -and $m.Port -notmatch '^\d+$') { Add-Failure "monitoring-checks.csv: $($m.Id) TCP check without a port" }
    if ($m.Target -match '^\d{1,3}(\.\d{1,3}){3}$' -and $m.Target -notin $inventoryIps) { Add-Failure "monitoring-checks.csv: $($m.Id) target $($m.Target) is not an address in hardware-inventory.csv" }
    if ($m.Target -match '^(tc-[a-z0-9]+)\.corp\.techcorp\.example$' -and -not $hostNames.ContainsKey($Matches[1].ToUpperInvariant())) { Add-Failure "monitoring-checks.csv: $($m.Id) host $($m.Target) is not in hardware-inventory.csv" }
    if ($m.Type -eq 'Dns' -and $m.Expect -and $m.Expect -notin $inventoryIps) { Add-Failure "monitoring-checks.csv: $($m.Id) expects $($m.Expect), which no asset has" }
}
$mtTasks = @(Import-Csv (Join-Path $Root '13-maintenance-calendar/maintenance-tasks.csv') -Encoding UTF8)
$mtTasks | Group-Object Id | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "maintenance-tasks.csv: duplicate task $($_.Name)" }
foreach ($t in $mtTasks) {
    if (-not $usernames.ContainsKey($t.Owner)) { Add-Failure "maintenance-tasks.csv: $($t.Id) owner '$($t.Owner)' is not an employee" }
    if ($t.Frequency -notin 'Daily', 'Weekly', 'Monthly', 'Quarterly', 'Yearly') { Add-Failure "maintenance-tasks.csv: $($t.Id) frequency '$($t.Frequency)'" }
    foreach ($script in [regex]::Matches($t.How, '07-powershell/[\w/-]+\.ps1')) {
        if (-not (Test-Path (Join-Path $Root $script.Value))) { Add-Failure "maintenance-tasks.csv: $($t.Id) refers to missing script $($script.Value)" }
    }
    foreach ($br in @($t.Requirement -split ';' | Where-Object { $_ -ne '-' })) { if ($br -notmatch '^BR-\d{2}$') { Add-Failure "maintenance-tasks.csv: $($t.Id) requirement '$br'" } }
}
foreach ($needed in 'MT-D01', 'MT-Q01', 'MT-Y01') { if ($needed -notin @($mtTasks.Id)) { Add-Failure "maintenance-tasks.csv: $needed (daily check incl. backups / restore test BR-24 / next year's holidays) is missing" } }
$licRows = @(Import-Csv (Join-Path $Root '11-it-asset-management/software-licenses/software-licenses.csv') -Encoding UTF8)
$licRows | Group-Object Id | Where-Object Count -gt 1 | ForEach-Object { Add-Failure "software-licenses.csv: duplicate $($_.Name)" }
foreach ($l in $licRows) {
    if (-not $usernames.ContainsKey($l.Owner)) { Add-Failure "software-licenses.csv: $($l.Id) owner '$($l.Owner)' is not an employee" }
    if ($l.Type -notin 'Subscription', 'Perpetual', 'Open source') { Add-Failure "software-licenses.csv: $($l.Id) type '$($l.Type)'" }
    if ($l.CostPeriod -notin 'Month', 'Year', 'Once') { Add-Failure "software-licenses.csv: $($l.Id) cost period '$($l.CostPeriod)'" }
    if ($l.Type -eq 'Subscription' -and $l.RenewalDate -notmatch '^\d{4}-\d{2}-\d{2}$') { Add-Failure "software-licenses.csv: $($l.Id) subscription without a renewal date" }
}

# ---------- Markdown relative links ----------
$mdFiles = Get-ChildItem -Path $Root -Recurse -File -Filter '*.md' |
    Where-Object { $_.FullName -notmatch '[\\/](node_modules|\.git)[\\/]' }
$linkPattern = '\[[^\]]*\]\(([^)\s]+)\)'
$linkCount = 0
foreach ($file in $mdFiles) {
    $content = Get-Content -Raw -Encoding UTF8 $file.FullName
    # ignore fenced code blocks
    $content = [regex]::Replace($content, '(?ms)^```.*?^```', '')
    foreach ($m in [regex]::Matches($content, $linkPattern)) {
        $target = $m.Groups[1].Value
        if ($target -match '^(https?:|mailto:|#)') { continue }
        $pathPart = ($target -split '#')[0]
        if (-not $pathPart) { continue }
        $linkCount++
        $resolved = Join-Path $file.DirectoryName ([uri]::UnescapeDataString($pathPart))
        if (-not (Test-Path $resolved)) {
            $rel = $file.FullName.Substring($Root.Length).TrimStart('\', '/')
            Add-Failure "broken link in ${rel}: $target"
        }
    }
}

# ---------- Result ----------
Write-Host ("Employees: {0} | Assets: {1} | Static IPs: {2} | VLANs: {3} | Switch ports: {4} | Markdown files: {5} | Relative links: {6}" -f `
    $employees.Count, $inventory.Count, $static.Count, $vlans.Count, $ports.Count, $mdFiles.Count, $linkCount)

if ($script:Failures.Count -gt 0) {
    $script:Failures | ForEach-Object { Write-Host "FAIL: $_" -ForegroundColor Red }
    Write-Host "$($script:Failures.Count) check(s) failed." -ForegroundColor Red
    exit 1
}
Write-Host 'All repository data checks passed.' -ForegroundColor Green
exit 0
