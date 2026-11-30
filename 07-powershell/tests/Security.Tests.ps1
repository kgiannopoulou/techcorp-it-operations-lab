#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Milestone 9 security scripts, run on the training samples and fixtures.
# Active Directory, Graph and Exchange Online are replaced by stub functions +
# Pester mocks (same approach as UserManagement.Tests.ps1).

BeforeAll {
    $Security = Join-Path $PSScriptRoot '../security'
    $Root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $IsWindowsHost = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT

    function Get-ADUser { param($Identity, $Filter, $Properties, $Server, $SearchBase) }
    function Get-ADPrincipalGroupMembership { param($Identity, $Server) }
    function Get-ADGroupMember { param($Identity, [switch]$Recursive, $Server) }
    function Disable-ADAccount { param($Identity, $Server) }
    function Set-ADAccountPassword { param($Identity, [switch]$Reset, $NewPassword, $Server) }
    function Get-InboxRule { param($Mailbox) }
    function Remove-InboxRule { [CmdletBinding(SupportsShouldProcess)] param($Identity) }
    function Get-Mailbox { param($Identity) }
    function Set-Mailbox { param($Identity, $ForwardingSmtpAddress, $DeliverToMailboxAndForward, $Type) }
    function Get-MgUserAuthenticationMethod { param($UserId) }
    function Get-MgAuditLogSignIn { param($Filter, $Top) }
    function Revoke-MgUserSignInSession { param($UserId) }
}

Describe 'Get-TechCorpPhishingReport.ps1' {
    BeforeAll {
        $out = Join-Path $TestDrive 'phishing'
        $rows = @(& (Join-Path $Security 'Get-TechCorpPhishingReport.ps1') -Path (Join-Path $Root '08-cybersecurity/phishing/samples') -OutputFolder $out -Now '2027-03-16' 6>$null)
        $exit = $LASTEXITCODE
    }
    It 'triages every sample with the expected verdict' {
        $rows.Count | Should -Be 4
        ($rows | Where-Object File -like 'legit-*').Verdict | Should -Be 'NoIndicators'
        @($rows | Where-Object File -like 'phish-*' | ForEach-Object Verdict | Sort-Object -Unique) | Should -Be @('Phishing')
        $exit | Should -Be 2
    }
    It 'writes the IOC list with real values to block, without our own domain' {
        $iocs = @(Import-Csv (Join-Path $out 'phishing-iocs-2027-03-16.csv'))
        $iocs.Value | Should -Contain 'https://login.micros0ftonline.example/common/oauth2/authorize?client=tc'
        $iocs.Value | Should -Contain 'techc0rp.example'
        $iocs.Value | Should -Contain 'Remittance_Advice_4471.pdf.htm'
        @($iocs | Where-Object { $_.Value -like '*@techcorp.example' -or $_.Value -eq 'techcorp.example' }).Count | Should -Be 0
        @($iocs | Where-Object Source -like 'legit-*').Count | Should -Be 0
    }
    It 'shows only defanged links and addresses in the HTML report' {
        $html = Get-Content (Join-Path $out 'phishing-2027-03-16.html') -Raw
        $html | Should -Match ([regex]::Escape('hxxps://login[.]micros0ftonline[.]example'))
        $html | Should -Not -Match ([regex]::Escape('https://login.micros0ftonline.example'))
        $html | Should -Not -Match ([regex]::Escape('it-servicedesk@techc0rp.example'))
    }
    It 'exits 0 for a clean message' {
        & (Join-Path $Security 'Get-TechCorpPhishingReport.ps1') -Path (Join-Path $Root '08-cybersecurity/phishing/samples/legit-001-supplier-order.eml') -OutputFolder $out -Now '2027-03-16' 6>$null | Out-Null
        $LASTEXITCODE | Should -Be 0
    }
    It 'refuses a folder without .eml files' {
        { & (Join-Path $Security 'Get-TechCorpPhishingReport.ps1') -Path $TestDrive -OutputFolder $out 6>$null } | Should -Throw '*No .eml files*'
    }
}

