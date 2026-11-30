#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Unit tests for every function of the TechCorp.Security module (Milestone 9).

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Security/TechCorp.Security.psd1') -Force
    $Root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $Samples = Join-Path $Root '08-cybersecurity/phishing/samples'
    $Employees = @(Import-Csv (Join-Path $Root '00-company-overview/data/employees.csv') | ForEach-Object { '{0} {1}' -f $_.FirstName, $_.LastName })
    function Read-Sample([string]$Name) { ConvertFrom-TcEmail -Raw ([IO.File]::ReadAllText((Join-Path $Samples $Name))) }
    function New-Raw([string]$From, [string]$Body = 'Hello') {
        "From: $From`r`nTo: <dot.pixis@techcorp.example>`r`nSubject: test`r`nContent-Type: text/plain`r`n`r`n$Body`r`n"
    }
}

Describe 'MIME and header decoding' {
    It 'decodes RFC 2047 Q and B encoded words' {
        ConvertFrom-TcEncodedWord '=?utf-8?Q?ACTION_REQUIRED:_caf=C3=A9?=' | Should -Be ("ACTION REQUIRED: caf" + [char]0xE9)
        ConvertFrom-TcEncodedWord '=?utf-8?B?SGVsbG8gd29ybGQ=?=' | Should -Be 'Hello world'
        ConvertFrom-TcEncodedWord '=?utf-8?Q?a?= =?utf-8?Q?b?=' | Should -Be 'ab'
        ConvertFrom-TcEncodedWord 'plain text' | Should -Be 'plain text'
    }
    It 'decodes quoted-printable including soft line breaks' {
        ConvertFrom-TcQuotedPrintable "href=3D`"x`" e-=`r`nmail" | Should -Be 'href="x" e-mail'
        ConvertFrom-TcQuotedPrintable 'trailing =' | Should -Be 'trailing ='
    }
    It 'unfolds folded header lines and keeps the order' {
        $h = @(ConvertFrom-TcMailHeader "Received: from a`r`n by b`r`nReceived: from c`r`nSubject: x")
        $h.Count | Should -Be 3
        $h[0].Value | Should -Be 'from a by b'
        $h[2].Name | Should -Be 'Subject'
    }
    It 'splits display name, address and domain' -ForEach @(
        @{ In = '"Erwin Smith" <Erwin.Smith.CEO@Freemail.example>'; Name = 'Erwin Smith'; Address = 'erwin.smith.ceo@freemail.example'; Domain = 'freemail.example' }
        @{ In = 'Erwin Smith <e@x.example>'; Name = 'Erwin Smith'; Address = 'e@x.example'; Domain = 'x.example' }
        @{ In = '<orders@papyrus-supplies.example>'; Name = ''; Address = 'orders@papyrus-supplies.example'; Domain = 'papyrus-supplies.example' }
        @{ In = 'bare@x.example'; Name = ''; Address = 'bare@x.example'; Domain = 'x.example' }
        @{ In = ''; Name = ''; Address = ''; Domain = '' }
    ) {
        $a = ConvertFrom-TcAddress $In
        $a.DisplayName | Should -Be $Name
        $a.Address | Should -Be $Address
        $a.Domain | Should -Be $Domain
    }
    It 'extracts HTML links with their visible text and plain-text URLs once' {
        $u = @(Get-TcEmailUrl -Text 'see https://a.example/x. and https://a.example/x' -Html '<p><a class="b" href="https://evil.example/login?a=1&amp;b=2">https://bank.example</a></p>')
        $u.Count | Should -Be 2
        $u[0].Url | Should -Be 'https://evil.example/login?a=1&b=2'
        $u[0].Host | Should -Be 'evil.example'
        $u[0].DisplayText | Should -Be 'https://bank.example'
        $u[1].Url | Should -Be 'https://a.example/x'
    }
    It 'ignores mailto: and relative links' {
        @(Get-TcEmailUrl -Html '<a href="mailto:a@b.example">mail</a><a href="/x">x</a>').Count | Should -Be 0
    }
}

Describe 'ConvertFrom-TcEmail on the training samples' {
    It 'parses phish-001: decoded subject, authentication, sender IP, QP-encoded link' {
        $m = Read-Sample 'phish-001-password-expiry.eml'
        $m.Subject | Should -Be 'ACTION REQUIRED: Your password expires today'
        $m.From.Address | Should -Be 'it-servicedesk@techc0rp.example'
        $m.ReplyTo.Domain | Should -Be 'freemail.example'
        $m.Spf, $m.Dkim, $m.Dmarc | Should -Be @('pass', 'pass', 'pass')
        $m.SenderIp | Should -Be '198.51.100.23'
        @($m.Received).Count | Should -Be 2
        $m.TextBody | Should -Match 'verify your account'
        @($m.Urls | Where-Object DisplayText -ne '')[0].Url | Should -Be 'https://login.micros0ftonline.example/common/oauth2/authorize?client=tc'
    }
    It 'trusts only the topmost Authentication-Results (phish-003 carries a forged "pass" lower down)' {
        $m = Read-Sample 'phish-003-remittance-attachment.eml'
        $m.Dmarc | Should -Be 'fail'
        $m.Spf | Should -Be 'fail'
        $m.SenderIp | Should -Be '192.0.2.150'
    }
    It 'finds the base64 attachment with its decoded size' {
        $m = Read-Sample 'phish-003-remittance-attachment.eml'
        @($m.Attachments).Count | Should -Be 1
        $m.Attachments[0].Name | Should -Be 'Remittance_Advice_4471.pdf.htm'
        $m.Attachments[0].Size | Should -Be 99
        $m.TextBody | Should -Match 'remittance advice'
    }
    It 'parses a single-part message (phish-002)' {
        $m = Read-Sample 'phish-002-ceo-payment-request.eml'
        $m.From.DisplayName | Should -Be 'Erwin Smith'
        $m.TextBody | Should -Match 'wire transfer'
        @($m.Attachments).Count | Should -Be 0
    }
    It 'falls back to the first public IP in Received when there is no Authentication-Results' {
        $raw = "Received: from inner (10.0.0.5) by relay`r`nReceived: from out.example (203.0.113.9) by mx`r`nFrom: a@b.example`r`n`r`nx"
        (ConvertFrom-TcEmail -Raw $raw).SenderIp | Should -Be '203.0.113.9'
        (ConvertFrom-TcEmail -Raw $raw).Dmarc | Should -Be 'none'
    }
}

Describe 'Domain helpers' {
    It 'computes edit distance' -ForEach @(
        @{ A = 'techcorp'; B = 'techc0rp'; D = 1 }, @{ A = 'kitten'; B = 'sitting'; D = 3 }, @{ A = ''; B = 'abc'; D = 3 }, @{ A = 'Same'; B = 'same'; D = 0 }
    ) { Get-TcEditDistance $A $B | Should -Be $D }
    It 'reduces a host to its registrable domain' {
        Get-TcRegistrableDomain 'login.micros0ftonline.example' | Should -Be 'micros0ftonline.example'
        Get-TcRegistrableDomain 'techcorp.example' | Should -Be 'techcorp.example'
    }
    It 'flags <Domain> as a lookalike of <Of>' -ForEach @(
        @{ Domain = 'techc0rp.example'; Of = 'techcorp.example' }
        @{ Domain = 'mail.techcorp-support.example'; Of = 'techcorp.example' }
        @{ Domain = 'tecbcorp.example'; Of = 'techcorp.example' }
        @{ Domain = 'login.micros0ftonline.example'; Of = 'microsoftonline.com' }
        @{ Domain = 'rnicrosoft.com'; Of = 'microsoft.com' }
    ) {
        Test-TcLookalikeDomain -Domain $Domain -OwnDomain 'techcorp.example' -BrandDomain 'microsoft.com', 'microsoftonline.com', 'office.com' | Should -Be $Of
    }
    It 'does not flag <Domain>' -ForEach @(
        @{ Domain = 'techcorp.example' }, @{ Domain = 'mail.techcorp.example' }, @{ Domain = 'papyrus-supplies.example' }
        @{ Domain = 'office-supplies.example' }, @{ Domain = 'login.microsoftonline.com' }, @{ Domain = '' }
    ) {
        Test-TcLookalikeDomain -Domain $Domain -OwnDomain 'techcorp.example' -BrandDomain 'microsoft.com', 'microsoftonline.com', 'office.com' | Should -BeNullOrEmpty
    }
    It 'defangs URLs, addresses and IPs' {
        ConvertTo-TcDefanged 'https://evil.example/x' | Should -Be 'hxxps://evil[.]example/x'
        ConvertTo-TcDefanged 'a.b@c.example' | Should -Be 'a[.]b[@]c[.]example'
        ConvertTo-TcDefanged '198.51.100.23' | Should -Be '198[.]51[.]100[.]23'
    }
    It 'recognises private addresses' -ForEach @(
        @{ Ip = '10.10.20.83'; Private = $true }, @{ Ip = '172.20.1.1'; Private = $true }, @{ Ip = '192.168.1.1'; Private = $true }
        @{ Ip = '100.64.0.1'; Private = $true }, @{ Ip = '172.32.0.1'; Private = $false }, @{ Ip = '198.51.100.23'; Private = $false }, @{ Ip = 'nonsense'; Private = $false }
    ) { Test-TcPrivateIp $Ip | Should -Be $Private }
}

Describe 'Phishing indicators and verdicts' {
    BeforeAll {
        function Get-Result([string]$Name) {
            $i = @(Get-TcPhishingIndicator -Message (Read-Sample $Name) -EmployeeName $Employees)
            [pscustomobject]@{ Names = @($i | ForEach-Object Indicator); Verdict = (Get-TcPhishingVerdict -Indicator $i) }
        }
    }
    It 'gives the legitimate supplier mail no indicators' {
        $r = Get-Result 'legit-001-supplier-order.eml'
        $r.Names.Count | Should -Be 0
        $r.Verdict.Status | Should -Be 'PASS'
    }
    It 'catches phish-001 although SPF, DKIM and DMARC pass (attacker owns the lookalike domain)' {
        $r = Get-Result 'phish-001-password-expiry.eml'
        $r.Names | Should -Contain 'LookalikeSender'
        $r.Names | Should -Contain 'LinkTextMismatch'
        $r.Names | Should -Contain 'LookalikeLink'
        $r.Names | Should -Contain 'ReplyToMismatch'
        $r.Names | Should -Not -Contain 'DmarcFail'
        $r.Verdict.Score | Should -Be 12
        $r.Verdict.Verdict | Should -Be 'Phishing'
    }
    It 'catches the CEO-fraud mail by display name, reply-to and wording' {
        $r = Get-Result 'phish-002-ceo-payment-request.eml'
        $r.Names | Should -Be @('DisplayNameImpersonation', 'ReplyToMismatch', 'UrgencyLanguage')
        $r.Verdict.Status | Should -Be 'FAIL'
    }
    It 'catches the spoofed own-domain mail with an HTML attachment' {
        $r = Get-Result 'phish-003-remittance-attachment.eml'
        foreach ($n in 'DmarcFail', 'SpfFail', 'RiskyAttachment', 'DoubleExtension') { $r.Names | Should -Contain $n }
        $r.Verdict.Score | Should -Be 10
    }
    It 'does not call a real colleague an impersonation' {
        $m = ConvertFrom-TcEmail -Raw (New-Raw '"Erwin Smith" <erwin.smith@techcorp.example>')
        @(Get-TcPhishingIndicator -Message $m -EmployeeName $Employees).Count | Should -Be 0
    }
    It 'flags links to bare IP addresses and archives' {
        $raw = "From: a@partner.example`r`nContent-Type: multipart/mixed; boundary=`"q`"`r`n`r`n--q`r`nContent-Type: text/plain`r`n`r`nget it at http://203.0.113.5/x`r`n--q`r`nContent-Type: application/zip; name=`"files.zip`"`r`nContent-Transfer-Encoding: base64`r`n`r`nUEsDBA==`r`n--q--`r`n"
        $names = @(Get-TcPhishingIndicator -Message (ConvertFrom-TcEmail -Raw $raw) | ForEach-Object Indicator)
        $names | Should -Be @('IpAddressLink', 'ArchiveAttachment')
    }
    It 'maps scores to verdicts at the documented thresholds' -ForEach @(
        @{ W = @(1); V = 'NoIndicators'; S = 'PASS' }, @{ W = @(2); V = 'Suspicious'; S = 'WARN' }, @{ W = @(3, 1); V = 'Suspicious'; S = 'WARN' }
        @{ W = @(3, 2); V = 'Phishing'; S = 'FAIL' }, @{ W = @(); V = 'NoIndicators'; S = 'PASS' }
    ) {
        $result = Get-TcPhishingVerdict -Indicator @($W | ForEach-Object { [pscustomobject]@{ Indicator = 'x'; Weight = $_; Detail = '' } })
        $result.Verdict | Should -Be $V
        $result.Status | Should -Be $S
    }
}

