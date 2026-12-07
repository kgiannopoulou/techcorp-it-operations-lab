#Requires -Version 5.1
<#
    TechCorp.Identity - shared logic for the Milestone 7 identity and device
    management scripts (MFA, Conditional Access, Intune).

    Same rule as the other TechCorp modules: objects in, objects out, no
    network. The Conditional Access design (05-microsoft-365/entra-id) is
    evaluated against test sign-ins without a tenant - a "what if" in CI -
    and turned into Microsoft Graph request bodies that a later deployment
    creates in report-only mode.

    The evaluator is a model of Entra ID Conditional Access, not the real
    engine: users, cloud apps or user actions, client app types, platforms,
    named locations, device-code flow, block / grant controls with OR, and
    "every applied policy must be satisfied". It does not model sign-in
    risk, authentication contexts or token protection. The lab tenant's
    What If tool remains the final check (entra-id/README.md).

    Windows PowerShell 5.1 and PowerShell 7, ASCII only, no credentials.
#>

Set-StrictMode -Version 3.0

# Template ids of the built-in Entra roles used at TechCorp (same in every tenant).
$script:RoleTemplateId = @{
    'Global Administrator'           = '62e90394-69f5-4237-9190-012177145e10'
    'Global Reader'                  = 'f2ef992c-3afb-46b9-b7cf-a126ee74c451'
    'User Administrator'             = 'fe930be7-5e62-47db-91af-98c3a49a38b1'
    'License Administrator'          = '4d6ac14f-3453-41d0-bef9-a3e0c569773a'
    'Groups Administrator'           = 'fdd7a751-b60b-444a-984c-02652fe8fa1c'
    'Exchange Administrator'         = '29232cdf-9323-42fd-ade2-1d097af3e4de'
    'Teams Administrator'            = '69091246-20e8-4a56-aa4d-066075b2a7a8'
    'SharePoint Administrator'       = 'f28a1f50-f6e7-4571-818b-6a12f2af6b6c'
    'Hybrid Identity Administrator'  = '8ac3fc64-6eca-42ea-9e69-59f4c7b60eb2'
    'Security Administrator'         = '194ae4cb-b126-40b2-bd5b-6091b380977d'
    'Intune Administrator'           = '3a2c62db-5318-420d-8d74-23affee5d9d5'
    'Privileged Role Administrator'  = 'e8611ab8-c189-46e8-94e1-60213ab1f814'
    'Conditional Access Administrator' = 'b1be1c3e-b65d-4f19-8427-f6fa0d97feb9'
    'Authentication Administrator'   = 'c4e39bd9-1100-46d3-8c65-fb160da0071f'
}
# Built-in authentication strength "Phishing-resistant MFA".
$script:PhishingResistantStrengthId = '00000000-0000-0000-0000-000000000004'
$script:KnownGrant = 'Block', 'MFA', 'PhishingResistantMFA', 'CompliantDevice', 'HybridJoinedDevice', 'AppProtection'
$script:KnownPlatform = 'android', 'iOS', 'windows', 'macOS', 'linux'

