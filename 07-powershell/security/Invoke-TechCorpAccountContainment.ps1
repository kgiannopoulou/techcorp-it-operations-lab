<#
.SYNOPSIS
    Contains a compromised staff account in the first 15 minutes: keeps the
    evidence, revokes sessions, blocks sign-in, resets the password and removes
    the attacker's mailbox rules and forwarding.

.DESCRIPTION
    Playbook PB-02 (08-cybersecurity/incident-response/playbooks/pb-02-compromised-account.md),
    in this order - evidence first, because containment destroys some of it:

      1. Safety check   refuses adm-/wadm-/svc-/bg- accounts, Administrator, members of
                        Domain/Enterprise Admins and yourself (admin compromise = PB-02 section 5,
                        by hand, from a break-glass session)
      2. Evidence       AD state + groups; with -IncludeCloud: inbox rules, forwarding,
                        MFA methods and the last 50 sign-ins -> <Ticket>-<user>-evidence.json
      3. Revoke         Entra ID refresh tokens (Revoke-MgUserSignInSession) - first,
                        because a stolen token survives a password reset
      4. Disable        AD account disabled; for a synced user this is also what blocks
                        the cloud sign-in (Entra Connect owns accountEnabled), so -SyncServer
                        triggers a delta sync instead of waiting up to 30 minutes
      5. Reset          random 32-character password, never shown or logged
      6. Inbox rules    removes only rules Get-TcSuspiciousInboxRule flags (external
                        forward/redirect, delete, hide in RSS/Archive, payment words,
                        meaningless names) - the rest stay and are listed in the evidence
      7. Forwarding     clears mailbox-level forwarding to an external address
      8. Manual         MFA methods review, sent items / message trace, purge, IOC blocking,
                        re-enable with the user present

    Every change supports -WhatIf. Results are Step / Status / Detail rows, also
    logged to output/logs/Invoke-TechCorpAccountContainment.log. Exit code
    0 = contained, 1 = a step failed (finish it by hand), 2 = refused.

    Needs: ActiveDirectory (RSAT); with -IncludeCloud: Connect-MgGraph -Scopes
    User.RevokeSessions.All, UserAuthenticationMethod.Read.All, AuditLog.Read.All
    and Connect-ExchangeOnline, both just before running.

.EXAMPLE
    .\Invoke-TechCorpAccountContainment.ps1 -Identity sasha.blouse -Ticket HD-2027-0311 -IncludeCloud -SyncServer TC-SYNC01 -WhatIf

.EXAMPLE
    .\Invoke-TechCorpAccountContainment.ps1 -Identity sasha.blouse -Ticket HD-2027-0311 -IncludeCloud -SyncServer TC-SYNC01
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)][ValidatePattern('^[a-z0-9.\-]+$')][string]$Identity,
    [Parameter(Mandatory)][ValidatePattern('^(HD|INC)-\d{4}-\d{4}$')][string]$Ticket,
    [switch]$IncludeCloud,
    [string]$SyncServer,
    [string]$Server,
    [string[]]$OwnDomain = @('techcorp.example'),
    [string]$OutputFolder = (Join-Path (Get-Location) 'output/incidents'),
    [string]$LogPath = (Join-Path (Get-Location) 'output/logs/Invoke-TechCorpAccountContainment.log'),
    [datetime]$Now = (Get-Date)
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Admin/TechCorp.Admin.psd1') -Force
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Security/TechCorp.Security.psd1') -Force
if (-not (Get-Command Get-ADUser -ErrorAction SilentlyContinue)) { Import-Module ActiveDirectory -ErrorAction Stop }
Write-TcLog -Message "$Identity | start | ticket $Ticket, cloud=$IncludeCloud, whatif=$WhatIfPreference" -Path $LogPath -Now $Now | Out-Null

$adParams = @{}
if ($Server) { $adParams.Server = $Server }
$steps = New-Object System.Collections.Generic.List[object]
function Add-Step([string]$Step, [string]$Status, [string]$Detail = '') {
    $steps.Add([pscustomobject]@{ Identity = $Identity; Step = $Step; Status = $Status; Detail = $Detail })
    $level = switch ($Status) { 'Done' { 'CHANGE' } 'Failed' { 'ERROR' } 'Refused' { 'ERROR' } default { 'INFO' } }
    Write-TcLog -Message "$Identity | $Step | $Status | $Detail" -Level $level -Path $LogPath -Now $Now | Out-Null
}