Describe 'Get-TcSuspiciousInboxRule' {
    BeforeAll {
        function New-Rule([hashtable]$p) {
            $r = [ordered]@{ Name = 'Rule'; Identity = 'id'; Enabled = $true; ForwardTo = $null; ForwardAsAttachmentTo = $null; RedirectTo = $null
                DeleteMessage = $false; MoveToFolder = $null; SubjectOrBodyContainsWords = $null }
            foreach ($k in $p.Keys) { $r[$k] = $p[$k] }
            [pscustomobject]$r
        }
    }
    It 'flags <Why>' -ForEach @(
        @{ Why = 'forwarding outside the company'; Rule = @{ ForwardTo = @('"x" [SMTP:collector@freemail.example]') }; Reason = 'ForwardTo external' }
        @{ Why = 'redirecting outside'; Rule = @{ RedirectTo = @('a@b.example') }; Reason = 'RedirectTo external' }
        @{ Why = 'deleting mail'; Rule = @{ DeleteMessage = $true }; Reason = 'deletes messages' }
        @{ Why = 'hiding mail in RSS Feeds'; Rule = @{ MoveToFolder = 'RSS Feeds' }; Reason = 'hides mail' }
        @{ Why = 'filtering on payment words'; Rule = @{ SubjectOrBodyContainsWords = @('invoice') }; Reason = 'filters on' }
        @{ Why = 'a meaningless name'; Rule = @{ Name = '..' }; Reason = 'meaningless name' }
    ) {
        $r = @(Get-TcSuspiciousInboxRule -Rule (New-Rule $Rule))
        $r.Count | Should -Be 1
        $r[0].Reasons | Should -BeLike "*$Reason*"
    }
    It 'leaves ordinary rules and internal forwarding alone' {
        $rules = @(
            New-Rule @{ Name = 'Newsletters'; MoveToFolder = 'Newsletters' }
            New-Rule @{ Name = 'To Petra'; ForwardTo = @('"Petra Ral" [EX:/o=ExchangeLabs/ou=Exchange Administrative Group/cn=Recipients/cn=petra]') }
            New-Rule @{ Name = 'To support'; RedirectTo = @('support@techcorp.example') }
        )
        @(Get-TcSuspiciousInboxRule -Rule $rules).Count | Should -Be 0
    }
    It 'accepts pipeline input' {
        @((New-Rule @{ DeleteMessage = $true }), (New-Rule @{}) | Get-TcSuspiciousInboxRule).Count | Should -Be 1
    }
}