function Split-TcList([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return @() }
    @($Value.Split(';') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function Import-TcCaPolicy {
    <#
    .SYNOPSIS
        Turns conditional-access-policies.csv rows into policy objects with list properties.
    .DESCRIPTION
        Every ';'-separated column (users, apps, platforms, locations, grant
        controls, session controls) becomes an array, so the evaluator and the
        Graph converter never parse strings.
    .EXAMPLE
        $policies = Import-TcCaPolicy -Row (Import-Csv ./05-microsoft-365/entra-id/conditional-access-policies.csv)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][object[]]$Row)
    foreach ($r in $Row) {
        $session = @{}
        foreach ($s in (Split-TcList $r.Session)) { $kv = $s.Split('=', 2); $session[$kv[0]] = $kv[1] }
        [pscustomobject]@{
            Id               = $r.Id
            Name             = $r.Name
            Wave             = [int]$r.Wave
            IncludeUsers     = @(Split-TcList $r.IncludeUsers)
            ExcludeUsers     = @(Split-TcList $r.ExcludeUsers)
            Applications     = @(Split-TcList $r.Applications)
            UserAction       = $r.UserAction
            ClientApps       = $r.ClientApps
            IncludePlatforms = @(Split-TcList $r.IncludePlatforms)
            ExcludePlatforms = @(Split-TcList $r.ExcludePlatforms)
            IncludeLocations = @(Split-TcList $r.IncludeLocations)
            ExcludeLocations = @(Split-TcList $r.ExcludeLocations)
            AuthFlows        = $r.AuthFlows
            Grant            = @(Split-TcList $r.Grant)
            GrantOperator    = $r.GrantOperator
            Session          = $session
            Requirements     = @(Split-TcList $r.Requirements)
        }
    }
}

function New-TcIdentityDirectory {
    <#
    .SYNOPSIS
        Builds the lookup the evaluator uses: who is staff, admin, break-glass or guest, group members, named locations.
    .DESCRIPTION
        Staff = employees.csv usernames (they are GG_All_Staff); admins and
        break-glass accounts come from cloud-admins.csv; cloud group members
        from cloud-groups.csv; anyone else is treated as a B2B guest.
    .EXAMPLE
        $dir = New-TcIdentityDirectory -Employee $emp -CloudAdmin $admins -CloudGroup $groups -NamedLocation $locations
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][object[]]$Employee,
        [Parameter(Mandatory)][object[]]$CloudAdmin,
        [object[]]$CloudGroup = @(),
        [Parameter(Mandatory)][object[]]$NamedLocation
    )
    $groups = @{ 'GG_All_Staff' = @($Employee | ForEach-Object { $_.Username }) }
    foreach ($g in $CloudGroup) { $groups[$g.Group] = @(Split-TcList $g.Members) }
    $admins = @{}
    foreach ($a in $CloudAdmin) { $admins[$a.Account.ToLowerInvariant()] = [pscustomobject]@{ Type = $a.Type; Roles = @(Split-TcList $a.Roles) } }
    $locations = @{}
    foreach ($l in $NamedLocation) { $locations[$l.Name] = [pscustomobject]@{ Type = $l.Type; Values = @(Split-TcList $l.Value); Trusted = $l.Trusted -eq 'Yes' } }
    @{
        Staff     = @($Employee | ForEach-Object { $_.Username.ToLowerInvariant() })
        Admins    = $admins
        Groups    = $groups
        Locations = $locations
    }
}

function Get-TcIdentityType {
    <#
    .SYNOPSIS
        Classifies an account as Staff, Admin, BreakGlass or Guest.
    .EXAMPLE
        Get-TcIdentityType -User 'levi.ackerman' -Directory $dir   # Staff
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$User, [Parameter(Mandatory)][hashtable]$Directory)
    $u = $User.ToLowerInvariant()
    if ($Directory.Admins.ContainsKey($u)) { return [string]$Directory.Admins[$u].Type }
    if ($u -in $Directory.Staff) { return 'Staff' }
    'Guest'
}

function Test-TcCaUserScope([string[]]$Token, [string]$User, [hashtable]$Directory) {
    $type = Get-TcIdentityType -User $User -Directory $Directory
    foreach ($t in $Token) {
        if ($t -eq 'All') { return $true }
        if ($t -eq 'Guests' -and $type -eq 'Guest') { return $true }
        if ($t -eq 'AdminRoles' -and $type -in 'Admin', 'BreakGlass') { return $true }
        if ($t -like 'Group:*') {
            $members = $Directory.Groups[$t.Substring(6)]
            if ($members -and (@($members | ForEach-Object { $_.ToLowerInvariant() }) -contains $User.ToLowerInvariant())) { return $true }
        }
    }
    $false
}