# 1. Safety check -------------------------------------------------------------
$user = Get-ADUser -Identity $Identity -Properties Enabled, LastLogonDate, PasswordLastSet, UserPrincipalName, DisplayName, WhenChanged @adParams
$groupNames = @(Get-ADPrincipalGroupMembership -Identity $Identity @adParams | ForEach-Object { $_.Name } | Sort-Object)
$refusal = $null
if ($Identity -match '^(w?adm|svc|bg)-' -or $Identity -eq 'administrator') { $refusal = 'privileged, service or break-glass account - follow PB-02 section 5 by hand' }
elseif ($groupNames -contains 'Domain Admins' -or $groupNames -contains 'Enterprise Admins') { $refusal = 'member of Domain/Enterprise Admins - follow PB-02 section 5 by hand' }
elseif ($Identity -eq $env:USERNAME -or "adm-$Identity" -eq $env:USERNAME -or "wadm-$Identity" -eq $env:USERNAME) { $refusal = 'you cannot contain your own account' }
if ($refusal) {
    Add-Step 'Safety check' 'Refused' $refusal
    $steps
    exit 2
}
Add-Step 'Safety check' 'PASS' "$($user.DisplayName), enabled=$($user.Enabled), $($groupNames.Count) group(s)"
$upn = $user.UserPrincipalName

# 2. Evidence (before any change) -----------------------------------------------
$evidence = [ordered]@{
    Ticket   = $Ticket
    Captured = $Now.ToString('o')
    RunBy    = $env:USERNAME
    AD       = [ordered]@{
        SamAccountName  = $Identity; UserPrincipalName = $upn; Enabled = $user.Enabled
        LastLogonDate   = [string]$user.LastLogonDate; PasswordLastSet = [string]$user.PasswordLastSet; Groups = $groupNames
    }
}
$rules = @(); $suspicious = @(); $mailbox = $null
if ($IncludeCloud) {
    try {
        $rules = @(Get-InboxRule -Mailbox $upn)
        $suspicious = @(Get-TcSuspiciousInboxRule -Rule $rules -OwnDomain $OwnDomain)
        $evidence.InboxRules = @($rules | Select-Object Name, Identity, Enabled, ForwardTo, ForwardAsAttachmentTo, RedirectTo, DeleteMessage, MoveToFolder, SubjectOrBodyContainsWords, From, Description)
        $evidence.SuspiciousRules = $suspicious
    }
    catch { $evidence.InboxRules = "not collected: $($_.Exception.Message)" }
    try {
        $mailbox = Get-Mailbox -Identity $upn
        $evidence.Forwarding = [ordered]@{ ForwardingSmtpAddress = [string]$mailbox.ForwardingSmtpAddress; ForwardingAddress = [string]$mailbox.ForwardingAddress; DeliverToMailboxAndForward = $mailbox.DeliverToMailboxAndForward }
    }
    catch { $evidence.Forwarding = "not collected: $($_.Exception.Message)" }
    try { $evidence.MfaMethods = @(Get-MgUserAuthenticationMethod -UserId $upn | ForEach-Object { [ordered]@{ Id = $_.Id; Type = [string]$_.AdditionalProperties['@odata.type'] } }) }
    catch { $evidence.MfaMethods = "not collected: $($_.Exception.Message)" }
    try {
        $evidence.SignIns = @(Get-MgAuditLogSignIn -Filter "userPrincipalName eq '$upn'" -Top 50 |
                Select-Object CreatedDateTime, IPAddress, ClientAppUsed, AppDisplayName, @{ n = 'Country'; e = { $_.Location.CountryOrRegion } }, @{ n = 'Result'; e = { $_.Status.ErrorCode } })
    }
    catch { $evidence.SignIns = "not collected: $($_.Exception.Message)" }
}
# evidence is written even under -WhatIf: reading and recording changes nothing
if (-not (Test-Path -LiteralPath $OutputFolder)) { New-Item -ItemType Directory -Path $OutputFolder -Force -WhatIf:$false | Out-Null }
$evidencePath = Join-Path $OutputFolder "$Ticket-$Identity-evidence.json"
$evidence | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $evidencePath -Encoding UTF8 -WhatIf:$false
Add-Step 'Evidence' 'Done' "$evidencePath ($($rules.Count) inbox rule(s), $($suspicious.Count) suspicious)"

# 3. Revoke sessions ------------------------------------------------------------
if ($IncludeCloud) {
    if ($PSCmdlet.ShouldProcess($upn, 'Revoke Entra ID sign-in sessions')) {
        try { Revoke-MgUserSignInSession -UserId $upn | Out-Null; Add-Step 'Revoke sessions' 'Done' }
        catch { Add-Step 'Revoke sessions' 'Failed' $_.Exception.Message }
    }
    else { Add-Step 'Revoke sessions' 'WhatIf' }
}
else { Add-Step 'Revoke sessions' 'Skipped' 'no -IncludeCloud: revoke in the Entra admin center NOW (Users > user > Revoke sessions)' }

