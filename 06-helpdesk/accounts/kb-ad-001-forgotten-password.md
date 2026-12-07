# KB AD-001: Forgotten Password / Locked Account

| Field | Value |
|---|---|
| Document ID | HD-KB-AD-001 |
| Category | Account & access |
| Typical priority | P3 (P2 if the user cannot work at all and has a deadline) |
| Applies to | Hybrid identities: AD `corp.techcorp.example` + Entra ID (password hash sync, SSPR with writeback – [M7](../../05-microsoft-365/entra-id/README.md)) |
| Related | [SC-ACC-001 repeated lockout](../../14-scenarios/accounts/sc-acc-001-repeated-lockout.md) · [user accounts and password policy](../../03-windows-server/users-and-groups/user-accounts.md) · [SC-SEC-002 password spray](../../14-scenarios/security/sc-sec-002-password-spray-from-staff-vlan.md) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"I forgot my password"* or *"It says my account is locked."*

The most security-sensitive routine request: a password reset for the wrong
person **is** an account takeover. Identity first, speed second.

## 2. Questions to ask

| Question | Why |
|---|---|
| **Identity check** – call back on the number in the employee directory, or in person with a face you know | Never reset for a caller you cannot verify, never by e-mail alone (BEC) |
| Forgotten, expired, or locked? What is the exact message? | Locked ≠ forgotten; a lockout can be an attack or an old password on a phone |
| Did you change it recently? Do you have a phone/tablet with company mail? | Old password on a device = repeated lockouts |
| Have you registered for self-service password reset (SSPR)? | The user can fix it themselves in 2 minutes |

## 3. First checks

1. Self-service first: <https://aka.ms/sspr> (Authenticator + phone registered) – resets the password **and** writes it back to AD.
2. Lockout vs password: check the account (below).
3. Locked several times in a short time, or from an unknown address → **security**: [SC-SEC-002](../../14-scenarios/security/sc-sec-002-password-spray-from-staff-vlan.md), do not just unlock.

## 4. Diagnostic commands (adm- account, from the admin laptop)

```powershell
Import-Module ActiveDirectory
Get-ADUser -Identity sasha.blouse -Properties LockedOut, BadLogonCount, LastBadPasswordAttempt, PasswordLastSet, PasswordExpired, Enabled |
    Select-Object SamAccountName, Enabled, LockedOut, BadLogonCount, LastBadPasswordAttempt, PasswordLastSet, PasswordExpired
# Where do the lockouts come from? Event 4740 on the PDC emulator (TC-DC01) names the calling computer
Get-WinEvent -ComputerName TC-DC01 -FilterHashtable @{ LogName = 'Security'; Id = 4740; StartTime = (Get-Date).AddHours(-24) } |
    Where-Object { $_.Properties[0].Value -eq 'sasha.blouse' } | Select-Object TimeCreated, @{n='From';e={$_.Properties[1].Value}}
```

| Result | Meaning |
|---|---|
| `LockedOut True`, 4740 from the user's own laptop/phone | Old password cached somewhere (phone mail, mapped drive with saved credentials) |
| 4740 from an unknown machine / many accounts locked | Attack – security incident |
| `PasswordExpired True` | Normal expiry – user changes it at the sign-in screen (in the office or over VPN) |
| `Enabled False` | Disabled on purpose (leaver, containment) – **do not enable** without the reason |

## 5. Possible root causes

Forgotten after holidays · expired while working remotely without VPN ·
lockout from an old password on a phone/tablet · saved credentials in
Credential Manager · password spray / brute force · account disabled by the
leaver or containment script.

## 6. Confirmed solutions

| Situation | Fix |
|---|---|
| SSPR registered | User resets at <https://aka.ms/sspr>; IT only confirms |
| Locked, password known | Unlock: `Unlock-ADAccount sasha.blouse` (helpdesk delegation on `OU=Users`); remove the stale password from the phone / Credential Manager |
| Forgotten, identity verified | Reset with a one-time password and *must change at next logon*: `Set-ADAccountPassword sasha.blouse -Reset -NewPassword (Read-Host -AsSecureString 'Temporary password'); Set-ADUser sasha.blouse -ChangePasswordAtLogon $true` – tell it by phone, never in the ticket or e-mail |
| Attack suspected | Do not unlock; follow [account containment](../../07-powershell/security/Invoke-TechCorpAccountContainment.ps1) and the [IR plan](../../08-cybersecurity/incident-response/incident-response-plan.md) |

Text for the user: canned response *Password reset done* (`::pwreset`).

## 7. Verification

User signs in to Windows **and** to Microsoft 365 (<https://myaccount.microsoft.com>)
with the new password – the cloud password follows within ~2 minutes (password
hash sync). `BadLogonCount` back to 0, no new 4740 events in the next hour.

## 8. Escalation

Repeated lockouts from an unknown source, lockouts of several accounts, or a
reset requested by someone whose identity cannot be verified → security
incident (P2) and the Operations Manager is informed. Admin (`adm-`/`wadm-`)
accounts are never reset over the phone.