function Test-TcCaLocation([string]$Name, [pscustomobject]$SignIn, [hashtable]$Directory) {
    if ($Name -eq 'All') { return $true }
    $loc = $Directory.Locations[$Name]
    if (-not $loc) { throw "Named location '$Name' is not defined." }
    if ($loc.Type -eq 'IpRanges') { return $SignIn.InOffice -eq 'Yes' }
    $SignIn.Country -in $loc.Values
}

function Get-TcCaSignInResult {
    <#
    .SYNOPSIS
        Evaluates one sign-in against the Conditional Access policies: which apply, what they require, granted or denied.
    .DESCRIPTION
        A policy applies when user, app or user action, client app type,
        platform, location and authentication flow all match. Any applied
        Block denies; otherwise every applied policy must be satisfied by at
        least one of its grant controls (OR). The sign-in object carries what
        the user can present: Device (HybridJoined / Compliant / Unmanaged),
        ProtectedApp (Yes/No); MFA is assumed registered for everyone,
        phishing-resistant MFA (FIDO2 key) only for admin and break-glass
        accounts.

        Requirements is a short label: Block, None, or the controls joined
        with '+' (Device = compliant OR hybrid-joined) - the column
        ExpectedRequirements in ca-test-cases.csv uses the same format.
    .EXAMPLE
        Get-TcCaSignInResult -Policy $policies -SignIn $case -Directory $dir
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object[]]$Policy,
        [Parameter(Mandatory)][pscustomobject]$SignIn,
        [Parameter(Mandatory)][hashtable]$Directory
    )
    $type = Get-TcIdentityType -User $SignIn.User -Directory $Directory
    $legacy = $SignIn.ClientApp -in 'ExchangeActiveSync', 'Other'
    $applied = New-Object System.Collections.Generic.List[object]
    foreach ($p in $Policy) {
        if (-not (Test-TcCaUserScope $p.IncludeUsers $SignIn.User $Directory)) { continue }
        if (Test-TcCaUserScope $p.ExcludeUsers $SignIn.User $Directory) { continue }
        if ($p.UserAction) {
            if ($SignIn.UserAction -ne $p.UserAction) { continue }
        }
        else {
            if (-not $SignIn.App) { continue }
            if ('All' -notin $p.Applications -and $SignIn.App -notin $p.Applications) { continue }
        }
        if ($p.ClientApps -eq 'Legacy' -and -not $legacy) { continue }
        if ($p.ClientApps -eq 'Modern' -and $legacy) { continue }
        if ('All' -notin $p.IncludePlatforms -and $SignIn.Platform -notin $p.IncludePlatforms) { continue }
        if ($SignIn.Platform -in $p.ExcludePlatforms) { continue }
        $inLocation = @($p.IncludeLocations | Where-Object { Test-TcCaLocation $_ $SignIn $Directory }).Count -gt 0
        if (-not $inLocation) { continue }
        if (@($p.ExcludeLocations | Where-Object { Test-TcCaLocation $_ $SignIn $Directory }).Count) { continue }
        if ($p.AuthFlows -and $SignIn.AuthFlow -ne $p.AuthFlows) { continue }
        $applied.Add($p)
    }

    $can = @{
        MFA                  = $true
        PhishingResistantMFA = $type -in 'Admin', 'BreakGlass'
        CompliantDevice      = $SignIn.Device -eq 'Compliant'
        HybridJoinedDevice   = $SignIn.Device -eq 'HybridJoined'
        AppProtection        = $SignIn.ProtectedApp -eq 'Yes'
    }
    $blocked = @($applied | Where-Object { 'Block' -in $_.Grant })
    $labels = New-Object System.Collections.Generic.List[string]
    $unmet = New-Object System.Collections.Generic.List[string]
    foreach ($p in $applied) {
        foreach ($g in $p.Grant) {
            $label = if ($g -in 'CompliantDevice', 'HybridJoinedDevice') { 'Device' } else { $g }
            if ($label -ne 'Block' -and -not $labels.Contains($label)) { $labels.Add($label) }
        }
        if ('Block' -notin $p.Grant) {
            $ok = if ($p.GrantOperator -eq 'AND') { @($p.Grant | Where-Object { -not $can[$_] }).Count -eq 0 }
            else { @($p.Grant | Where-Object { $can[$_] }).Count -gt 0 }
            if (-not $ok) { $unmet.Add($p.Id) }
        }
    }
    if ($labels.Contains('PhishingResistantMFA')) { [void]$labels.Remove('MFA') }
    $order = 'Device', 'AppProtection', 'MFA', 'PhishingResistantMFA'
    $requirements = if ($blocked) { 'Block' }
    elseif ($labels.Count -eq 0) { 'None' }
    else { (@($order | Where-Object { $labels.Contains($_) })) -join '+' }

    [pscustomobject]@{
        Id           = $SignIn.Id
        User         = $SignIn.User
        IdentityType = $type
        Applied      = @($applied | ForEach-Object { $_.Id })
        Requirements = $requirements
        Access       = if ($blocked -or $unmet.Count) { 'Denied' } else { 'Granted' }
        DeniedBy     = if ($blocked) { @($blocked | ForEach-Object { $_.Id }) } else { $unmet.ToArray() }
    }
}

