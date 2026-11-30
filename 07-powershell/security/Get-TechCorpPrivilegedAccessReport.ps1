<#
.SYNOPSIS
    Quarterly privileged-access review: compares the members of every
    privileged AD group and Entra ID admin role with the approved list, and
    checks that every admin account still has an owner at TechCorp. Read-only.

.DESCRIPTION
    The approved list is 08-cybersecurity/access-control/privileged-access.csv
    (CI checks it against ad-groups.csv, admin-accounts.csv and cloud-admins.csv).

      FAIL  a member that is not approved (the finding that matters)
      WARN  an approved member that is missing (list or directory out of date)
      FAIL  an adm-/wadm- account whose owner is no longer in employees.csv
      WARN  an admin account that is disabled but still in a privileged group,
            or whose password is older than 365 days (PSO-AdminAccounts)
      PASS  group/role exactly as approved

    Live mode: Get-ADGroupMember -Recursive for the AD rows (nested groups are
    flattened to the accounts that really hold the right) and, with
    -IncludeEntra, Get-MgDirectoryRole / Get-MgDirectoryRoleMember (Graph scope
    RoleManagement.Read.Directory). -InputCsv reads Directory, Group, Member rows
    instead - an export, or how the tests run.

    The report is signed off by the group owner in the list (BR-26 access
    review). Exit code 0 = as approved, 1 = warnings, 2 = unapproved access.

.EXAMPLE
    .\Get-TechCorpPrivilegedAccessReport.ps1 -IncludeEntra

.EXAMPLE
    ./Get-TechCorpPrivilegedAccessReport.ps1 -InputCsv ./privileged-members.csv -Now 2027-04-01
