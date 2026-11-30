#Requires -Version 5.1
<#
    TechCorp.Security - shared logic for the Milestone 9 security scripts.

    The same rule as TechCorp.Admin: the functions take objects in and give
    objects out (no Active Directory, mailbox, event log or registry access
    here), so every detection rule and every phishing indicator is unit
    tested with Pester. The scripts in 07-powershell/security/ do the I/O.

    Windows PowerShell 5.1 and PowerShell 7, ASCII only, no credentials.
#>

Set-StrictMode -Version 3.0

function New-TcsResult {
    # Same shape as TechCorp.Admin's New-TcResult, kept private so this module has no dependency.
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object only')]
    [CmdletBinding()]
    param([string]$Check, [string]$Target, [string]$Status, [string]$Detail = '')
    [pscustomobject]@{ Check = $Check; Target = $Target; Status = $Status; Detail = $Detail }
}

# ================================================================== e-mail parsing

function ConvertFrom-TcEncodedWord {
    <#
    .SYNOPSIS
        Decodes RFC 2047 encoded words in a header (=?utf-8?B?...?= and =?utf-8?Q?...?=).
    .EXAMPLE
        ConvertFrom-TcEncodedWord '=?utf-8?Q?Your_password_expires?='
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowEmptyString()][AllowNull()][string]$Text)

    if (-not $Text) { return '' }
    # whitespace between two encoded words is not part of the text (RFC 2047 6.2)
    $Text = [regex]::Replace($Text, '(\?=)\s+(=\?)', '$1$2')
    return [regex]::Replace($Text, '=\?([^?]+)\?([BbQq])\?([^?]*)\?=', {
            param($m)
            $charset = $m.Groups[1].Value
            try { $encoding = [Text.Encoding]::GetEncoding($charset) } catch { $encoding = [Text.Encoding]::UTF8 }
            $payload = $m.Groups[3].Value
            if ($m.Groups[2].Value -in 'B', 'b') {
                try { return $encoding.GetString([Convert]::FromBase64String($payload)) } catch { return $m.Value }
            }
            $bytes = ConvertFrom-TcQuotedPrintable -Text ($payload -replace '_', ' ') -AsBytes
            return $encoding.GetString($bytes)
        })
}

function ConvertFrom-TcQuotedPrintable {
    <#
    .SYNOPSIS
        Decodes quoted-printable text (soft line breaks and =XX bytes), as UTF-8 by default.
    .EXAMPLE
        ConvertFrom-TcQuotedPrintable 'href=3D"https://x.example"'
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()][string]$Text,
        [string]$Charset = 'utf-8',
        [switch]$AsBytes
    )
    $Text = [regex]::Replace($Text, "=\r?\n", '')
    $bytes = New-Object System.Collections.Generic.List[byte]
    $i = 0
    while ($i -lt $Text.Length) {
        $c = $Text[$i]
        if ($c -eq '=' -and $i + 2 -lt $Text.Length -and $Text.Substring($i + 1, 2) -match '^[0-9A-Fa-f]{2}$') {
            $bytes.Add([Convert]::ToByte($Text.Substring($i + 1, 2), 16)); $i += 3; continue
        }
        foreach ($b in [Text.Encoding]::UTF8.GetBytes([string]$c)) { $bytes.Add($b) }
        $i++
    }
    if ($AsBytes) { return , $bytes.ToArray() }
    try { $encoding = [Text.Encoding]::GetEncoding($Charset) } catch { $encoding = [Text.Encoding]::UTF8 }
    return $encoding.GetString($bytes.ToArray())
}

function ConvertFrom-TcMailHeader {
    <#
    .SYNOPSIS
        Parses an RFC 5322 header block into Name/Value pairs, in order, with folded lines joined.
    .EXAMPLE
        ConvertFrom-TcMailHeader "Subject: hello`nFrom: a@b.example"
    #>
    [CmdletBinding()]
    param([AllowEmptyString()][string]$HeaderText)

    $headers = New-Object System.Collections.Generic.List[object]
    foreach ($line in ($HeaderText -split "\r?\n")) {
        if ($line -match '^[ \t]' -and $headers.Count -gt 0) {
            $headers[$headers.Count - 1].Value += ' ' + $line.Trim()
        }
        elseif ($line -match '^([!-9;-~]+):\s?(.*)$') {
            $headers.Add([pscustomobject]@{ Name = $Matches[1]; Value = $Matches[2].Trim() })
        }
    }
    return $headers.ToArray()
}

function Get-TcHeaderValue {
    # First (topmost) value of a header, or '' - private helper.
    param([object[]]$Headers, [string]$Name, [switch]$All)
    $values = @($Headers | Where-Object { $_.Name -eq $Name } | ForEach-Object { $_.Value })
    if ($All) { return , $values }
    if ($values.Count -gt 0) { return [string]$values[0] }
    return ''
}

function Get-TcHeaderParameter {
    # 'multipart/mixed; boundary="x"; charset=utf-8' -> @{ Value = 'multipart/mixed'; boundary = 'x'; ... }
    param([AllowEmptyString()][string]$Value)
    $result = @{ Value = (($Value -split ';')[0]).Trim().ToLowerInvariant() }
    foreach ($m in [regex]::Matches($Value, '(?i);\s*([\w-]+)\*?\s*=\s*(?:"([^"]*)"|([^;\s]+))')) {
        $v = if ($m.Groups[2].Success) { $m.Groups[2].Value } else { $m.Groups[3].Value }
        $result[$m.Groups[1].Value.ToLowerInvariant()] = $v
    }
    return $result
}

function ConvertFrom-TcAddress {
    <#
    .SYNOPSIS
        Splits '"Display Name" <user@domain>' into DisplayName, Address and Domain.
    .EXAMPLE
        ConvertFrom-TcAddress '"Erwin Smith" <erwin.smith.ceo@freemail.example>'
    #>
    [CmdletBinding()]
    param([AllowEmptyString()][AllowNull()][string]$Value)
    $text = ConvertFrom-TcEncodedWord $Value
    $address = ''
    $display = ''
    if ($text -match '<([^<>\s]+@[^<>\s]+)>') {
        $address = $Matches[1]
        $display = ($text -replace '<[^<>]*>', '').Trim().Trim('"').Trim()
    }
    elseif ($text -match '([^\s<>"]+@[^\s<>"]+)') { $address = $Matches[1] }
    $address = $address.Trim().ToLowerInvariant()
    $domain = if ($address -match '@(.+)$') { $Matches[1] } else { '' }
    [pscustomobject]@{ DisplayName = $display; Address = $address; Domain = $domain }
}