function Test-TcCaPolicyDesign {
    <#
    .SYNOPSIS
        Checks the Conditional Access design against TechCorp's rules; one Check/Target/Status/Detail row per finding.
    .DESCRIPTION
        Rules: unique ids and the CA0nn-Who-What-Control naming; every policy
        excludes the break-glass group and that group holds exactly the
        break-glass accounts; grant controls, platforms and named locations
        are known; Block stands alone; MFA for all users on all apps with no
        location exemption (BR-11); legacy authentication blocked; admin roles
        need phishing-resistant MFA; SMS and voice disabled, passkeys and
        Temporary Access Pass enabled.
    .EXAMPLE
        Test-TcCaPolicyDesign -Policy $policies -Directory $dir -AuthMethod (Import-Csv ./05-microsoft-365/entra-id/authentication-methods.csv)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object[]]$Policy,
        [Parameter(Mandatory)][hashtable]$Directory,
        [Parameter(Mandatory)][object[]]$AuthMethod
    )
    $rows = New-Object System.Collections.Generic.List[object]
    function Add-Row([bool]$Ok, [string]$Target, [string]$Detail) {
        $rows.Add([pscustomobject]@{ Check = 'CA design'; Target = $Target; Status = $(if ($Ok) { 'PASS' } else { 'FAIL' }); Detail = $Detail })
    }
    $bgAccounts = @($Directory.Admins.Keys | Where-Object { $Directory.Admins[$_].Type -eq 'BreakGlass' } | Sort-Object)
    $bgGroup = @($Directory.Groups['CA-Exclude-BreakGlass'] | Where-Object { $_ } | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object)
    Add-Row (($bgAccounts -join ';') -eq ($bgGroup -join ';') -and $bgAccounts.Count -eq 2) 'CA-Exclude-BreakGlass' "members must be exactly the break-glass accounts ($($bgAccounts -join ', '))"

    foreach ($dup in @($Policy | Group-Object Id | Where-Object Count -gt 1)) { Add-Row $false $dup.Name 'duplicate policy id' }
    foreach ($p in $Policy) {
        Add-Row ($p.Name -match "^$($p.Id)-[A-Za-z0-9]+-[A-Za-z0-9]+-[A-Za-z0-9]+$") $p.Id "name '$($p.Name)' follows CA0nn-Who-What-Control"
        Add-Row ('Group:CA-Exclude-BreakGlass' -in $p.ExcludeUsers) $p.Id 'excludes the break-glass group'
        Add-Row ($p.Wave -ge 1 -and $p.Wave -le 3) $p.Id "rollout wave $($p.Wave) is 1-3"
        $unknown = @($p.Grant | Where-Object { $_ -notin $script:KnownGrant })
        Add-Row ($p.Grant.Count -gt 0 -and $unknown.Count -eq 0) $p.Id "grant controls known ($($p.Grant -join ', '))"
        if ('Block' -in $p.Grant) { Add-Row ($p.Grant.Count -eq 1) $p.Id 'Block is not combined with other controls' }
        Add-Row ($p.GrantOperator -in 'OR', 'AND') $p.Id "grant operator '$($p.GrantOperator)'"
        Add-Row ($p.ClientApps -in 'All', 'Legacy', 'Modern') $p.Id "client apps '$($p.ClientApps)'"
        foreach ($pl in @($p.IncludePlatforms + $p.ExcludePlatforms | Where-Object { $_ -ne 'All' })) { Add-Row ($pl -in $script:KnownPlatform) $p.Id "platform '$pl'" }
        foreach ($l in @($p.IncludeLocations + $p.ExcludeLocations | Where-Object { $_ -ne 'All' })) { Add-Row ($Directory.Locations.ContainsKey($l)) $p.Id "named location '$l' defined" }
        foreach ($u in @($p.IncludeUsers + $p.ExcludeUsers | Where-Object { $_ -like 'Group:*' })) { Add-Row ($Directory.Groups.ContainsKey($u.Substring(6))) $p.Id "group '$($u.Substring(6))' defined" }
        Add-Row ([bool]$p.UserAction -xor ($p.Applications.Count -gt 0)) $p.Id 'targets either cloud apps or a user action'
    }
    foreach ($name in $Directory.Locations.Keys) {
        $l = $Directory.Locations[$name]
        if ($l.Type -eq 'Countries') { Add-Row (@($l.Values | Where-Object { $_ -notmatch '^[A-Z]{2}$' }).Count -eq 0) $name 'country codes are ISO 3166 alpha-2' }
        elseif ($l.Type -eq 'IpRanges') { Add-Row (@($l.Values | Where-Object { $_ -notmatch '^\d{1,3}(\.\d{1,3}){3}/\d{1,2}$' }).Count -eq 0) $name 'IP ranges are CIDR' }
        else { Add-Row $false $name "unknown location type '$($l.Type)'" }
    }
    $mfaAll = @($Policy | Where-Object { 'All' -in $_.IncludeUsers -and 'All' -in $_.Applications -and $_.ClientApps -in 'All', 'Modern' -and 'MFA' -in $_.Grant -and $_.Grant.Count -eq 1 -and $_.ExcludeLocations.Count -eq 0 -and 'All' -in $_.IncludePlatforms })
    Add-Row ($mfaAll.Count -ge 1) 'BR-11' 'one policy requires MFA for all users on all apps, from every location and platform'
    $legacy = @($Policy | Where-Object { 'All' -in $_.IncludeUsers -and $_.ClientApps -eq 'Legacy' -and 'Block' -in $_.Grant })
    Add-Row ($legacy.Count -ge 1) 'BR-11' 'legacy authentication is blocked for all users'
    $admin = @($Policy | Where-Object { 'AdminRoles' -in $_.IncludeUsers -and 'PhishingResistantMFA' -in $_.Grant })
    Add-Row ($admin.Count -ge 1) 'BR-14' 'admin roles need phishing-resistant MFA'
    $state = @{}
    foreach ($m in $AuthMethod) { $state[$m.Method] = $m.State }
    foreach ($m in 'SMS', 'Voice') { Add-Row ($state[$m] -eq 'Disabled') "method $m" 'disabled (SIM swap / interception)' }
    foreach ($m in 'MicrosoftAuthenticator', 'Passkey (FIDO2)', 'TemporaryAccessPass') { Add-Row ($state[$m] -eq 'Enabled') "method $m" 'enabled' }
    $rows
}