Describe 'Get-TechCorpSecurityEventReport.ps1 -InputCsv' {
    BeforeAll {
        $out = Join-Path $TestDrive 'events'
        $sample = Join-Path $Root '08-cybersecurity/security-logs/samples/security-events-2027-w10.csv'
    }
    It 'reports the planted findings, worst first, and exits 2' {
        $f = @(& (Join-Path $Security 'Get-TechCorpSecurityEventReport.ps1') -InputCsv $sample -OutputFolder $out -Now '2027-03-13' 6>$null)
        $LASTEXITCODE | Should -Be 2
        $f.Count | Should -Be 14
        $f[0].Status | Should -Be 'FAIL'
        $f[-1].Status | Should -Be 'WARN'
        Get-Content (Join-Path $out 'security-events-2027-03-13.html') -Raw | Should -Match 'PasswordSpray'
        @(Import-Csv (Join-Path $out 'security-events-2027-03-13.csv')).Count | Should -Be 14
    }
    It 'uses the privileged groups from privileged-access.csv' {
        $csv = Join-Path $TestDrive 'gg.csv'
        @('TimeCreated,Id,Computer,Account,Group,Member,Actor,SourceIp,Workstation,LogonType,Status,Detail'
            '2027-03-10T10:00:00,4728,TC-DC01,,GG_IT_WorkstationAdmins,CN=Porco Galliard,adm-eren.yeager,,,,,') | Set-Content $csv
        $f = @(& (Join-Path $Security 'Get-TechCorpSecurityEventReport.ps1') -InputCsv $csv -OutputFolder $out -Now '2027-03-13' 6>$null)
        $f.Rule | Should -Be 'PrivilegedGroupAdd'
    }
    It 'exits 0 when there is nothing to report' {
        $csv = Join-Path $TestDrive 'empty.csv'
        Get-Content $sample -TotalCount 1 | Set-Content $csv
        & (Join-Path $Security 'Get-TechCorpSecurityEventReport.ps1') -InputCsv $csv -OutputFolder $out -Now '2027-03-13' 6>$null | Out-Null
        $LASTEXITCODE | Should -Be 0
    }
}

Describe 'Test-TechCorpHardening.ps1 -StateCsv' {
    BeforeAll {
        $out = Join-Path $TestDrive 'hardening'
        $script = Join-Path $Security 'Test-TechCorpHardening.ps1'
        $baseline = @(Import-Csv (Join-Path $Root '08-cybersecurity/hardening/hardening-baseline.csv'))
        $asr = @(Import-Csv (Join-Path $Root '08-cybersecurity/endpoint-protection/asr-rules.csv'))
        $action = @{ Block = '1'; Audit = '2'; Warn = '6' }
        # a fully compliant laptop: every expected value
        $compliant = @($baseline | ForEach-Object { [pscustomobject]@{ CheckID = $_.CheckID; Present = 'True'; Value = $_.Expected } }) +
        @($asr | ForEach-Object { [pscustomobject]@{ CheckID = 'ASR-' + $_.RuleId.Substring(0, 8).ToUpperInvariant(); Present = 'True'; Value = $action[$_.Mode] } })
        function Write-State([string]$Name, [object[]]$Rows) { $p = Join-Path $TestDrive $Name; $Rows | Export-Csv $p -NoTypeInformation; $p }
    }
    It 'passes a compliant laptop on every applicable check' {
        $r = @(& $script -StateCsv (Write-State 'ok.csv' $compliant) -Role Workstation -ComputerLabel 'TC-LT-004' -OutputFolder $out -Now '2027-03-16' 6>$null)
        $LASTEXITCODE | Should -Be 0
        $r.Count | Should -Be (@($baseline | Where-Object { $_.AppliesTo -match 'All|Workstation' }).Count + $asr.Count)
        @($r | Where-Object Status -ne 'PASS').Count | Should -Be 0
        Test-Path (Join-Path $out 'hardening-TC-LT-004-2027-03-16.html') | Should -BeTrue
    }
    It 'fails a High miss and only warns for a Medium one' {
        $bad = @($compliant | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.CheckID -eq 'HB-09') { $c.Value = '0' }; $c })
        & $script -StateCsv (Write-State 'medium.csv' $bad) -Role Workstation -OutputFolder $out 6>$null | Out-Null
        $LASTEXITCODE | Should -Be 1
        $bad = @($bad | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.CheckID -eq 'HB-01') { $c.Value = '1' }; $c })
        $r = @(& $script -StateCsv (Write-State 'high.csv' $bad) -Role Workstation -OutputFolder $out 6>$null)
        $LASTEXITCODE | Should -Be 2
        ($r | Where-Object Target -like 'HB-01 *').Status | Should -Be 'FAIL'
    }
    It 'accepts a missing value where Windows'' default is safe (SMBv1 driver removed)' {
        $state = @($compliant | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.CheckID -eq 'HB-05') { $c.Present = 'False'; $c.Value = '' }; $c })
        $r = @(& $script -StateCsv (Write-State 'absent.csv' $state) -Role Workstation -OutputFolder $out 6>$null)
        ($r | Where-Object Target -like 'HB-05 *').Status | Should -Be 'PASS'
    }
    It 'applies role-specific checks: Print Spooler on DCs, ASR and RDP only on laptops' {
        $r = @(& $script -StateCsv (Write-State 'dc.csv' $compliant) -Role DomainController -OutputFolder $out 6>$null)
        @($r | Where-Object Target -like 'HB-17 *').Count | Should -Be 1
        @($r | Where-Object Target -like 'ASR-*').Count | Should -Be 0
        @($r | Where-Object Target -like 'HB-16 *').Count | Should -Be 0
    }
    It 'marks checks missing from the export as SKIP' {
        $r = @(& $script -StateCsv (Write-State 'partial.csv' @($compliant | Select-Object -First 5)) -Role Workstation -OutputFolder $out 6>$null)
        @($r | Where-Object Status -eq 'SKIP').Count | Should -BeGreaterThan 0
        $LASTEXITCODE | Should -Be 0
    }
    It 'needs -Role for an export' {
        { & $script -StateCsv (Write-State 'x.csv' $compliant) -OutputFolder $out 6>$null } | Should -Throw '*Give -Role*'
    }
}