function Split-TcMimeEntity {
    # Recursively walks a MIME entity; adds text, html and attachments to $Acc - private helper.
    param([object[]]$Headers, [string]$Body, [hashtable]$Acc, [int]$Depth = 0)

    $ct = Get-TcHeaderParameter (Get-TcHeaderValue $Headers 'Content-Type')
    if (-not $ct.Value) { $ct.Value = 'text/plain' }
    $cd = Get-TcHeaderParameter (Get-TcHeaderValue $Headers 'Content-Disposition')
    $cte = (Get-TcHeaderValue $Headers 'Content-Transfer-Encoding').Trim().ToLowerInvariant()

    if ($ct.Value -like 'multipart/*' -and $ct.ContainsKey('boundary') -and $Depth -lt 10) {
        $delimiter = '--' + $ct['boundary']
        $parts = $Body -split ('(?m)^' + [regex]::Escape($delimiter) + '(?:--)?[ \t]*\r?$')
        # parts[0] = preamble, last = epilogue after the closing delimiter
        for ($i = 1; $i -lt $parts.Count - 1; $i++) {
            $part = $parts[$i] -replace '^\r?\n', ''
            $split = [regex]::Match($part, '\r?\n\r?\n')
            if ($split.Success) { $ph = $part.Substring(0, $split.Index); $pb = $part.Substring($split.Index + $split.Length) }
            else { $ph = $part; $pb = '' }
            Split-TcMimeEntity -Headers (ConvertFrom-TcMailHeader $ph) -Body $pb -Acc $Acc -Depth ($Depth + 1)
        }
        return
    }

    $charset = if ($ct.ContainsKey('charset')) { $ct['charset'] } else { 'utf-8' }
    [byte[]]$bytes = switch ($cte) {
        'base64' { try { [Convert]::FromBase64String(($Body -replace '\s', '')) } catch { [Text.Encoding]::UTF8.GetBytes($Body) } }
        'quoted-printable' { ConvertFrom-TcQuotedPrintable -Text $Body -AsBytes }
        default { [Text.Encoding]::UTF8.GetBytes($Body) }
    }
    $name = ''
    if ($cd.ContainsKey('filename')) { $name = $cd['filename'] } elseif ($ct.ContainsKey('name')) { $name = $ct['name'] }
    $name = ConvertFrom-TcEncodedWord $name

    if ($name -or $cd.Value -eq 'attachment') {
        $Acc.Attachments.Add([pscustomobject]@{ Name = $name; ContentType = $ct.Value; Size = $bytes.Length })
        return
    }
    try { $encoding = [Text.Encoding]::GetEncoding($charset) } catch { $encoding = [Text.Encoding]::UTF8 }
    $text = $encoding.GetString($bytes)
    if ($ct.Value -eq 'text/html') { [void]$Acc.Html.AppendLine($text) }
    elseif ($ct.Value -like 'text/*') { [void]$Acc.Text.AppendLine($text) }
}

function Get-TcEmailUrl {
    <#
    .SYNOPSIS
        Extracts links from a message: href + visible text from HTML anchors, bare URLs from plain text.
    .DESCRIPTION
        Returns Url, Host and DisplayText (anchor text for HTML links, '' for plain-text URLs),
        de-duplicated by Url + DisplayText.
    .EXAMPLE
        Get-TcEmailUrl -Html '<a href="https://evil.example">https://bank.example</a>'
    #>
    [CmdletBinding()]
    param([AllowEmptyString()][string]$Text = '', [AllowEmptyString()][string]$Html = '')

    $found = New-Object System.Collections.Generic.List[object]
    $seen = @{}
    $add = {
        param($url, $display)
        $url = $url.Trim().TrimEnd('.', ',', ';')
        $key = "$url|$display"
        if ($seen.ContainsKey($key)) { return }
        $seen[$key] = $true
        $uri = $null
        $hostName = if ([uri]::TryCreate($url, [UriKind]::Absolute, [ref]$uri)) { $uri.Host.ToLowerInvariant() } else { '' }
        $found.Add([pscustomobject]@{ Url = $url; Host = $hostName; DisplayText = $display })
    }
    foreach ($m in [regex]::Matches($Html, '(?is)<a\b[^>]*?\bhref\s*=\s*["'']?([^"''\s>]+)["'']?[^>]*>(.*?)</a>')) {
        $href = [System.Net.WebUtility]::HtmlDecode($m.Groups[1].Value)
        if ($href -notmatch '^(?i)https?://') { continue }
        $display = [System.Net.WebUtility]::HtmlDecode(($m.Groups[2].Value -replace '<[^>]+>', '')).Trim()
        & $add $href $display
    }
    foreach ($m in [regex]::Matches($Text, '(?i)\bhttps?://[^\s<>"''\)\]]+')) { & $add $m.Value '' }
    return $found.ToArray()
}