function ConvertTo-TcGraphCaPolicy {
    <#
    .SYNOPSIS
        Builds the Microsoft Graph conditionalAccessPolicy request body for one policy.
    .DESCRIPTION
        State defaults to report-only (enabledForReportingButNotEnforced):
        every TechCorp policy runs in report-only for at least 7 days before it
        is switched on. Groups and named locations are tenant objects whose ids
        only exist after they are created, so they are written as
        {{group:Name}} / {{location:Name}} placeholders that the deployment
        resolves. Admin roles become role template ids (the same in every
        tenant).
    .EXAMPLE
        ConvertTo-TcGraphCaPolicy -Policy $p -AdminRole $roles | ConvertTo-Json -Depth 8
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Policy,
        [string[]]$AdminRole = @(),
        [ValidateSet('enabledForReportingButNotEnforced', 'enabled', 'disabled')][string]$State = 'enabledForReportingButNotEnforced'
    )
    $users = [ordered]@{ includeUsers = @(); excludeUsers = @(); includeGroups = @(); excludeGroups = @(); includeRoles = @() }
    foreach ($t in $Policy.IncludeUsers) {
        if ($t -eq 'All') { $users.includeUsers += 'All' }
        elseif ($t -eq 'AdminRoles') {
            foreach ($r in ($AdminRole | Sort-Object -Unique)) {
                if (-not $script:RoleTemplateId.ContainsKey($r)) { throw "No role template id for '$r'." }
                $users.includeRoles += $script:RoleTemplateId[$r]
            }
        }
        elseif ($t -like 'Group:*') { $users.includeGroups += "{{group:$($t.Substring(6))}}" }
        else { throw "Unsupported include '$t' in $($Policy.Id)." }
    }
    foreach ($t in $Policy.ExcludeUsers) {
        if ($t -eq 'Guests') { $users.excludeUsers += 'GuestsOrExternalUsers' }
        elseif ($t -like 'Group:*') { $users.excludeGroups += "{{group:$($t.Substring(6))}}" }
        else { throw "Unsupported exclude '$t' in $($Policy.Id)." }
    }
    $apps = [ordered]@{ includeApplications = @(); includeUserActions = @() }
    if ($Policy.UserAction -eq 'RegisterSecurityInfo') { $apps.includeUserActions = @('urn:user:registersecurityinfo') }
    elseif ($Policy.UserAction) { throw "Unsupported user action '$($Policy.UserAction)'." }
    else { $apps.includeApplications = @($Policy.Applications) }
    $clientApps = switch ($Policy.ClientApps) {
        'Legacy' { @('exchangeActiveSync', 'other') }
        'Modern' { @('browser', 'mobileAppsAndDesktopClients') }
        default { @('all') }
    }
    $conditions = [ordered]@{ users = $users; applications = $apps; clientAppTypes = @($clientApps) }
    if ('All' -notin $Policy.IncludePlatforms -or $Policy.ExcludePlatforms.Count) {
        $conditions.platforms = [ordered]@{ includePlatforms = @($(if ('All' -in $Policy.IncludePlatforms) { 'all' } else { $Policy.IncludePlatforms })); excludePlatforms = @($Policy.ExcludePlatforms) }
    }
    if ('All' -notin $Policy.IncludeLocations -or $Policy.ExcludeLocations.Count) {
        $conditions.locations = [ordered]@{
            includeLocations = @($Policy.IncludeLocations | ForEach-Object { if ($_ -eq 'All') { 'All' } else { "{{location:$_}}" } })
            excludeLocations = @($Policy.ExcludeLocations | ForEach-Object { "{{location:$_}}" })
        }
    }
    if ($Policy.AuthFlows -eq 'DeviceCode') { $conditions.authenticationFlows = [ordered]@{ transferMethods = 'deviceCodeFlow' } }

    $builtIn = @()
    $grant = [ordered]@{ operator = $Policy.GrantOperator }
    foreach ($g in $Policy.Grant) {
        switch ($g) {
            'Block' { $builtIn += 'block' }
            'MFA' { $builtIn += 'mfa' }
            'CompliantDevice' { $builtIn += 'compliantDevice' }
            'HybridJoinedDevice' { $builtIn += 'domainJoinedDevice' }
            'AppProtection' { $builtIn += 'compliantApplication' }
            'PhishingResistantMFA' { $grant.authenticationStrength = [ordered]@{ id = $script:PhishingResistantStrengthId } }
        }
    }
    $grant.builtInControls = $builtIn
    $body = [ordered]@{ displayName = $Policy.Name; state = $State; conditions = $conditions; grantControls = $grant }
    $session = [ordered]@{}
    if ($Policy.Session.ContainsKey('SignInFrequency')) {
        if ($Policy.Session.SignInFrequency -notmatch '^(\d+)([hd])$') { throw "SignInFrequency '$($Policy.Session.SignInFrequency)' must look like 4h or 7d." }
        $session.signInFrequency = [ordered]@{ isEnabled = $true; value = [int]$Matches[1]; type = $(if ($Matches[2] -eq 'h') { 'hours' } else { 'days' }); frequencyInterval = 'timeBased' }
    }
    if ($Policy.Session.ContainsKey('PersistentBrowser')) {
        $session.persistentBrowser = [ordered]@{ isEnabled = $true; mode = $Policy.Session.PersistentBrowser.ToLowerInvariant() }
    }
    if ($session.Count) { $body.sessionControls = $session }
    $body
}