Describe 'Test-TechCorpHardening.ps1 live on a Windows runner' -Skip:(-not ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT)) {
    It 'reads every applicable check and exports the state' {
        $state = Join-Path $TestDrive 'state.csv'
        $r = @(& (Join-Path $Security 'Test-TechCorpHardening.ps1') -ExportState $state -OutputFolder (Join-Path $TestDrive 'live') 6>$null)
        $LASTEXITCODE | Should -BeIn @(0, 1, 2)
        $r.Count | Should -BeGreaterThan 15
        @($r | Where-Object { $_.Status -notin 'PASS', 'WARN', 'FAIL' }).Count | Should -Be 0
        @(Import-Csv $state).Count | Should -Be $r.Count
    }
}

Describe 'Get-TechCorpPrivilegedAccessReport.ps1 -InputCsv' {
    BeforeAll {
        $out = Join-Path $TestDrive 'priv'
        $script = Join-Path $Security 'Get-TechCorpPrivilegedAccessReport.ps1'
        $approved = @(Import-Csv (Join-Path $Root '08-cybersecurity/access-control/privileged-access.csv'))
        # the directory exactly as approved
        $exact = @(foreach ($a in $approved) {
                foreach ($m in @($a.ApprovedMembers.Split(';') | Where-Object { $_ })) {
                    [pscustomobject]@{ Directory = $a.Directory; Group = $a.Group; Member = $m; Enabled = 'True'; PasswordLastSet = '2027-02-01' }
                }
            })
        function Write-MemberList([string]$Name, [object[]]$Rows) { $p = Join-Path $TestDrive $Name; $Rows | Export-Csv $p -NoTypeInformation; $p }
    }
    It 'passes a directory that matches the approved list (AD and Entra)' {
        $r = @(& $script -InputCsv (Write-MemberList 'exact.csv' $exact) -OutputFolder $out -Now '2027-04-01' 6>$null)
        $LASTEXITCODE | Should -Be 0
        @($r | Where-Object Status -ne 'PASS').Count | Should -Be 0
        @($r | Where-Object Target -like 'Entra: *').Count | Should -Be @($approved | Where-Object Directory -eq 'Entra').Count
    }
    It 'fails an extra Domain Admin and a Global Administrator who is not break-glass' {
        $rows = $exact + @(
            [pscustomobject]@{ Directory = 'AD'; Group = 'Domain Admins'; Member = 'bertolt.hoover'; Enabled = 'True'; PasswordLastSet = '2027-02-01' }
            [pscustomobject]@{ Directory = 'Entra'; Group = 'Global Administrator'; Member = 'adm-eren.yeager@techcorpsolutions.onmicrosoft.com'; Enabled = ''; PasswordLastSet = '' }
        )
        $r = @(& $script -InputCsv (Write-MemberList 'extra.csv' $rows) -OutputFolder $out -Now '2027-04-01' 6>$null)
        $LASTEXITCODE | Should -Be 2
        @($r | Where-Object Status -eq 'FAIL').Detail | Should -Be @('unapproved member bertolt.hoover', 'unapproved member adm-eren.yeager@techcorpsolutions.onmicrosoft.com')
    }
    It 'flags an admin account nobody owns and an old admin password' {
        $rows = @($exact | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.Member -eq 'wadm-eren.yeager') { $c.PasswordLastSet = '2026-01-01' }; $c }) +
        @([pscustomobject]@{ Directory = 'AD'; Group = 'GG_IT_WorkstationAdmins'; Member = 'wadm-zeke.yeager'; Enabled = 'True'; PasswordLastSet = '2027-02-01' })
        $r = @(& $script -InputCsv (Write-MemberList 'owner.csv' $rows) -OutputFolder $out -Now '2027-04-01' 6>$null)
        ($r | Where-Object Target -eq 'wadm-zeke.yeager' | Where-Object Status -eq 'FAIL').Detail | Should -BeLike '*nobody owns it*'
        ($r | Where-Object { $_.Target -eq 'wadm-eren.yeager' -and $_.Status -eq 'WARN' }).Detail | Should -BeLike 'password 455 days old*'
    }
    It 'lists the group owners for sign-off' {
        & $script -InputCsv (Write-MemberList 'exact2.csv' $exact) -OutputFolder $out -Now '2027-04-02' 6>$null | Out-Null
        Get-Content (Join-Path $out 'privileged-access-2027-04-02.html') -Raw | Should -Match 'Sign-off'
    }
}