function ConvertFrom-TcEmail {
    <#
    .SYNOPSIS
        Parses a raw RFC 5322 / MIME message (.eml) into the fields a phishing
        investigation needs.
    .DESCRIPTION
        Returns: Headers (all, in order), Subject, Date, MessageId, From/ReplyTo/ReturnPath
        (DisplayName, Address, Domain), To, Received (top = newest), Spf / Dkim / Dmarc / CompAuth
        and SenderIp from the TOPMOST Authentication-Results header (the one our own
        mail gateway added - lower ones can be forged by the sender), TextBody, HtmlBody,
        Attachments (Name, ContentType, Size) and Urls.
    .EXAMPLE
        ConvertFrom-TcEmail -Raw (Get-Content .\message.eml -Raw)
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Raw)

    $Raw = $Raw -replace "`r`n", "`n"
    $split = $Raw.IndexOf("`n`n")
    if ($split -lt 0) { $headerText = $Raw; $body = '' } else { $headerText = $Raw.Substring(0, $split); $body = $Raw.Substring($split + 2) }
    $headers = @(ConvertFrom-TcMailHeader $headerText)

    $acc = @{
        Text        = New-Object System.Text.StringBuilder
        Html        = New-Object System.Text.StringBuilder
        Attachments = New-Object System.Collections.Generic.List[object]
    }
    Split-TcMimeEntity -Headers $headers -Body $body -Acc $acc

    $auth = Get-TcHeaderValue $headers 'Authentication-Results'
    $result = @{}
    foreach ($method in 'spf', 'dkim', 'dmarc', 'compauth') {
        $result[$method] = if ($auth -match "(?i)\b$method=(\w+)") { $Matches[1].ToLowerInvariant() } else { 'none' }
    }
    $senderIp = ''
    if ($auth -match '(?i)sender IP is ([0-9a-f:.]+)') { $senderIp = $Matches[1] }
    else {
        foreach ($r in (Get-TcHeaderValue $headers 'Received' -All)) {
            if ($r -match '^\s*from\s.*?[\[(]((?:\d{1,3}\.){3}\d{1,3})[\])]' -and -not (Test-TcPrivateIp $Matches[1])) { $senderIp = $Matches[1]; break }
        }
    }

    $text = $acc.Text.ToString()
    $html = $acc.Html.ToString()
    [pscustomobject]@{
        Headers     = @($headers)
        Subject     = ConvertFrom-TcEncodedWord (Get-TcHeaderValue $headers 'Subject')
        Date        = Get-TcHeaderValue $headers 'Date'
        MessageId   = Get-TcHeaderValue $headers 'Message-ID'
        From        = ConvertFrom-TcAddress (Get-TcHeaderValue $headers 'From')
        ReplyTo     = ConvertFrom-TcAddress (Get-TcHeaderValue $headers 'Reply-To')
        ReturnPath  = ConvertFrom-TcAddress (Get-TcHeaderValue $headers 'Return-Path')
        To          = ConvertFrom-TcEncodedWord (Get-TcHeaderValue $headers 'To')
        Received    = Get-TcHeaderValue $headers 'Received' -All
        Spf         = $result['spf']
        Dkim        = $result['dkim']
        Dmarc       = $result['dmarc']
        CompAuth    = $result['compauth']
        SenderIp    = $senderIp
        TextBody    = $text
        HtmlBody    = $html
        Attachments = $acc.Attachments.ToArray()
        Urls        = @(Get-TcEmailUrl -Text $text -Html $html)
    }
}

# ================================================================== phishing indicators

function Test-TcPrivateIp {
    <#
    .SYNOPSIS
        True for RFC 1918, loopback, link-local and CGNAT IPv4 addresses.
    .EXAMPLE
        Test-TcPrivateIp 10.10.20.83
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$IpAddress)
    $ip = $null
    if (-not [System.Net.IPAddress]::TryParse($IpAddress, [ref]$ip)) { return $false }
    if ($ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $ip.IsIPv6LinkLocal -or $ip.IsIPv6SiteLocal -or [System.Net.IPAddress]::IsLoopback($ip) }
    $b = $ip.GetAddressBytes()
    return ($b[0] -eq 10) -or ($b[0] -eq 127) -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or
        ($b[0] -eq 192 -and $b[1] -eq 168) -or ($b[0] -eq 169 -and $b[1] -eq 254) -or ($b[0] -eq 100 -and $b[1] -ge 64 -and $b[1] -le 127)
}

function Get-TcEditDistance {
    <#
    .SYNOPSIS
        Levenshtein distance between two strings (case-insensitive).
    .EXAMPLE
        Get-TcEditDistance techcorp techc0rp   # 1
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$First, [Parameter(Mandatory)][AllowEmptyString()][string]$Second)
    $a = $First.ToLowerInvariant(); $b = $Second.ToLowerInvariant()
    if ($a.Length -eq 0) { return $b.Length }
    if ($b.Length -eq 0) { return $a.Length }
    $prev = 0..$b.Length
    for ($i = 1; $i -le $a.Length; $i++) {
        $cur = @($i) + (@(0) * $b.Length)
        for ($j = 1; $j -le $b.Length; $j++) {
            $cost = if ($a[$i - 1] -eq $b[$j - 1]) { 0 } else { 1 }
            $cur[$j] = [math]::Min([math]::Min($prev[$j] + 1, $cur[$j - 1] + 1), $prev[$j - 1] + $cost)
        }
        $prev = $cur
    }
    return [int]$prev[$b.Length]
}

function Get-TcRegistrableDomain {
    <#
    .SYNOPSIS
        Last two labels of a host name (mail.techc0rp.example -> techc0rp.example).
    .DESCRIPTION
        Deliberately simple: good for .example / .com / .gr style names. Two-level public
        suffixes such as co.uk would need the Public Suffix List - not needed at TechCorp.
    .EXAMPLE
        Get-TcRegistrableDomain login.micros0ftonline.example
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowEmptyString()][string]$HostName)
    $labels = @($HostName.ToLowerInvariant().Trim('.').Split('.') | Where-Object { $_ })
    if ($labels.Count -le 2) { return ($labels -join '.') }
    return ($labels[-2..-1] -join '.')
}

function Test-TcLookalikeDomain {
    <#
    .SYNOPSIS
        Is a domain a lookalike of a protected domain (ours or a brand we use)?
    .DESCRIPTION
        Compares the first label of the registrable domains:
          - edit distance 1-2 (techc0rp vs techcorp, micros0ftonline vs microsoftonline)
          - equal after folding homoglyphs (0->o, 1->l, rn->m, vv->w)
          - our own name inside a different domain (techcorp-support.example) - only for
            -OwnDomain, because brand words like "office" appear in honest domains.
        The protected domain itself and its subdomains are never lookalikes.
        Returns $null or the protected domain it imitates.
    .EXAMPLE
        Test-TcLookalikeDomain -Domain techc0rp.example -OwnDomain techcorp.example
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()][string]$Domain,
        [string[]]$OwnDomain = @(),
        [string[]]$BrandDomain = @()
    )
    if (-not $Domain) { return $null }
    $d = Get-TcRegistrableDomain $Domain
    $fold = { param($s) (($s -replace 'rn', 'm' -replace 'vv', 'w') -replace '0', 'o' -replace '1', 'l' -replace '-', '') }
    foreach ($p in @($OwnDomain) + @($BrandDomain)) {
        if (-not $p) { continue }
        $pd = Get-TcRegistrableDomain $p
        if ($d -eq $pd) { return $null }
    }
    foreach ($p in @($OwnDomain | Where-Object { $_ }) + @($BrandDomain | Where-Object { $_ })) {
        $pd = Get-TcRegistrableDomain $p
        $label = $d.Split('.')[0]; $plabel = $pd.Split('.')[0]
        $distance = Get-TcEditDistance $label $plabel
        if ($distance -ge 1 -and $distance -le 2 -and $plabel.Length -ge 5) { return $pd }
        if ((& $fold $label) -eq (& $fold $plabel)) { return $pd }
        if ($p -in $OwnDomain -and $label.Contains($plabel)) { return $pd }
    }
    return $null
}

