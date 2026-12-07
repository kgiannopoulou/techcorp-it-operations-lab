#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Unit tests for the TechCorp.Identity module (Milestone 7): the Conditional Access
# evaluator, the design rules, the Microsoft Graph bodies and the update-ring check,
# plus the Test-TechCorpConditionalAccess.ps1 script on the repository data.

BeforeDiscovery {
    # -ForEach data must exist when Pester discovers the tests, before BeforeAll runs
    $CaseData = @(Import-Csv (Join-Path $PSScriptRoot '../../05-microsoft-365/entra-id/ca-test-cases.csv') -Encoding UTF8 | ForEach-Object {
            @{ Id = $_.Id; Description = $_.Description; Persona = $_.Persona; ExpectedRequirements = $_.ExpectedRequirements; ExpectedAccess = $_.ExpectedAccess; Case = $_ }
        })
}

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Identity/TechCorp.Identity.psd1') -Force
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $entra = Join-Path $root '05-microsoft-365/entra-id'
    $PolicyRows = @(Import-Csv (Join-Path $entra 'conditional-access-policies.csv') -Encoding UTF8)
    $Policies = @(Import-TcCaPolicy -Row $PolicyRows)
    $Admins = @(Import-Csv (Join-Path $root '05-microsoft-365/tenant/cloud-admins.csv'))
    $Methods = @(Import-Csv (Join-Path $entra 'authentication-methods.csv'))
    $Dir = Get-TcIdentityDirectory -Employee @(Import-Csv (Join-Path $root '00-company-overview/data/employees.csv')) -CloudAdmin $Admins `
        -CloudGroup @(Import-Csv (Join-Path $entra 'cloud-groups.csv')) -NamedLocation @(Import-Csv (Join-Path $entra 'named-locations.csv') -Encoding UTF8)

    function New-SignIn([hashtable]$Override) {
        $s = [ordered]@{ Id = 'T'; User = 'levi.ackerman'; App = 'Office365'; UserAction = ''; ClientApp = 'MobileDesktop'; Platform = 'windows'
            Country = 'GR'; InOffice = 'No'; Device = 'Compliant'; ProtectedApp = 'No'; AuthFlow = '' }
        foreach ($k in $Override.Keys) { $s[$k] = $Override[$k] }
        [pscustomobject]$s
    }
    function New-Policy([hashtable]$Override) {
        $p = [ordered]@{ Id = 'CA900'; Name = 'CA900-AllUsers-AllApps-Test'; Wave = '1'; IncludeUsers = 'All'; ExcludeUsers = 'Group:CA-Exclude-BreakGlass'
            Applications = 'All'; UserAction = ''; ClientApps = 'All'; IncludePlatforms = 'All'; ExcludePlatforms = ''; IncludeLocations = 'All'
            ExcludeLocations = ''; AuthFlows = ''; Grant = 'MFA'; GrantOperator = 'OR'; Session = ''; Requirements = 'BR-11'; Purpose = 'test' }
        foreach ($k in $Override.Keys) { $p[$k] = $Override[$k] }
        Import-TcCaPolicy -Row ([pscustomobject]$p)
    }
}

Describe 'Import-TcCaPolicy' {
    It 'turns every list column into an array, empty columns into empty arrays' {
        $p = @($Policies | Where-Object Id -eq 'CA004')[0]
        @($p.ExcludeUsers).Count | Should -Be 2
        @($p.ExcludeLocations) | Should -Be @('Office', 'AllowedCountries')
        $p.ExcludePlatforms.Count | Should -Be 0
        $p.Wave | Should -Be 2
    }
    It 'parses session controls into a table' {
        $p = @($Policies | Where-Object Id -eq 'CA003')[0]
        $p.Session.SignInFrequency | Should -Be '4h'
        $p.Session.PersistentBrowser | Should -Be 'Never'
    }
}

Describe 'Get-TcIdentityType' {
    It 'classifies <User> as <Type>' -ForEach @(
        @{ User = 'hange.zoe'; Type = 'Staff' }
        @{ User = 'ADM-Eren.Yeager@techcorpsolutions.onmicrosoft.com'; Type = 'Admin' }
        @{ User = 'bg-admin02@techcorpsolutions.onmicrosoft.com'; Type = 'BreakGlass' }
        @{ User = 'someone@client.example'; Type = 'Guest' }
    ) {
        Get-TcIdentityType -User $User -Directory $Dir | Should -Be $Type
    }
}

Describe 'Get-TcCaSignInResult - the committed test sign-ins' {
    It '<Id>: <Description>' -ForEach $CaseData {
        $r = Get-TcCaSignInResult -Policy $Policies -SignIn $Case -Directory $Dir
        $r.IdentityType | Should -Be $Persona
        $r.Requirements | Should -Be $ExpectedRequirements
        $r.Access | Should -Be $ExpectedAccess
    }
}

Describe 'Get-TcCaSignInResult - rules of the model' {
    It 'never applies any policy to a break-glass account' {
        $r = Get-TcCaSignInResult -Policy $Policies -SignIn (New-SignIn @{ User = 'bg-admin01@techcorpsolutions.onmicrosoft.com'; Country = 'CN'; ClientApp = 'Other'; AuthFlow = 'DeviceCode' }) -Directory $Dir
        $r.Applied.Count | Should -Be 0
        $r.Access | Should -Be 'Granted'
    }
    It 'lets a member of the travel exception group sign in from outside the EU/EEA' {
        $dir2 = $Dir.Clone(); $dir2.Groups = $Dir.Groups.Clone(); $dir2.Groups['CA-Exception-TravelOutsideEEA'] = @('connie.springer')
        $r = Get-TcCaSignInResult -Policy $Policies -SignIn (New-SignIn @{ User = 'connie.springer'; Country = 'US' }) -Directory $dir2
        $r.Applied | Should -Not -Contain 'CA004'
        $r.Access | Should -Be 'Granted'
    }
    It 'denies when one applied policy is not satisfied and names it' {
        $r = Get-TcCaSignInResult -Policy $Policies -SignIn (New-SignIn @{ Device = 'Unmanaged' }) -Directory $Dir
        $r.Access | Should -Be 'Denied'
        $r.DeniedBy | Should -Be @('CA005')
    }
    It 'counts the office IP range as a location' {
        $r = Get-TcCaSignInResult -Policy $Policies -SignIn (New-SignIn @{ User = 'mikasa.ackerman'; App = ''; UserAction = 'RegisterSecurityInfo'; InOffice = 'Yes' }) -Directory $Dir
        $r.Applied | Should -Not -Contain 'CA008'
    }
    It 'requires every control with the AND operator' {
        $p = New-Policy @{ Grant = 'MFA;CompliantDevice'; GrantOperator = 'AND' }
        (Get-TcCaSignInResult -Policy $p -SignIn (New-SignIn @{ Device = 'HybridJoined' }) -Directory $Dir).Access | Should -Be 'Denied'
        (Get-TcCaSignInResult -Policy $p -SignIn (New-SignIn @{ Device = 'Compliant' }) -Directory $Dir).Access | Should -Be 'Granted'
    }
    It 'does not give staff a phishing-resistant method' {
        $p = New-Policy @{ Grant = 'PhishingResistantMFA' }
        (Get-TcCaSignInResult -Policy $p -SignIn (New-SignIn @{}) -Directory $Dir).Access | Should -Be 'Denied'
    }
    It 'treats Exchange ActiveSync as legacy and the browser as modern' {
        $p = New-Policy @{ ClientApps = 'Legacy'; Grant = 'Block' }
        (Get-TcCaSignInResult -Policy $p -SignIn (New-SignIn @{ ClientApp = 'ExchangeActiveSync' }) -Directory $Dir).Access | Should -Be 'Denied'
        (Get-TcCaSignInResult -Policy $p -SignIn (New-SignIn @{ ClientApp = 'Browser' }) -Directory $Dir).Access | Should -Be 'Granted'
    }
    It 'throws for a named location that does not exist' {
        $p = New-Policy @{ IncludeLocations = 'Mars' }
        { Get-TcCaSignInResult -Policy $p -SignIn (New-SignIn @{}) -Directory $Dir } | Should -Throw '*Mars*'
    }
}

Describe 'Test-TcCaPolicyDesign' {
    It 'passes the committed design' {
        @(Test-TcCaPolicyDesign -Policy $Policies -Directory $Dir -AuthMethod $Methods | Where-Object Status -ne 'PASS') | Should -BeNullOrEmpty
    }
    It 'fails a policy that does not exclude the break-glass group' {
        $p = @($Policies) + @(New-Policy @{ ExcludeUsers = '' })
        $f = @(Test-TcCaPolicyDesign -Policy $p -Directory $Dir -AuthMethod $Methods | Where-Object Status -eq 'FAIL')
        $f.Detail | Should -Contain 'excludes the break-glass group'
    }
    It 'fails Block combined with another control, and a bad name' {
        $p = @($Policies) + @(New-Policy @{ Grant = 'Block;MFA'; Name = 'Block everything' })
        $f = @(Test-TcCaPolicyDesign -Policy $p -Directory $Dir -AuthMethod $Methods | Where-Object Status -eq 'FAIL').Detail
        $f | Should -Contain 'Block is not combined with other controls'
        @($f | Where-Object { $_ -like "name 'Block everything'*" }).Count | Should -Be 1
    }
    It 'fails when MFA everywhere has a trusted-location exemption' {
        $p = @($Policies | Where-Object Id -ne 'CA002') + @(New-Policy @{ Id = 'CA002'; Name = 'CA002-AllUsers-AllApps-RequireMFA'; ClientApps = 'Modern'; ExcludeLocations = 'Office' })
        $f = @(Test-TcCaPolicyDesign -Policy $p -Directory $Dir -AuthMethod $Methods | Where-Object Status -eq 'FAIL')
        $f.Target | Should -Contain 'BR-11'
    }
    It 'fails when SMS is enabled' {
        $m = @($Methods | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.Method -eq 'SMS') { $c.State = 'Enabled' }; $c })
        @(Test-TcCaPolicyDesign -Policy $Policies -Directory $Dir -AuthMethod $m | Where-Object Status -eq 'FAIL').Target | Should -Be 'method SMS'
    }
    It 'fails when the break-glass group is missing an account' {
        $dir2 = $Dir.Clone(); $dir2.Groups = $Dir.Groups.Clone(); $dir2.Groups['CA-Exclude-BreakGlass'] = @('bg-admin01@techcorpsolutions.onmicrosoft.com')
        @(Test-TcCaPolicyDesign -Policy $Policies -Directory $dir2 -AuthMethod $Methods | Where-Object Status -eq 'FAIL').Target | Should -Be 'CA-Exclude-BreakGlass'
    }
}

Describe 'ConvertTo-TcGraphCaPolicy' {
    It 'is report-only unless told otherwise' {
        (ConvertTo-TcGraphCaPolicy -Policy $Policies[0]).state | Should -Be 'enabledForReportingButNotEnforced'
        (ConvertTo-TcGraphCaPolicy -Policy $Policies[0] -State enabled).state | Should -Be 'enabled'
    }
    It 'blocks legacy clients by client app type' {
        $b = ConvertTo-TcGraphCaPolicy -Policy @($Policies | Where-Object Id -eq 'CA001')[0]
        $b.conditions.clientAppTypes | Should -Be @('exchangeActiveSync', 'other')
        $b.grantControls.builtInControls | Should -Be @('block')
        $b.conditions.users.excludeGroups | Should -Be @('{{group:CA-Exclude-BreakGlass}}')
    }
    It 'targets admin roles by template id and uses the phishing-resistant strength' {
        $b = ConvertTo-TcGraphCaPolicy -Policy @($Policies | Where-Object Id -eq 'CA003')[0] -AdminRole 'Global Administrator', 'Intune Administrator'
        $b.conditions.users.includeRoles | Should -Be @('62e90394-69f5-4237-9190-012177145e10', '3a2c62db-5318-420d-8d74-23affee5d9d5')
        $b.grantControls.authenticationStrength.id | Should -Be '00000000-0000-0000-0000-000000000004'
        $b.sessionControls.signInFrequency.value | Should -Be 4
        $b.sessionControls.persistentBrowser.mode | Should -Be 'never'
    }
    It 'throws for a role without a known template id' {
        { ConvertTo-TcGraphCaPolicy -Policy @($Policies | Where-Object Id -eq 'CA003')[0] -AdminRole 'Coffee Administrator' } | Should -Throw '*Coffee*'
    }
    It 'maps devices, app protection, locations, device code and user actions' {
        $ca5 = ConvertTo-TcGraphCaPolicy -Policy @($Policies | Where-Object Id -eq 'CA005')[0]
        $ca5.grantControls.builtInControls | Should -Be @('compliantDevice', 'domainJoinedDevice')
        $ca5.conditions.platforms.excludePlatforms | Should -Be @('iOS', 'android')
        (ConvertTo-TcGraphCaPolicy -Policy @($Policies | Where-Object Id -eq 'CA006')[0]).grantControls.builtInControls | Should -Contain 'compliantApplication'
        (ConvertTo-TcGraphCaPolicy -Policy @($Policies | Where-Object Id -eq 'CA004')[0]).conditions.locations.excludeLocations | Should -Be @('{{location:Office}}', '{{location:AllowedCountries}}')
        (ConvertTo-TcGraphCaPolicy -Policy @($Policies | Where-Object Id -eq 'CA007')[0]).conditions.authenticationFlows.transferMethods | Should -Be 'deviceCodeFlow'
        $ca8 = ConvertTo-TcGraphCaPolicy -Policy @($Policies | Where-Object Id -eq 'CA008')[0]
        $ca8.conditions.applications.includeUserActions | Should -Be @('urn:user:registersecurityinfo')
        $ca8.conditions.users.excludeUsers | Should -Be @('GuestsOrExternalUsers')
    }
}

Describe 'Test-TcUpdateRing' {
    It 'passes the committed rings' {
        @(Test-TcUpdateRing -Ring @(Import-Csv (Join-Path $root '05-microsoft-365/intune/update-rings.csv') -Encoding UTF8) | Where-Object Status -ne 'PASS') | Should -BeNullOrEmpty
    }
    It 'fails a ring that can take longer than 14 days (deferral + deadline + grace)' {
        $ring = [pscustomobject]@{ Name = 'Slow'; Type = 'Ring'; QualityDeferralDays = 7; FeatureDeferralDays = 0; QualityDeadlineDays = 7; FeatureDeadlineDays = 7; GracePeriodDays = 2; TargetVersion = '' }
        $r = @(Test-TcUpdateRing -Ring $ring)
        $r[0].Status | Should -Be 'FAIL'
        $r[0].Detail | Should -Match '16 day'
    }
    It 'fails an expedite policy slower than 72 hours' {
        $ring = [pscustomobject]@{ Name = 'Exp'; Type = 'Expedite'; QualityDeferralDays = 0; FeatureDeferralDays = ''; QualityDeadlineDays = 2; FeatureDeadlineDays = ''; GracePeriodDays = 2; TargetVersion = '' }
        (Test-TcUpdateRing -Ring $ring).Status | Should -Be 'FAIL'
    }
}

Describe 'Test-TechCorpConditionalAccess.ps1' {
    It 'passes on the repository data, writes the report and one Graph body per policy' {
        $md = Join-Path $TestDrive 'ca.md'
        $out = Join-Path $TestDrive 'graph'
        $r = @(& (Join-Path $root '07-powershell/microsoft-365/Test-TechCorpConditionalAccess.ps1') -ExportPath $out -MarkdownPath $md)
        $LASTEXITCODE | Should -Be 0
        @($r | Where-Object Status -ne 'PASS') | Should -BeNullOrEmpty
        @(Get-ChildItem $out -Filter '*.json').Count | Should -Be $Policies.Count
        Get-Content $md -Raw | Should -Match 'Simulated, not tenant evidence'
        $json = Get-Content (Join-Path $out "$($Policies[0].Name).json") -Raw | ConvertFrom-Json
        $json.state | Should -Be 'enabledForReportingButNotEnforced'
    }
}