# 4. Disable --------------------------------------------------------------------
if ($PSCmdlet.ShouldProcess($Identity, 'Disable AD account')) {
    try { Disable-ADAccount -Identity $Identity @adParams; Add-Step 'Disable account' 'Done' }
    catch { Add-Step 'Disable account' 'Failed' $_.Exception.Message }
}
else { Add-Step 'Disable account' 'WhatIf' }

# 5. Reset password -------------------------------------------------------------
if ($PSCmdlet.ShouldProcess($Identity, 'Reset password to a random value')) {
    try {
        $random = Get-TcRandomPassword -Length 32
        Set-ADAccountPassword -Identity $Identity -Reset -NewPassword $random @adParams
        $random.Dispose()
        Add-Step 'Reset password' 'Done' 'random, not recorded - a new one is set with the user at re-enable'
    }
    catch { Add-Step 'Reset password' 'Failed' $_.Exception.Message }
}
else { Add-Step 'Reset password' 'WhatIf' }

if ($SyncServer) {
    if ($PSCmdlet.ShouldProcess($SyncServer, 'Start Entra Connect delta sync')) {
        try { Invoke-Command -ComputerName $SyncServer -ScriptBlock { Start-ADSyncSyncCycle -PolicyType Delta } | Out-Null; Add-Step 'Delta sync' 'Done' $SyncServer }
        catch { Add-Step 'Delta sync' 'Failed' $_.Exception.Message }
    }
    else { Add-Step 'Delta sync' 'WhatIf' $SyncServer }
}

# 6. Inbox rules / 7. Forwarding ---------------------------------------------------
if ($IncludeCloud) {
    foreach ($r in $suspicious) {
        if ($PSCmdlet.ShouldProcess("$upn rule '$($r.Name)'", "Remove inbox rule ($($r.Reasons))")) {
            try { Remove-InboxRule -Identity $r.Identity -Confirm:$false; Add-Step 'Remove inbox rule' 'Done' "$($r.Name): $($r.Reasons)" }
            catch { Add-Step 'Remove inbox rule' 'Failed' "$($r.Name): $($_.Exception.Message)" }
        }
        else { Add-Step 'Remove inbox rule' 'WhatIf' "$($r.Name): $($r.Reasons)" }
    }
    if ($suspicious.Count -eq 0) { Add-Step 'Remove inbox rule' 'Skipped' "no suspicious rule among $($rules.Count)" }

    $forward = if ($mailbox) { [string]$mailbox.ForwardingSmtpAddress } else { '' }
    $forwardDomain = if ($forward -match '@([^@\s>]+)$') { $Matches[1].ToLowerInvariant() } else { '' }
    $external = $forwardDomain -and @($OwnDomain | Where-Object { $forwardDomain -eq $_ -or $forwardDomain.EndsWith(".$_") }).Count -eq 0
    if ($external) {
        if ($PSCmdlet.ShouldProcess($upn, "Remove forwarding to $forward")) {
            try { Set-Mailbox -Identity $upn -ForwardingSmtpAddress $null -DeliverToMailboxAndForward $false; Add-Step 'Remove forwarding' 'Done' $forward }
            catch { Add-Step 'Remove forwarding' 'Failed' $_.Exception.Message }
        }
        else { Add-Step 'Remove forwarding' 'WhatIf' $forward }
    }
    else { Add-Step 'Remove forwarding' 'Skipped' 'no external forwarding' }
}

# 8. What a script should not decide ----------------------------------------------
Add-Step 'MFA methods' 'MANUAL' 'compare the methods in the evidence with the user; delete any they did not register (attackers add their own authenticator)'
Add-Step 'Sent items / message trace' 'MANUAL' 'did the account send phishing internally or to clients? Defender portal > Explorer / message trace, last 7 days'
Add-Step 'Purge + block' 'MANUAL' 'pb-01 steps 5-6: purge the original phishing message from all mailboxes, block sender/URL in Tenant Allow/Block List'
Add-Step 'Re-enable' 'MANUAL' 'with the user present: new password, MFA re-registered, Enable-ADAccount, check sign-ins for 7 days'

$steps
if (@($steps | Where-Object Status -eq 'Failed').Count -gt 0) { exit 1 }
exit 0
