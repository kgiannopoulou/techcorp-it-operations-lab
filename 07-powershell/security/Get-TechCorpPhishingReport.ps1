<#
.SYNOPSIS
    Phishing triage: analyses reported messages (.eml) and gives each one a
    score, a verdict, the evidence and the indicators of compromise to block.
    Read-only.

.DESCRIPTION
    Step 2 of 08-cybersecurity/phishing/phishing-response.md. Save the reported
    message from the phishing@ mailbox as .eml (Outlook: File > Save As, or
    "Download" in OWA) - never open links or attachments - and run:

      - headers: From / Reply-To / Return-Path, Received chain, and SPF, DKIM,
        DMARC and the sender IP from the TOPMOST Authentication-Results header
        (added by Exchange Online Protection; lower ones can be forged)
      - indicators and weights from Get-TcPhishingIndicator (TechCorp.Security):
        lookalike domains, display-name impersonation of an employee, reply-to
        and envelope mismatches, link text that shows a different domain than
        the link, risky attachments, urgency language
      - verdict: score >= 5 Phishing (FAIL), 2-4 Suspicious (WARN), 0-1 NoIndicators

    The verdict is a triage aid: a person still reads the message and decides
    (procedure step 3). Every URL, address and IP in the HTML report is
    defanged (hxxps://evil[.]example) so nobody clicks it from the report; the
    IOC CSV keeps the real values for the Tenant Allow/Block List.

    Output: phishing-<date>.html, phishing-<date>.csv (one row per message),
    phishing-iocs-<date>.csv. Exit code 0 = nothing found, 1 = suspicious,
    2 = at least one message is likely phishing.

.PARAMETER Path
    One or more .eml files or folders containing .eml files.

.PARAMETER OwnDomain
    Our mail domains - lookalikes of these are flagged, and they are "internal".

.EXAMPLE
    ./Get-TechCorpPhishingReport.ps1 -Path ./08-cybersecurity/phishing/samples

.EXAMPLE
    .\Get-TechCorpPhishingReport.ps1 -Path C:\Triage\reported.eml -OutputFolder \\TC-FS01\IT$\Security\Phishing
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string[]]$Path,
    [string[]]$OwnDomain = @('techcorp.example'),
    [string[]]$BrandDomain = @('microsoft.com', 'microsoftonline.com', 'office.com', 'sharepoint.com', 'outlook.com'),
    [string]$OutputFolder = (Join-Path (Get-Location) 'output/reports'),
    [datetime]$Now = (Get-Date)
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Admin/TechCorp.Admin.psd1') -Force
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Security/TechCorp.Security.psd1') -Force

$files = @(foreach ($p in $Path) {
        if (Test-Path -LiteralPath $p -PathType Container) { Get-ChildItem -LiteralPath $p -Filter '*.eml' -File | Sort-Object Name }
        elseif (Test-Path -LiteralPath $p -PathType Leaf) { Get-Item -LiteralPath $p }
        else { throw "Not found: $p" }
    })
if ($files.Count -eq 0) { throw "No .eml files in $($Path -join ', ')" }

$employeeNames = @(Import-TcData employees | ForEach-Object { '{0} {1}' -f $_.FirstName, $_.LastName })

$summary = New-Object System.Collections.Generic.List[object]
$details = New-Object System.Collections.Generic.List[object]
$iocs = New-Object System.Collections.Generic.List[object]
$addIoc = {
    param($type, $value, $file)
    if (-not $value) { return }
    if (@($iocs | Where-Object { $_.Type -eq $type -and $_.Value -eq $value }).Count -gt 0) { return }
    $iocs.Add([pscustomobject]@{ Type = $type; Value = $value; Defanged = (ConvertTo-TcDefanged $value); Source = $file })
}