function ConvertTo-TcDefanged {
    <#
    .SYNOPSIS
        Makes a URL, domain, address or IP safe to paste into a ticket: hxxps://evil[.]example.
    .EXAMPLE
        ConvertTo-TcDefanged 'https://login.micros0ftonline.example/x'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowEmptyString()][string]$Value)
    return (($Value -replace '(?i)^http', 'hxxp') -replace '\.', '[.]' -replace '@', '[@]')
}

function Get-TcPhishingIndicator {
    <#
    .SYNOPSIS
        Scores a parsed message (ConvertFrom-TcEmail) against TechCorp's phishing indicators.
    .DESCRIPTION
        Each indicator has a weight; the verdict is made by Get-TcPhishingVerdict.

          DmarcFail 3 | SpfFail 2 | DkimFail 1          (topmost Authentication-Results)
          LookalikeSender 3     From domain imitates techcorp.example or a brand we use
          DisplayNameImpersonation 3   display name = a TechCorp employee, address external
          ReplyToMismatch 2     replies go to a different domain than From
          ReturnPathMismatch 1  envelope sender domain differs from From
          LinkTextMismatch 3    the visible link text shows a different domain than the link
          LookalikeLink 3       a link host imitates us or a brand
          IpAddressLink 2       a link to a bare IP address
          RiskyAttachment 3     .htm/.html/.js/.iso/.lnk/.exe/macro documents ... (+1 double extension)
          ArchiveAttachment 1   .zip/.rar/.7z (contents unknown)
          UrgencyLanguage 1     "password expires", "urgent", "wire transfer", "gift card" ...

        Authentication passing is NOT a sign of safety: an attacker's own lookalike
        domain passes SPF, DKIM and DMARC.
    .EXAMPLE
        Get-TcPhishingIndicator -Message (ConvertFrom-TcEmail $raw) -OwnDomain techcorp.example -EmployeeName 'Erwin Smith'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Message,
        [string[]]$OwnDomain = @('techcorp.example'),
        [string[]]$BrandDomain = @('microsoft.com', 'microsoftonline.com', 'office.com', 'sharepoint.com', 'outlook.com'),
        [string[]]$EmployeeName = @()
    )

    $list = New-Object System.Collections.Generic.List[object]
    $add = { param($name, $weight, $detail) $list.Add([pscustomobject]@{ Indicator = $name; Weight = $weight; Detail = $detail }) }
    $isOwn = { param($domain) $domain -and @($OwnDomain | Where-Object { $domain -eq $_ -or $domain.EndsWith(".$_") }).Count -gt 0 }

    if ($Message.Dmarc -eq 'fail') { & $add 'DmarcFail' 3 "dmarc=fail for $($Message.From.Domain)" }
    if ($Message.Spf -in 'fail', 'softfail') { & $add 'SpfFail' 2 "spf=$($Message.Spf) from $($Message.SenderIp)" }
    if ($Message.Dkim -eq 'fail') { & $add 'DkimFail' 1 'dkim=fail - signature broken or forged' }

    $fromDomain = $Message.From.Domain
    $imitated = Test-TcLookalikeDomain -Domain $fromDomain -OwnDomain $OwnDomain -BrandDomain $BrandDomain
    if ($imitated) { & $add 'LookalikeSender' 3 "$fromDomain imitates $imitated" }

    if ($Message.From.DisplayName -and -not (& $isOwn $fromDomain)) {
        $display = ($Message.From.DisplayName -replace '\s+', ' ').Trim()
        $match = @($EmployeeName | Where-Object { $_ -and $display -eq $_ })
        if ($match.Count -gt 0) { & $add 'DisplayNameImpersonation' 3 "'$display' is a TechCorp employee, but the address is $($Message.From.Address)" }
    }

    if ($Message.ReplyTo.Domain -and $Message.ReplyTo.Domain -ne $fromDomain) {
        & $add 'ReplyToMismatch' 2 "replies go to $($Message.ReplyTo.Address), not $fromDomain"
    }
    if ($Message.ReturnPath.Domain -and $fromDomain -and (Get-TcRegistrableDomain $Message.ReturnPath.Domain) -ne (Get-TcRegistrableDomain $fromDomain)) {
        & $add 'ReturnPathMismatch' 1 "envelope sender $($Message.ReturnPath.Domain)"
    }

    $flaggedHosts = @{}
    foreach ($u in $Message.Urls) {
        if (-not $u.Host) { continue }
        if ($u.DisplayText -match '(?i)\b((?:[a-z0-9-]+\.)+[a-z]{2,})\b') {
            $shown = $Matches[1].ToLowerInvariant()
            if ($shown -ne $u.Host -and -not $u.Host.EndsWith(".$shown") -and (Get-TcRegistrableDomain $shown) -ne (Get-TcRegistrableDomain $u.Host)) {
                & $add 'LinkTextMismatch' 3 "text shows $shown, link goes to $($u.Host)"
            }
        }
        if ($u.Host -match '^\d{1,3}(\.\d{1,3}){3}$') { & $add 'IpAddressLink' 2 "link to IP address $($u.Host)" }
        if (-not $flaggedHosts.ContainsKey($u.Host)) {
            $flaggedHosts[$u.Host] = $true
            $linkImitates = Test-TcLookalikeDomain -Domain $u.Host -OwnDomain $OwnDomain -BrandDomain $BrandDomain
            if ($linkImitates) { & $add 'LookalikeLink' 3 "$($u.Host) imitates $linkImitates" }
        }
    }

    $risky = '.htm', '.html', '.shtml', '.svg', '.js', '.jse', '.vbs', '.vbe', '.wsf', '.hta', '.exe', '.scr', '.com', '.bat', '.cmd',
    '.ps1', '.lnk', '.iso', '.img', '.vhd', '.vhdx', '.one', '.docm', '.xlsm', '.pptm', '.jar', '.msi'
    $archives = '.zip', '.rar', '.7z', '.gz'
    foreach ($a in $Message.Attachments) {
        $ext = [IO.Path]::GetExtension($a.Name).ToLowerInvariant()
        if ($ext -in $risky) {
            & $add 'RiskyAttachment' 3 "$($a.Name) ($($a.ContentType))"
            if ([IO.Path]::GetFileNameWithoutExtension($a.Name) -match '\.(pdf|docx?|xlsx?|jpg|png|txt)$') { & $add 'DoubleExtension' 1 "$($a.Name) hides its real type" }
        }
        elseif ($ext -in $archives) { & $add 'ArchiveAttachment' 1 "$($a.Name) - contents not inspected" }
    }

    $words = 'password expires', 'password will expire', 'verify your account', 'account will be suspended', 'urgent', 'immediately',
    'wire transfer', 'bank transfer', 'gift card', 'confidential', 'action required', 'unusual sign-in', 'payment details'
    $haystack = ('{0} {1} {2}' -f $Message.Subject, $Message.TextBody, ($Message.HtmlBody -replace '<[^>]+>', ' ')).ToLowerInvariant()
    $hits = @($words | Where-Object { $haystack.Contains($_) })
    if ($hits.Count -gt 0) { & $add 'UrgencyLanguage' 1 ($hits -join ', ') }

    return $list.ToArray()
}