Describe 'ConvertFrom-TcWinEvent' {
    BeforeAll {
        $ns = 'http://schemas.microsoft.com/win/2004/08/events/event'
        function New-EventXml([int]$Id, [hashtable]$Data, [string]$Computer = 'TC-DC01.corp.techcorp.example', [string]$UserData = '') {
            $d = ($Data.GetEnumerator() | ForEach-Object { "<Data Name='$($_.Key)'>$($_.Value)</Data>" }) -join ''
            $body = if ($UserData) { "<UserData>$UserData</UserData>" } else { "<EventData>$d</EventData>" }
            "<Event xmlns='$ns'><System><EventID Qualifiers='0'>$Id</EventID><TimeCreated SystemTime='2027-03-10T20:41:07.000Z'/><Computer>$Computer</Computer></System>$body</Event>"
        }
    }
    It 'reads a failed logon and prefers the specific SubStatus' {
        $e = ConvertFrom-TcWinEvent -Xml (New-EventXml 4625 @{ TargetUserName = 'hitch.dreyse'; Status = '0xc000006d'; SubStatus = '0xc000006a'; IpAddress = '::ffff:10.10.20.61'; LogonType = '3'; WorkstationName = 'TC-LT-005' })
        $e.Id | Should -Be 4625
        $e.Computer | Should -Be 'TC-DC01'
        $e.Account | Should -Be 'hitch.dreyse'
        $e.Status | Should -Be '0xc000006a'
        $e.SourceIp | Should -Be '10.10.20.61'
        $e.TimeCreated | Should -Be ([datetime]::Parse('2027-03-10T20:41:07Z', [Globalization.CultureInfo]::InvariantCulture).ToLocalTime())
    }
    It 'maps a group change: TargetUserName is the group' {
        $e = ConvertFrom-TcWinEvent -Xml (New-EventXml 4728 @{ TargetUserName = 'Domain Admins'; MemberName = 'CN=Bertolt Hoover,OU=Sales'; SubjectUserName = 'Administrator' })
        $e.Group | Should -Be 'Domain Admins'
        $e.Member | Should -Be 'CN=Bertolt Hoover,OU=Sales'
        $e.Account | Should -Be ''
        $e.Actor | Should -Be 'Administrator'
    }
    It 'takes the caller computer of a lockout from TargetDomainName' {
        (ConvertFrom-TcWinEvent -Xml (New-EventXml 4740 @{ TargetUserName = 'hitch.dreyse'; TargetDomainName = 'TC-LT-005' })).Workstation | Should -Be 'TC-LT-005'
    }
    It 'reads UserData events (1102 log cleared) and service installs' {
        (ConvertFrom-TcWinEvent -Xml (New-EventXml 1102 @{} -UserData "<LogFileCleared xmlns='x'><SubjectUserName>Administrator</SubjectUserName></LogFileCleared>")).Actor | Should -Be 'Administrator'
        (ConvertFrom-TcWinEvent -Xml (New-EventXml 7045 @{ ServiceName = 'PSEXESVC'; ImagePath = '%SystemRoot%\PSEXESVC.exe'; AccountName = 'LocalSystem' })).Detail | Should -Be 'PSEXESVC %SystemRoot%\PSEXESVC.exe'
    }
    It 'turns "-" placeholders into empty values' {
        (ConvertFrom-TcWinEvent -Xml (New-EventXml 4625 @{ TargetUserName = 'x'; IpAddress = '-' })).SourceIp | Should -Be ''
    }
}