#>
[CmdletBinding()]
param(
    [string]$InputCsv,
    [switch]$IncludeEntra,
    [string]$Server,
    [ValidateRange(30, 3650)][int]$MaxPasswordAgeDays = 365,
    [string]$OutputFolder = (Join-Path (Get-Location) 'output/reports'),
    [datetime]$Now = (Get-Date)
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Admin/TechCorp.Admin.psd1') -Force
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Security/TechCorp.Security.psd1') -Force

$approved = @(Import-TcData privileged-access)
$employees = @{}
foreach ($e in Import-TcData employees) { $employees[$e.Username] = $e }
$adminAccounts = @(Import-TcData admin-accounts)
$accountInfo = @{}

if ($InputCsv) {
    $actual = @(Import-Csv -LiteralPath $InputCsv -Encoding UTF8)
    $directories = @($actual | ForEach-Object { $_.Directory } | Sort-Object -Unique)
    $approved = @($approved | Where-Object { $_.Directory -in $directories })
    foreach ($row in $actual) {
        if ($row.PSObject.Properties['Enabled'] -and $row.Enabled) {
            $accountInfo[$row.Member.ToLowerInvariant()] = @{ Enabled = (ConvertTo-TcBool $row.Enabled); PasswordLastSet = (ConvertTo-TcDate $row.PasswordLastSet) }
        }
    }
    $source = "export $InputCsv"
}
else {
    if (-not (Get-Command Get-ADGroupMember -ErrorAction SilentlyContinue)) { Import-Module ActiveDirectory -ErrorAction Stop }
    $ad = @{}
    if ($Server) { $ad.Server = $Server }
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($row in $approved | Where-Object Directory -eq 'AD') {
        foreach ($m in @(Get-ADGroupMember -Identity $row.Group -Recursive @ad)) {
            $list.Add([pscustomobject]@{ Directory = 'AD'; Group = $row.Group; Member = $m.SamAccountName })
            if ($m.objectClass -eq 'user' -and -not $accountInfo.ContainsKey($m.SamAccountName.ToLowerInvariant())) {
                $u = Get-ADUser -Identity $m.SamAccountName -Properties Enabled, PasswordLastSet @ad
                $accountInfo[$m.SamAccountName.ToLowerInvariant()] = @{ Enabled = $u.Enabled; PasswordLastSet = $u.PasswordLastSet }
            }
        }
    }
    if ($IncludeEntra) {
        if (-not (Get-Command Get-MgDirectoryRole -ErrorAction SilentlyContinue)) { Import-Module Microsoft.Graph.Identity.DirectoryManagement -ErrorAction Stop }
        $roles = @{}
        foreach ($r in @(Get-MgDirectoryRole -All)) { $roles[$r.DisplayName] = $r.Id }
        foreach ($row in $approved | Where-Object Directory -eq 'Entra') {
            if (-not $roles.ContainsKey($row.Group)) { continue }   # role never activated in the tenant = no members
            foreach ($m in @(Get-MgDirectoryRoleMember -DirectoryRoleId $roles[$row.Group] -All)) {
                $upn = if ($m.AdditionalProperties.ContainsKey('userPrincipalName')) { $m.AdditionalProperties['userPrincipalName'] } else { $m.Id }
                $list.Add([pscustomobject]@{ Directory = 'Entra'; Group = $row.Group; Member = $upn })
            }
        }
    }
    else { $approved = @($approved | Where-Object Directory -eq 'AD') }
    $actual = $list.ToArray()
    $source = if ($IncludeEntra) { 'Active Directory + Entra ID' } else { 'Active Directory' }
}

$results = New-Object System.Collections.Generic.List[object]
foreach ($r in Compare-TcPrivilegedMembership -Approved $approved -Actual $actual) { $results.Add($r) }

# owners and hygiene of the admin accounts that actually hold privileges
$holders = @($actual | Where-Object { $_.Directory -eq 'AD' -and $_.Member -match '^(adm|wadm)-' } | ForEach-Object { $_.Member.ToLowerInvariant() } | Sort-Object -Unique)
foreach ($h in $holders) {
    $record = @($adminAccounts | Where-Object { $_.Username -eq $h })
    if ($record.Count -eq 0) { $results.Add((New-TcResult 'Admin account' $h 'FAIL' 'not in admin-accounts.csv - nobody owns it')); continue }
    $owner = $record[0].Owner
    if (-not $employees.ContainsKey($owner)) { $results.Add((New-TcResult 'Admin account' $h 'FAIL' "owner '$owner' is not an employee any more - disable it")) }
    else { $results.Add((New-TcResult 'Admin account' $h 'PASS' "owner $owner ($($employees[$owner].JobTitle))")) }
    if ($accountInfo.ContainsKey($h)) {
        $info = $accountInfo[$h]
        if (-not $info.Enabled) { $results.Add((New-TcResult 'Admin account' $h 'WARN' 'disabled but still in a privileged group')) }
        if ($info.PasswordLastSet -and ($Now - $info.PasswordLastSet).TotalDays -gt $MaxPasswordAgeDays) {
            $results.Add((New-TcResult 'Admin account' $h 'WARN' ("password {0:N0} days old (PSO maximum {1})" -f ($Now - $info.PasswordLastSet).TotalDays, $MaxPasswordAgeDays)))
        }
    }
}
$all = $results.ToArray()

if (-not (Test-Path -LiteralPath $OutputFolder)) { New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null }
$stamp = $Now.ToString('yyyy-MM-dd')
$base = Join-Path $OutputFolder "privileged-access-$stamp"
$all | Export-Csv -LiteralPath "$base.csv" -NoTypeInformation -Encoding UTF8
$signOff = @($approved | Group-Object Owner | ForEach-Object { [pscustomobject]@{ Owner = $_.Name; Groups = $_.Count; Reviewed = '_____ (date / initials)' } })
ConvertTo-TcHtmlReport -Title "Privileged access review $stamp" -Now $Now -Section ([ordered]@{
        'Findings' = @($all | Where-Object Status -ne 'PASS')
        'All checks' = $all
        'Sign-off' = $signOff
    }) | Set-Content -LiteralPath "$base.html" -Encoding UTF8

foreach ($r in $all | Where-Object Status -ne 'PASS') { Write-Host ('{0,-5} {1,-35} {2}' -f $r.Status, $r.Target, $r.Detail) }
Write-Host ("Privileged access ({0}): {1} check(s), {2} finding(s) -> {3}.html" -f $source, $all.Count, @($all | Where-Object Status -ne 'PASS').Count, $base)
$all
exit (Get-TcExitCode -Result $all)