foreach ($f in $files) {
    $message = ConvertFrom-TcEmail -Raw ([IO.File]::ReadAllText($f.FullName))
    $indicators = @(Get-TcPhishingIndicator -Message $message -OwnDomain $OwnDomain -BrandDomain $BrandDomain -EmployeeName $employeeNames)
    $verdict = Get-TcPhishingVerdict -Indicator $indicators

    $summary.Add([pscustomobject]@{
            File        = $f.Name
            Status      = $verdict.Status
            Verdict     = $verdict.Verdict
            Score       = $verdict.Score
            Subject     = $message.Subject
            From        = ConvertTo-TcDefanged $message.From.Address
            DisplayName = $message.From.DisplayName
            ReplyTo     = ConvertTo-TcDefanged $message.ReplyTo.Address
            To          = $message.To
            Auth        = ('spf={0} dkim={1} dmarc={2}' -f $message.Spf, $message.Dkim, $message.Dmarc)
            SenderIp    = ConvertTo-TcDefanged $message.SenderIp
            Links       = @($message.Urls).Count
            Attachments = (@($message.Attachments | ForEach-Object { $_.Name }) -join '; ')
            Indicators  = (@($indicators | ForEach-Object { $_.Indicator }) -join ', ')
        })
    foreach ($i in $indicators) {
        $details.Add([pscustomobject]@{ File = $f.Name; Indicator = $i.Indicator; Weight = $i.Weight; Detail = (ConvertTo-TcDefanged $i.Detail) })
    }

    if ($verdict.Status -ne 'PASS') {
        $own = { param($d) @($OwnDomain | Where-Object { $d -eq $_ -or $d.EndsWith(".$_") }).Count -gt 0 }
        if (-not (& $own $message.From.Domain)) { & $addIoc 'SenderAddress' $message.From.Address $f.Name }
        if ($message.ReplyTo.Address -and -not (& $own $message.ReplyTo.Domain)) { & $addIoc 'SenderAddress' $message.ReplyTo.Address $f.Name }
        if ($message.From.Domain -and -not (& $own $message.From.Domain) -and @($indicators | Where-Object Indicator -eq 'LookalikeSender').Count) {
            & $addIoc 'SenderDomain' $message.From.Domain $f.Name
        }
        if ($message.SenderIp -and -not (Test-TcPrivateIp $message.SenderIp)) { & $addIoc 'SendingIp' $message.SenderIp $f.Name }
        foreach ($u in $message.Urls) { if (-not (& $own (Get-TcRegistrableDomain $u.Host))) { & $addIoc 'Url' $u.Url $f.Name } }
        foreach ($a in $message.Attachments) { & $addIoc 'AttachmentName' $a.Name $f.Name }
    }
}

if (-not (Test-Path -LiteralPath $OutputFolder)) { New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null }
$stamp = $Now.ToString('yyyy-MM-dd')
$csv = Join-Path $OutputFolder "phishing-$stamp.csv"
$iocCsv = Join-Path $OutputFolder "phishing-iocs-$stamp.csv"
$html = Join-Path $OutputFolder "phishing-$stamp.html"
$summary | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
$iocs | Export-Csv -LiteralPath $iocCsv -NoTypeInformation -Encoding UTF8
ConvertTo-TcHtmlReport -Title "Phishing triage $stamp" -Now $Now -Section ([ordered]@{
        'Messages'                       = @($summary | Select-Object File, Status, Verdict, Score, Subject, From, DisplayName, ReplyTo, Auth, SenderIp, Attachments)
        'Indicators'                     = $details.ToArray()
        'Indicators of compromise (defanged)' = @($iocs | Select-Object Type, Defanged, Source)
    }) | Set-Content -LiteralPath $html -Encoding UTF8

foreach ($s in $summary) { Write-Host ('{0,-6} {1,-12} {2,3}  {3}' -f $s.Status, $s.Verdict, $s.Score, $s.File) }
Write-Host ("{0} message(s), {1} IOC(s) -> {2}" -f $summary.Count, $iocs.Count, $html)
$summary
exit (Get-TcExitCode -Result $summary.ToArray())