Describe 'Get-TcSecurityFinding' {
    BeforeAll {
        $sample = @(Import-Csv (Join-Path $Root '08-cybersecurity/security-logs/samples/security-events-2027-w10.csv'))
        function New-Ev([string]$Time, [int]$Id, [hashtable]$p = @{}) {
            $o = [ordered]@{ TimeCreated = $Time; Id = $Id; Computer = 'TC-DC01'; Account = ''; Group = ''; Member = ''; Actor = ''; SourceIp = ''; Workstation = ''; LogonType = ''; Status = ''; Detail = '' }
            foreach ($k in $p.Keys) { $o[$k] = $p[$k] }
            [pscustomobject]$o
        }
    }
    It 'finds the 14 planted findings in the training sample' {
        $f = @(Get-TcSecurityFinding -SecurityEvent $sample)
        $f.Count | Should -Be 14
        @($f | Where-Object Status -eq 'FAIL').Rule | Sort-Object | Should -Be @('AuditLogCleared', 'MalwareDetected', 'MalwareDetected', 'PasswordSpray', 'PrivilegedGroupAdd')
        ($f | Where-Object Rule -eq 'PasswordSpray').Source | Should -Be '10.10.20.83'
        ($f | Where-Object Rule -eq 'PasswordSpray').Count | Should -Be 20
        ($f | Where-Object Rule -eq 'BruteForce').Target | Should -Be 'hitch.dreyse'
        ($f | Where-Object Rule -eq 'AccountLockout').Source | Should -Be 'TC-LT-005'
    }
    It 'does not report the routine Monday events (logons, one typo, a non-privileged group change)' {
        $monday = @($sample | Where-Object { $_.TimeCreated -like '2027-03-08*' -and $_.Id -ne '4720' })
        @(Get-TcSecurityFinding -SecurityEvent $monday).Count | Should -Be 0
    }
    It 'respects the spray threshold' {
        @(Get-TcSecurityFinding -SecurityEvent $sample -SprayAccounts 21 | Where-Object Rule -eq 'PasswordSpray').Count | Should -Be 0
    }
    It 'does not call slow failures spread over hours a spray' {
        $ev = @(0..9 | ForEach-Object { New-Ev ('2027-03-10T{0:D2}:00:00' -f (8 + $_)) 4771 @{ Account = "user$_"; SourceIp = '10.10.20.90'; Status = '0x18' } })
        @(Get-TcSecurityFinding -SecurityEvent $ev | Where-Object Rule -eq 'PasswordSpray').Count | Should -Be 0
        @(Get-TcSecurityFinding -SecurityEvent $ev -WindowMinutes 600 | Where-Object Rule -eq 'PasswordSpray').Count | Should -Be 1
    }
    It 'needs -BruteForceAttempts failures for one account' {
        $ev = @(1..9 | ForEach-Object { New-Ev ('2027-03-10T09:{0:D2}:00' -f $_) 4776 @{ Account = 'nile.dok'; Workstation = 'TC-LT-004'; Status = '0xc000006a' } })
        @(Get-TcSecurityFinding -SecurityEvent $ev | Where-Object Rule -eq 'BruteForce').Count | Should -Be 0
        @(Get-TcSecurityFinding -SecurityEvent $ev -BruteForceAttempts 9 | Where-Object Rule -eq 'BruteForce').Source | Should -Be 'TC-LT-004'
    }
    It 'ignores successful 4776 / 4771 events' {
        $ev = @(1..12 | ForEach-Object { New-Ev ('2027-03-10T09:{0:D2}:00' -f $_) 4776 @{ Account = "u$_"; Workstation = 'TC-LT-004'; Status = '0x0' } })
        @(Get-TcSecurityFinding -SecurityEvent $ev).Count | Should -Be 0
    }
    It 'raises a tiering violation only for adm- on a workstation' {
        $ev = @(
            New-Ev '2027-03-10T10:00:00' 4624 @{ Computer = 'TC-LT-020'; Account = 'adm-eren.yeager'; LogonType = '2' }
            New-Ev '2027-03-10T10:05:00' 4624 @{ Computer = 'TC-LT-020'; Account = 'wadm-eren.yeager'; LogonType = '2' }
            New-Ev '2027-03-10T10:10:00' 4624 @{ Computer = 'TC-DC01'; Account = 'adm-eren.yeager'; LogonType = '10' }
        )
        $f = @(Get-TcSecurityFinding -SecurityEvent $ev)
        $f.Rule | Should -Be @('TieringViolation')
        $f[0].Status | Should -Be 'FAIL'
    }
    It 'reports admin logons outside Mon-Fri 07:00-20:00' -ForEach @(
        @{ T = '2027-03-10T21:30:00'; N = 1 }, @{ T = '2027-03-10T06:59:00'; N = 1 }, @{ T = '2027-03-13T11:00:00'; N = 1 }
        @{ T = '2027-03-10T07:00:00'; N = 0 }, @{ T = '2027-03-10T19:59:00'; N = 0 }
    ) {
        $f = @(Get-TcSecurityFinding -SecurityEvent @(New-Ev $T 4624 @{ Account = 'adm-eren.yeager'; LogonType = '10' }))
        @($f | Where-Object Rule -eq 'AdminOutsideHours').Count | Should -Be $N
    }
    It 'treats group names case-insensitively and only privileged groups' {
        $ev = @(
            New-Ev '2027-03-10T10:00:00' 4732 @{ Group = 'administrators'; Member = 'x'; Actor = 'adm-eren.yeager' }
            New-Ev '2027-03-10T10:01:00' 4728 @{ Group = 'GG_Sales_Users'; Member = 'y'; Actor = 'adm-eren.yeager' }
            New-Ev '2027-03-10T10:02:00' 4729 @{ Group = 'Domain Admins'; Member = 'z'; Actor = 'adm-eren.yeager' }
        )
        @(Get-TcSecurityFinding -SecurityEvent $ev).Rule | Should -Be @('PrivilegedGroupAdd', 'PrivilegedGroupRemove')
    }
    It 'reports Defender detections, disabled protection and ASR blocks' {
        $ev = @(
            New-Ev '2027-03-10T10:00:00' 5001 @{ Computer = 'TC-LT-009' }
            New-Ev '2027-03-10T10:01:00' 1121 @{ Computer = 'TC-LT-004'; Detail = '92e97fa1 x.xlsm' }
        )
        @(Get-TcSecurityFinding -SecurityEvent $ev).Rule | Should -Be @('ProtectionDisabled', 'AsrBlock')
    }
    It 'returns nothing for no events' {
        @(Get-TcSecurityFinding -SecurityEvent @()).Count | Should -Be 0
    }
}