Describe 'Invoke-TechCorpAccountContainment.ps1' {
    BeforeAll {
        $calls = New-Object System.Collections.Generic.List[string]
        $fixture = @{ Groups = @('Domain Users', 'GG_HR_Users'); Forward = 'smtp:collector@freemail.example'; ResetLength = 0 }
        $script = Join-Path $Security 'Invoke-TechCorpAccountContainment.ps1'
        $out = Join-Path $TestDrive 'incidents'
        $common = @{ Ticket = 'HD-2027-0311'; OutputFolder = $out; LogPath = (Join-Path $TestDrive 'containment.log'); Now = [datetime]'2027-03-08T11:40:00'; Confirm = $false }
    }
    BeforeEach {
        $calls.Clear()
        $fixture.Groups = @('Domain Users', 'GG_HR_Users')
        $fixture.Forward = 'smtp:collector@freemail.example'
        Mock Get-ADUser -MockWith { [pscustomobject]@{ SamAccountName = $Identity; DisplayName = 'Sasha Blouse'; UserPrincipalName = "$Identity@techcorp.example"; Enabled = $true; LastLogonDate = '2027-03-08'; PasswordLastSet = '2027-02-01'; WhenChanged = '2027-03-08' } }
        Mock Get-ADPrincipalGroupMembership -MockWith { foreach ($g in $fixture.Groups) { [pscustomobject]@{ Name = $g } } }
        Mock Get-InboxRule -MockWith {
            [pscustomobject]@{ Name = '.'; Identity = 'sasha.blouse\1'; Enabled = $true; ForwardTo = @('"c" [SMTP:collector@freemail.example]'); ForwardAsAttachmentTo = $null; RedirectTo = $null; DeleteMessage = $false; MoveToFolder = 'RSS Feeds'; SubjectOrBodyContainsWords = @('invoice'); From = $null; Description = '' }
            [pscustomobject]@{ Name = 'Newsletters'; Identity = 'sasha.blouse\2'; Enabled = $true; ForwardTo = $null; ForwardAsAttachmentTo = $null; RedirectTo = $null; DeleteMessage = $false; MoveToFolder = 'Newsletters'; SubjectOrBodyContainsWords = $null; From = 'news@papyrus-supplies.example'; Description = '' }
        }
        Mock Get-Mailbox -MockWith { [pscustomobject]@{ ForwardingSmtpAddress = $fixture.Forward; ForwardingAddress = $null; DeliverToMailboxAndForward = $true } }
        Mock Get-MgUserAuthenticationMethod -MockWith { [pscustomobject]@{ Id = 'm1'; AdditionalProperties = @{ '@odata.type' = '#microsoft.graph.microsoftAuthenticatorAuthenticationMethod' } } }
        Mock Get-MgAuditLogSignIn -MockWith { throw 'Authentication_RequestFromNonPremiumTenantOrB2CTenant' }
        Mock Revoke-MgUserSignInSession -MockWith { $calls.Add('Revoke') }
        Mock Disable-ADAccount -MockWith { $calls.Add('Disable') }
        Mock Set-ADAccountPassword -MockWith { $calls.Add('Reset'); $fixture.ResetLength = $NewPassword.Length }
        Mock Remove-InboxRule -MockWith { $calls.Add("RemoveRule:$Identity") }
        Mock Set-Mailbox -MockWith { $calls.Add('ClearForwarding') }
    }
    It 'keeps evidence first, then revokes, disables, resets, removes the bad rule and the forwarding' {
        $steps = @(& $script -Identity 'sasha.blouse' -IncludeCloud @common)
        $LASTEXITCODE | Should -Be 0
        $calls | Should -Be @('Revoke', 'Disable', 'Reset', 'RemoveRule:sasha.blouse\1', 'ClearForwarding')
        $steps[1].Step | Should -Be 'Evidence'
        @($steps | Where-Object Status -eq 'MANUAL').Count | Should -Be 4
        $fixture.ResetLength | Should -Be 32
    }
    It 'writes the evidence before any change, including the rule it removes' {
        & $script -Identity 'sasha.blouse' -IncludeCloud @common | Out-Null
        $json = Get-Content (Join-Path $out 'HD-2027-0311-sasha.blouse-evidence.json') -Raw | ConvertFrom-Json
        @($json.InboxRules).Count | Should -Be 2
        $json.SuspiciousRules[0].Name | Should -Be '.'
        $json.Forwarding.ForwardingSmtpAddress | Should -Be 'smtp:collector@freemail.example'
        $json.SignIns | Should -BeLike 'not collected:*'
        $json.AD.Groups | Should -Contain 'GG_HR_Users'
    }
    It 'leaves internal forwarding alone' {
        $fixture.Forward = 'smtp:historia.reiss@techcorp.example'
        $steps = @(& $script -Identity 'sasha.blouse' -IncludeCloud @common)
        $calls | Should -Not -Contain 'ClearForwarding'
        ($steps | Where-Object Step -eq 'Remove forwarding').Status | Should -Be 'Skipped'
    }
    It 'reports a failed step and exits 1 without stopping the rest' {
        Mock Revoke-MgUserSignInSession -MockWith { throw 'Insufficient privileges' }
        $steps = @(& $script -Identity 'sasha.blouse' -IncludeCloud @common)
        $LASTEXITCODE | Should -Be 1
        ($steps | Where-Object Step -eq 'Revoke sessions').Status | Should -Be 'Failed'
        $calls | Should -Contain 'Disable'
    }
    It 'tells you to revoke by hand without -IncludeCloud' {
        $steps = @(& $script -Identity 'sasha.blouse' @common)
        $calls | Should -Be @('Disable', 'Reset')
        ($steps | Where-Object Step -eq 'Revoke sessions').Status | Should -Be 'Skipped'
    }
    It 'refuses <Name> (<Why>)' -ForEach @(
        @{ Name = 'adm-eren.yeager'; Groups = @('Domain Users'); Why = 'admin account' }
        @{ Name = 'levi.ackerman'; Groups = @('Domain Users', 'Domain Admins'); Why = 'Domain Admins member' }
        @{ Name = 'administrator'; Groups = @('Domain Users'); Why = 'built-in account' }
    ) {
        $fixture.Groups = $Groups
        $steps = @(& $script -Identity $Name -IncludeCloud @common)
        $LASTEXITCODE | Should -Be 2
        $steps[0].Status | Should -Be 'Refused'
        $calls.Count | Should -Be 0
    }
    It 'changes nothing under -WhatIf' {
        $steps = @(& $script -Identity 'sasha.blouse' -IncludeCloud @common -WhatIf)
        $calls.Count | Should -Be 0
        @($steps | Where-Object Status -eq 'WhatIf').Count | Should -Be 5
    }
    It 'never writes the new password to the log or the evidence' {
        Mock Set-ADAccountPassword -MockWith { $fixture.Plain = (New-Object System.Net.NetworkCredential('', $NewPassword)).Password }
        & $script -Identity 'sasha.blouse' -IncludeCloud @common | Out-Null
        $fixture.Plain | Should -Not -BeNullOrEmpty
        $text = (Get-Content $common.LogPath -Raw) + (Get-Content (Join-Path $out 'HD-2027-0311-sasha.blouse-evidence.json') -Raw)
        $text.Contains($fixture.Plain) | Should -BeFalse
    }
    It 'requires a ticket number' {
        { & $script -Identity 'sasha.blouse' -Ticket 'now' -OutputFolder $out -LogPath $common.LogPath -Confirm:$false } | Should -Throw
    }
}