function Get-TcPhishingVerdict {
    <#
    .SYNOPSIS
        Turns indicators into a score and a verdict: >= 5 Phishing (FAIL), 2-4 Suspicious (WARN), 0-1 NoIndicators (PASS).
    .DESCRIPTION
        A triage aid, not a decision: a person still reads every reported message
        (phishing-response.md step 3). NoIndicators means "nothing automatic found".
    .EXAMPLE
        Get-TcPhishingVerdict -Indicator $indicators
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Indicator)
    $score = 0
    foreach ($i in $Indicator) { $score += [int]$i.Weight }
    $verdict, $status = if ($score -ge 5) { 'Phishing', 'FAIL' } elseif ($score -ge 2) { 'Suspicious', 'WARN' } else { 'NoIndicators', 'PASS' }
    [pscustomobject]@{ Score = $score; Verdict = $verdict; Status = $status }
}

# ================================================================== mailbox rules (compromised account)

function Get-TcSuspiciousInboxRule {
    <#
    .SYNOPSIS
        Flags the inbox rules attackers create after taking over a mailbox.
    .DESCRIPTION
        Input: objects shaped like Get-InboxRule output (Name, Enabled, ForwardTo,
        ForwardAsAttachmentTo, RedirectTo, DeleteMessage, MoveToFolder, SubjectOrBodyContainsWords).
        Reasons: forwards/redirects outside -OwnDomain; deletes messages; moves to
        RSS Feeds / RSS Subscriptions / Conversation History / Archive (folders nobody reads);
        filters on payment / password / invoice words; meaningless names ('.', '..', '-').
        Returns each flagged rule with a Reasons column.
    .EXAMPLE
        Get-InboxRule -Mailbox sasha.blouse | ForEach-Object { $_ } | Get-TcSuspiciousInboxRule
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)][AllowEmptyCollection()][object[]]$Rule,
        [string[]]$OwnDomain = @('techcorp.example')
    )
    begin { $out = New-Object System.Collections.Generic.List[object] }
    process {
        foreach ($r in $Rule) {
            $reasons = New-Object System.Collections.Generic.List[string]
            $get = { param($n) if ($r.PSObject.Properties[$n]) { $r.$n } else { $null } }
            foreach ($prop in 'ForwardTo', 'ForwardAsAttachmentTo', 'RedirectTo') {
                foreach ($target in @(& $get $prop)) {
                    if (-not $target) { continue }
                    if ([string]$target -match '\[EX:') { continue }   # internal recipient (Exchange legacy DN)
                    $addr = ([string]$target) -replace '^.*?([^\s"<>\[\]:]+@[^\s"<>\[\]]+).*$', '$1'
                    $domain = if ($addr -match '@(.+)$') { $Matches[1].ToLowerInvariant().TrimEnd(']') } else { '' }
                    $internal = $domain -and @($OwnDomain | Where-Object { $domain -eq $_ -or $domain.EndsWith(".$_") }).Count -gt 0
                    if (-not $domain -or -not $internal) { $reasons.Add("$prop external ($addr)") }
                }
            }
            if ((& $get 'DeleteMessage') -eq $true) { $reasons.Add('deletes messages') }
            $folder = [string](& $get 'MoveToFolder')
            if ($folder -match '(?i)RSS|Conversation History|Archive') { $reasons.Add("hides mail in '$folder'") }
            $words = @(& $get 'SubjectOrBodyContainsWords') -join ' '
            if ($words -match '(?i)invoice|payment|password|bank|wire|transfer|IBAN|phish|hacked|security') { $reasons.Add("filters on '$words'") }
            if (([string]$r.Name).Trim() -match '^[\W_]{0,3}$') { $reasons.Add("meaningless name '$($r.Name)'") }
            if ($reasons.Count -gt 0) {
                $out.Add([pscustomobject]@{ Name = $r.Name; Identity = (& $get 'Identity'); Enabled = (& $get 'Enabled'); Reasons = ($reasons -join '; ') })
            }
        }
    }
    end { return $out.ToArray() }
}

# ================================================================== security events