Describe 'Test-TcBaselineSetting' {
    BeforeAll {
        function New-Row([string]$Op, [string]$Expected, [string]$Severity = 'High', [string]$AbsentOk = 'No') {
            [pscustomobject]@{ CheckID = 'HB-99'; Setting = 'Test'; Operator = $Op; Expected = $Expected; Severity = $Severity; AbsentOk = $AbsentOk }
        }
    }
    It '<Op> <Expected> vs <Value> -> <Status>' -ForEach @(
        @{ Op = 'eq'; Expected = '1'; Value = 1; Present = $true; Severity = 'High'; AbsentOk = 'No'; Status = 'PASS' }
        @{ Op = 'eq'; Expected = '1'; Value = 0; Present = $true; Severity = 'High'; AbsentOk = 'No'; Status = 'FAIL' }
        @{ Op = 'eq'; Expected = '1'; Value = 0; Present = $true; Severity = 'Medium'; AbsentOk = 'No'; Status = 'WARN' }
        @{ Op = 'eq'; Expected = '4'; Value = $null; Present = $false; Severity = 'High'; AbsentOk = 'Yes'; Status = 'PASS' }
        @{ Op = 'eq'; Expected = '4'; Value = $null; Present = $false; Severity = 'High'; AbsentOk = 'No'; Status = 'FAIL' }
        @{ Op = 'le'; Expected = '600'; Value = 300; Present = $true; Severity = 'Medium'; AbsentOk = 'No'; Status = 'PASS' }
        @{ Op = 'le'; Expected = '600'; Value = 900; Present = $true; Severity = 'Medium'; AbsentOk = 'No'; Status = 'WARN' }
        @{ Op = 'ge'; Expected = '1'; Value = 2; Present = $true; Severity = 'High'; AbsentOk = 'No'; Status = 'PASS' }
        @{ Op = 'eq'; Expected = 'True'; Value = 'true'; Present = $true; Severity = 'High'; AbsentOk = 'No'; Status = 'PASS' }
        @{ Op = 'eq'; Expected = 'Disabled'; Value = 'Manual'; Present = $true; Severity = 'High'; AbsentOk = 'No'; Status = 'FAIL' }
        @{ Op = 'le'; Expected = '1'; Value = 'abc'; Present = $true; Severity = 'Medium'; AbsentOk = 'No'; Status = 'WARN' }
    ) {
        (Test-TcBaselineSetting -Setting (New-Row $Op $Expected $Severity $AbsentOk) -Present $Present -Value $Value).Status | Should -Be $Status
    }
    It 'throws on an unknown operator' {
        { Test-TcBaselineSetting -Setting (New-Row 'like' '1') -Present $true -Value 1 } | Should -Throw '*Unknown operator*'
    }
}