function Test-TcUpdateRing {
    <#
    .SYNOPSIS
        Checks the Windows Update for Business rings against BR-16 (security updates within 14 days, critical within 72 hours).
    .DESCRIPTION
        For a quality-update ring the worst case is deferral + deadline +
        grace period (the device may postpone the restart until the grace
        period ends). The expedite policy covers critical updates and must
        finish within 3 days. Feature updates: deferral + deadline + grace
        within 60 days (TechCorp rule, not a BR).
    .EXAMPLE
        Test-TcUpdateRing -Ring (Import-Csv ./05-microsoft-365/intune/update-rings.csv)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][object[]]$Ring)
    foreach ($r in $Ring) {
        $quality = [int]$r.QualityDeferralDays + [int]$r.QualityDeadlineDays + [int]$r.GracePeriodDays
        switch ($r.Type) {
            'Ring' {
                $feature = [int]$r.FeatureDeferralDays + [int]$r.FeatureDeadlineDays + [int]$r.GracePeriodDays
                [pscustomobject]@{ Check = 'Update ring'; Target = $r.Name; Status = $(if ($quality -le 14) { 'PASS' } else { 'FAIL' }); Detail = "security updates installed within $quality day(s) (BR-16: 14)" }
                [pscustomobject]@{ Check = 'Update ring'; Target = $r.Name; Status = $(if ($feature -le 60) { 'PASS' } else { 'FAIL' }); Detail = "feature update within $feature day(s) (limit 60)" }
            }
            'Expedite' {
                [pscustomobject]@{ Check = 'Update ring'; Target = $r.Name; Status = $(if ($quality -le 3) { 'PASS' } else { 'FAIL' }); Detail = "critical updates installed within $quality day(s) (BR-16: 72 h)" }
            }
            'FeatureUpdate' {
                [pscustomobject]@{ Check = 'Update ring'; Target = $r.Name; Status = $(if ($r.TargetVersion -match '^Windows 11, version \d{2}H[12]$') { 'PASS' } else { 'FAIL' }); Detail = "pinned to '$($r.TargetVersion)'" }
            }
            default { [pscustomobject]@{ Check = 'Update ring'; Target = $r.Name; Status = 'FAIL'; Detail = "unknown type '$($r.Type)'" } }
        }
    }
}

Export-ModuleMember -Function Import-TcCaPolicy, New-TcIdentityDirectory, Get-TcIdentityType, Get-TcCaSignInResult,
    Test-TcCaPolicyDesign, ConvertTo-TcGraphCaPolicy, Test-TcUpdateRing