function ConvertFrom-TcWinEvent {
    <#
    .SYNOPSIS
        Flattens one Windows event (its XML) into the columns the detection rules use.
    .DESCRIPTION
        Output columns (also the columns of an offline CSV export):
          TimeCreated, Id, Computer, Account, Group, Member, Actor, SourceIp,
          Workstation, LogonType, Status, Detail
        Account = the account the event is about (logon target, locked/created user);
        Group = group name for membership changes; Actor = who did it (SubjectUserName);
        Status = SubStatus when Status is the generic 0xC000006D; Detail = service name/path,
        threat name or ASR rule id.
    .EXAMPLE
        Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4625 } -MaxEvents 5 | ForEach-Object { ConvertFrom-TcWinEvent -Xml $_.ToXml() }
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Xml)

    [xml]$doc = $Xml
    $sys = $doc.Event.System
    $data = @{}
    foreach ($node in @($doc.SelectNodes("//*[local-name()='EventData']/*[local-name()='Data']"))) {
        if ($node.Attributes['Name']) { $data[$node.Attributes['Name'].Value] = $node.InnerText }
    }
    foreach ($node in @($doc.SelectNodes("//*[local-name()='UserData']/*/*"))) { $data[$node.LocalName] = $node.InnerText }
    $v = { param($n) if ($data.ContainsKey($n) -and $data[$n] -ne '-') { [string]$data[$n] } else { '' } }

    $id = [int]$doc.SelectSingleNode("//*[local-name()='System']/*[local-name()='EventID']").InnerText
    $time = [datetime]::Parse($sys.TimeCreated.SystemTime, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal).ToLocalTime()
    $o = [ordered]@{
        TimeCreated = $time; Id = $id; Computer = ([string]$sys.Computer).Split('.')[0].ToUpperInvariant()
        Account = & $v 'TargetUserName'; Group = ''; Member = ''; Actor = & $v 'SubjectUserName'
        SourceIp = (& $v 'IpAddress') -replace '^::ffff:', ''; Workstation = & $v 'WorkstationName'
        LogonType = & $v 'LogonType'; Status = & $v 'Status'; Detail = ''
    }
    $sub = & $v 'SubStatus'
    if ($sub -and $sub -ne '0x0' -and ($o.Status -eq '' -or $o.Status -ieq '0xc000006d')) { $o.Status = $sub }
    switch ($id) {
        { $_ -in 4728, 4729, 4732, 4733, 4756, 4757 } { $o.Group = $o.Account; $o.Member = & $v 'MemberName'; $o.Account = '' }
        4740 { $o.Workstation = & $v 'TargetDomainName' }          # caller computer of a lockout
        4776 { $o.Workstation = & $v 'Workstation' }
        1102 { $o.Actor = & $v 'SubjectUserName' }
        { $_ -in 7045, 4697 } { $o.Detail = ('{0} {1}' -f (& $v 'ServiceName'), ((& $v 'ImagePath') + (& $v 'ServiceFileName'))).Trim(); $o.Actor = if (& $v 'AccountName') { & $v 'AccountName' } else { $o.Actor } }
        { $_ -in 1116, 1117 } { $o.Detail = & $v 'Threat Name'; $o.Account = & $v 'Detection User' }
        { $_ -in 1121, 1122 } { $o.Detail = ('{0} {1}' -f (& $v 'ID'), (& $v 'Path')).Trim(); $o.Account = & $v 'User' }
    }
    return [pscustomobject]$o
}