Describe 'ConvertTo-TcAsrCheck' {
    It 'turns asr-rules.csv into one Asr check per rule with Defender action numbers' {
        $rules = @(Import-Csv (Join-Path $Root '08-cybersecurity/endpoint-protection/asr-rules.csv'))
        $checks = @($rules | ConvertTo-TcAsrCheck)
        $checks.Count | Should -Be $rules.Count
        $lsass = $checks | Where-Object Name -eq '9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2'
        $lsass.CheckID | Should -Be 'ASR-9E6C4E1F'
        $lsass.Expected | Should -Be '1'
        $lsass.Severity | Should -Be 'High'
        ($checks | Where-Object Name -eq '01443614-cd74-433a-b99e-2ecdc07bfc25').Expected | Should -Be '2'
        @($checks.CheckID | Sort-Object -Unique).Count | Should -Be $checks.Count
    }
}

Describe 'Compare-TcPrivilegedMembership' {
    BeforeAll {
        $approved = @(
            [pscustomobject]@{ Directory = 'AD'; Group = 'Domain Admins'; ApprovedMembers = 'Administrator;adm-eren.yeager' }
            [pscustomobject]@{ Directory = 'AD'; Group = 'Schema Admins'; ApprovedMembers = '' }
            [pscustomobject]@{ Directory = 'AD'; Group = 'Protected Users'; ApprovedMembers = 'adm-eren.yeager' }
        )
    }
    It 'reports unapproved members as FAIL, missing ones as WARN and exact groups as PASS' {
        $actual = @(
            [pscustomobject]@{ Directory = 'AD'; Group = 'Domain Admins'; Member = 'administrator' }
            [pscustomobject]@{ Directory = 'AD'; Group = 'Domain Admins'; Member = 'ADM-eren.yeager' }
            [pscustomobject]@{ Directory = 'AD'; Group = 'Domain Admins'; Member = 'bertolt.hoover' }
            [pscustomobject]@{ Directory = 'AD'; Group = 'GG_Sales_Users'; Member = 'connie.springer' }
        )
        $r = @(Compare-TcPrivilegedMembership -Approved $approved -Actual $actual)
        ($r | Where-Object Status -eq 'FAIL').Detail | Should -Be 'unapproved member bertolt.hoover'
        ($r | Where-Object Status -eq 'WARN').Target | Should -Be 'AD: Protected Users'
        ($r | Where-Object Target -eq 'AD: Schema Admins').Status | Should -Be 'PASS'
        $r.Count | Should -Be 3
    }
}