function Get-TcSecurityFinding {
    <#
    .SYNOPSIS
        Runs TechCorp's detection rules over normalised security events (ConvertFrom-TcWinEvent / CSV).
    .DESCRIPTION
        Rule                 Event IDs            Status  Fires when
        PasswordSpray        4625 4771 4776       FAIL    one source fails against >= -SprayAccounts different accounts within -WindowMinutes
        BruteForce           4625 4771 4776       WARN    one account fails >= -BruteForceAttempts times from one source within the window
        UsernameEnumeration  4625/4771/4776       WARN    one source tries >= 3 accounts that do not exist
        AccountLockout       4740                 WARN    every lockout (with the caller computer)
        PrivilegedGroupAdd   4728 4732 4756       FAIL    member added to a group in -PrivilegedGroup
        PrivilegedGroupRemove 4729 4733 4757      WARN    member removed from a privileged group
        AuditLogCleared      1102 104             FAIL    Security or System log cleared
        AccountCreated       4720                 WARN    new account - match it to a joiner ticket
        ServiceInstalled     7045 4697            WARN    new service (PsExec, remote tools, malware persistence)
        AdminOutsideHours    4624                 WARN    adm-/wadm-/Administrator logon outside Mon-Fri 07:00-20:00
        BreakGlassUsed       4624                 WARN    built-in Administrator signed in (must be reported)
        TieringViolation     4624                 FAIL    adm- (Tier 0) account logged on to a workstation (TC-LT-*)
        TieringBlocked       4625 0xC000015B      WARN    adm- account tried a workstation and the GPO refused it
        MalwareDetected      1116 1117            FAIL    Defender detection
        ProtectionDisabled   5001                 FAIL    Defender real-time protection turned off
        AsrBlock             1121                 WARN    attack surface reduction rule blocked something

        Returns Rule, Status, Target, Source, Count, First, Last, Detail.
    .EXAMPLE
        Get-TcSecurityFinding -SecurityEvent (Import-Csv .\events.csv) -PrivilegedGroup 'Domain Admins'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$SecurityEvent,
        [string[]]$PrivilegedGroup = @('Domain Admins', 'Enterprise Admins', 'Schema Admins', 'Administrators', 'Account Operators',
            'Backup Operators', 'Server Operators', 'Print Operators', 'DnsAdmins', 'Group Policy Creator Owners', 'Key Admins',
            'Enterprise Key Admins', 'GG_IT_AdminAccounts', 'GG_IT_ServerAdmins', 'GG_IT_WorkstationAdmins', 'GG_IT_HelpdeskOperators'),
        [ValidateRange(1, 1440)][int]$WindowMinutes = 30,
        [ValidateRange(2, 1000)][int]$SprayAccounts = 5,
        [ValidateRange(2, 1000)][int]$BruteForceAttempts = 10,
        [int]$BusinessStartHour = 7,
        [int]$BusinessEndHour = 20,
        [string]$WorkstationPattern = '^TC-LT-'
    )

    $events = @(foreach ($e in $SecurityEvent) {
            $t = $e.TimeCreated
            if ($t -isnot [datetime]) { $t = [datetime]::Parse([string]$t, [Globalization.CultureInfo]::InvariantCulture) }
            $copy = [ordered]@{}
            foreach ($p in 'Id', 'Computer', 'Account', 'Group', 'Member', 'Actor', 'SourceIp', 'Workstation', 'LogonType', 'Status', 'Detail') {
                $copy[$p] = if ($e.PSObject.Properties[$p] -and $null -ne $e.$p) { [string]$e.$p } else { '' }
            }
            $copy.Id = [int]$copy.Id
            $copy.TimeCreated = $t
            [pscustomobject]$copy
        }) | Sort-Object TimeCreated

    $findings = New-Object System.Collections.Generic.List[object]
    $add = {
        param($rule, $status, $target, $source, $group, $detail)
        $g = @($group)
        $findings.Add([pscustomobject]@{
                Rule = $rule; Status = $status; Target = $target; Source = $source; Count = $g.Count
                First = ($g | Select-Object -First 1).TimeCreated; Last = ($g | Select-Object -Last 1).TimeCreated; Detail = $detail
            })
    }
    $privileged = @{}
    foreach ($g in $PrivilegedGroup) { $privileged[$g.ToLowerInvariant()] = $true }
    $window = [timespan]::FromMinutes($WindowMinutes)
    $isAdmin = { param($n) $n -match '^(adm|wadm)-' -or $n -eq 'Administrator' }

    # ---- failed authentication (4625 logon failure, 4771 Kerberos pre-auth, 4776 NTLM validation)
    $failures = @($events | Where-Object { ($_.Id -eq 4625) -or ($_.Id -eq 4771 -and $_.Status -ne '0x0') -or ($_.Id -eq 4776 -and $_.Status -and $_.Status -ne '0x0') })
    $unknown = @('0xc0000064', '0x6')
    $sourceOf = { param($e) if ($e.SourceIp) { $e.SourceIp } elseif ($e.Workstation) { $e.Workstation } else { $e.Computer } }

    foreach ($bySource in ($failures | Where-Object { $_.Status -ine '0xc000015b' } | Group-Object { & $sourceOf $_ })) {
        $list = @($bySource.Group)
        # password spray: many accounts from one source inside a sliding window
        $best = @(); $bestCount = 0
        for ($i = 0; $i -lt $list.Count; $i++) {
            $slice = @($list | Where-Object { $_.TimeCreated -ge $list[$i].TimeCreated -and $_.TimeCreated -le $list[$i].TimeCreated.Add($window) })
            $distinct = @($slice | ForEach-Object { $_.Account.ToLowerInvariant() } | Sort-Object -Unique).Count
            if ($distinct -gt $bestCount) { $bestCount = $distinct; $best = $slice }
        }
        if ($bestCount -ge $SprayAccounts) {
            & $add 'PasswordSpray' 'FAIL' "$bestCount accounts" $bySource.Name $best "failed sign-ins for $bestCount different accounts within $WindowMinutes min"
        }
        $unknownAccounts = @($list | Where-Object { $_.Status.ToLowerInvariant() -in $unknown })
        $unknownDistinct = @($unknownAccounts | ForEach-Object { $_.Account.ToLowerInvariant() } | Sort-Object -Unique)
        if ($unknownDistinct.Count -ge 3) {
            & $add 'UsernameEnumeration' 'WARN' ($unknownDistinct -join ', ') $bySource.Name $unknownAccounts 'sign-in attempts for accounts that do not exist'
        }
        # brute force: one account, one source
        foreach ($byAccount in ($list | Group-Object { $_.Account.ToLowerInvariant() })) {
            $al = @($byAccount.Group)
            for ($i = 0; $i -lt $al.Count; $i++) {
                $slice = @($al | Where-Object { $_.TimeCreated -ge $al[$i].TimeCreated -and $_.TimeCreated -le $al[$i].TimeCreated.Add($window) })
                if ($slice.Count -ge $BruteForceAttempts) {
                    & $add 'BruteForce' 'WARN' $byAccount.Name $bySource.Name $slice "$($slice.Count) failed attempts within $WindowMinutes min"
                    break
                }
            }
        }
    }

    foreach ($e in $events) {
        $who = if ($e.Account) { $e.Account } else { $e.Actor }
        switch ($e.Id) {
            4740 { & $add 'AccountLockout' 'WARN' $e.Account $e.Workstation $e "locked out on $($e.Computer), caller computer '$($e.Workstation)'" }
            { $_ -in 4728, 4732, 4756 } {
                if ($privileged.ContainsKey($e.Group.ToLowerInvariant())) {
                    & $add 'PrivilegedGroupAdd' 'FAIL' $e.Group $e.Actor $e "added $($e.Member) - needs an approved change record"
                }
            }
            { $_ -in 4729, 4733, 4757 } {
                if ($privileged.ContainsKey($e.Group.ToLowerInvariant())) { & $add 'PrivilegedGroupRemove' 'WARN' $e.Group $e.Actor $e "removed $($e.Member)" }
            }
            { $_ -in 1102, 104 } { & $add 'AuditLogCleared' 'FAIL' $e.Computer $e.Actor $e 'event log cleared - treat as an incident until explained' }
            4720 { & $add 'AccountCreated' 'WARN' $e.Account $e.Actor $e 'new account - match it to a joiner ticket' }
            { $_ -in 7045, 4697 } { & $add 'ServiceInstalled' 'WARN' $e.Computer $e.Actor $e "service installed: $($e.Detail)" }
            4624 {
                if (& $isAdmin $e.Account) {
                    $t = $e.TimeCreated
                    $weekend = $t.DayOfWeek -in [DayOfWeek]::Saturday, [DayOfWeek]::Sunday
                    if ($weekend -or $t.Hour -lt $BusinessStartHour -or $t.Hour -ge $BusinessEndHour) {
                        & $add 'AdminOutsideHours' 'WARN' $e.Account $e.Computer $e [string]::Format([Globalization.CultureInfo]::InvariantCulture, 'logon type {0} at {1:ddd HH:mm}', $e.LogonType, $t)
                    }
                    if ($e.Account -eq 'Administrator') { & $add 'BreakGlassUsed' 'WARN' $e.Account $e.Computer $e 'built-in Administrator used - report to the Operations Manager' }
                    if ($e.Account -match '^adm-' -and $e.Computer -match $WorkstationPattern) {
                        & $add 'TieringViolation' 'FAIL' $e.Account $e.Computer $e 'Tier 0 account signed in to a workstation - its credentials may be exposed'
                    }
                }
            }
            4625 {
                if ($e.Status -ieq '0xc000015b' -and $e.Account -match '^adm-') {
                    & $add 'TieringBlocked' 'WARN' $e.Account $e.Computer $e 'logon type not granted - the deny-logon GPO worked; find out why it was tried'
                }
            }
            { $_ -in 1116, 1117 } { & $add 'MalwareDetected' 'FAIL' $e.Computer $who $e $e.Detail }
            5001 { & $add 'ProtectionDisabled' 'FAIL' $e.Computer $who $e 'Defender real-time protection disabled' }
            1121 { & $add 'AsrBlock' 'WARN' $e.Computer $who $e "ASR block: $($e.Detail)" }
        }
    }
    return $findings.ToArray()
}

# ================================================================== configuration baseline

function Test-TcBaselineSetting {
    <#
    .SYNOPSIS
        Compares one observed value with one hardening-baseline row and returns a PASS/WARN/FAIL result.
    .DESCRIPTION
        -Setting is a row of 08-cybersecurity/hardening/hardening-baseline.csv (CheckID, Setting,
        Operator eq/le/ge, Expected, AbsentOk, Severity High/Medium). -Present says whether the
        value exists at all. A miss is FAIL for High, WARN for Medium. Missing + AbsentOk = PASS
        (Windows' default is already the safe value). Numbers compare as numbers, everything
        else as case-insensitive text (True/False from Defender).
    .EXAMPLE
        Test-TcBaselineSetting -Setting $row -Present $true -Value 0
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Setting,
        [Parameter(Mandatory)][bool]$Present,
        [AllowNull()][object]$Value
    )
    $target = '{0} {1}' -f $Setting.CheckID, $Setting.Setting
    $failStatus = if ($Setting.Severity -eq 'High') { 'FAIL' } else { 'WARN' }
    if (-not $Present -or $null -eq $Value -or [string]$Value -eq '') {
        if ([string]$Setting.AbsentOk -in 'Yes', 'True', '1') { return New-TcsResult 'Baseline' $target 'PASS' 'not set - Windows default is compliant' }
        return New-TcsResult 'Baseline' $target $failStatus "not set (expected $($Setting.Operator) $($Setting.Expected))"
    }
    $actual = [string]$Value
    $expected = [string]$Setting.Expected
    $na = 0.0; $ne = 0.0
    $numeric = [double]::TryParse($actual, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$na) -and
    [double]::TryParse($expected, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$ne)
    $ok = switch ($Setting.Operator) {
        'eq' { if ($numeric) { $na -eq $ne } else { $actual -ieq $expected } }
        'le' { $numeric -and $na -le $ne }
        'ge' { $numeric -and $na -ge $ne }
        default { throw "Unknown operator '$($Setting.Operator)' in $($Setting.CheckID)" }
    }
    if ($ok) { return New-TcsResult 'Baseline' $target 'PASS' "$actual" }
    return New-TcsResult 'Baseline' $target $failStatus "is $actual, expected $($Setting.Operator) $expected"
}

function ConvertTo-TcAsrCheck {
    <#
    .SYNOPSIS
        Turns 08-cybersecurity/endpoint-protection/asr-rules.csv rows into baseline rows (Type Asr).
    .DESCRIPTION
        Mode Block=1, Audit=2, Warn=6 (Defender's AttackSurfaceReductionRules_Actions values).
    .EXAMPLE
        Import-Csv asr-rules.csv | ConvertTo-TcAsrCheck
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory, ValueFromPipeline)][object[]]$Rule)
    begin { $action = @{ Block = 1; Audit = 2; Warn = 6; Off = 0 } }
    process {
        foreach ($r in $Rule) {
            [pscustomobject]@{
                CheckID = 'ASR-' + $r.RuleId.Substring(0, 8).ToUpperInvariant(); Area = 'ASR'; Setting = $r.Name; Type = 'Asr'
                Path = ''; Name = $r.RuleId.ToLowerInvariant(); Operator = 'eq'; Expected = [string]$action[$r.Mode]; AbsentOk = 'No'
                AppliesTo = 'Workstation'; Severity = if ($r.Mode -eq 'Block') { 'High' } else { 'Medium' }; Requirement = 'BR-13'; Source = 'GPO C-AllComputers-Defender'
            }
        }
    }
}

# ================================================================== privileged access

function Compare-TcPrivilegedMembership {
    <#
    .SYNOPSIS
        Compares actual privileged group / role members with the approved list.
    .DESCRIPTION
        -Approved: rows of 08-cybersecurity/access-control/privileged-access.csv
        (Directory, Group, ApprovedMembers separated by ';').
        -Actual: Directory, Group, Member rows (from AD / Graph or an export).
        Unapproved member = FAIL. Approved member missing = WARN (the list or the
        directory is out of date). Group in the list with exactly the approved members = PASS.
        Groups present in -Actual but not in -Approved are ignored (not privileged).
    .EXAMPLE
        Compare-TcPrivilegedMembership -Approved (Import-Csv privileged-access.csv) -Actual $members
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Approved,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Actual
    )
    $results = New-Object System.Collections.Generic.List[object]
    foreach ($a in $Approved) {
        $key = "$($a.Directory)|$($a.Group)"
        $want = @(([string]$a.ApprovedMembers).Split(';') | ForEach-Object { $_.Trim() } | Where-Object { $_ } | ForEach-Object { $_.ToLowerInvariant() })
        $have = @($Actual | Where-Object { "$($_.Directory)|$($_.Group)" -eq $key } | ForEach-Object { ([string]$_.Member).ToLowerInvariant() } | Sort-Object -Unique)
        $extra = @($have | Where-Object { $_ -notin $want })
        $missing = @($want | Where-Object { $_ -notin $have })
        foreach ($m in $extra) { $results.Add((New-TcsResult 'Privileged access' "$($a.Directory): $($a.Group)" 'FAIL' "unapproved member $m")) }
        foreach ($m in $missing) { $results.Add((New-TcsResult 'Privileged access' "$($a.Directory): $($a.Group)" 'WARN' "approved member $m not found")) }
        if ($extra.Count -eq 0 -and $missing.Count -eq 0) {
            $detail = if ($have.Count) { $have -join ', ' } else { 'empty, as approved' }
            $results.Add((New-TcsResult 'Privileged access' "$($a.Directory): $($a.Group)" 'PASS' $detail))
        }
    }
    return $results.ToArray()
}

Export-ModuleMember -Function @(
    'ConvertFrom-TcEncodedWord', 'ConvertFrom-TcQuotedPrintable', 'ConvertFrom-TcMailHeader', 'ConvertFrom-TcAddress',
    'Get-TcEmailUrl', 'ConvertFrom-TcEmail', 'Test-TcPrivateIp', 'Get-TcEditDistance', 'Get-TcRegistrableDomain',
    'Test-TcLookalikeDomain', 'ConvertTo-TcDefanged', 'Get-TcPhishingIndicator', 'Get-TcPhishingVerdict',
    'Get-TcSuspiciousInboxRule', 'ConvertFrom-TcWinEvent', 'Get-TcSecurityFinding', 'Test-TcBaselineSetting',
    'ConvertTo-TcAsrCheck', 'Compare-TcPrivilegedMembership'
)
