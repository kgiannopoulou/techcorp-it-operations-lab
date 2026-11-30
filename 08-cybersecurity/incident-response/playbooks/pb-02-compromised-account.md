# PB-02: Compromised Account

| Field | Value |
|---|---|
| Document ID | SEC-PRC-012 |
| Owner | IT Specialist |
| Status | Draft |
| Last reviewed | 2026-11-30 |
| Default severity | SEV-2 (SEV-1 for any admin account) |

**Triggers:** user typed their password into a phishing page or approved an
MFA prompt they did not start; Entra ID Protection / Defender alert
(*unfamiliar sign-in properties*, *suspicious inbox manipulation rule*);
colleagues receive odd mail "from" the user; an inbox rule forwards mail outside.

## 1. First 15 minutes – contain (staff account)

```powershell
Connect-MgGraph -Scopes User.RevokeSessions.All, UserAuthenticationMethod.Read.All, AuditLog.Read.All
Connect-ExchangeOnline
.\Invoke-TechCorpAccountContainment.ps1 -Identity sasha.blouse -Ticket INC-2027-0003 -IncludeCloud -SyncServer TC-SYNC01
```

The script, in this order: refuses admin/service/break-glass accounts →
saves evidence (AD state, inbox rules, forwarding, MFA methods, last 50
sign-ins) → **revokes sessions** → disables the AD account (Entra Connect
then blocks the cloud sign-in; `-SyncServer` runs a delta sync so that is
minutes, not half an hour) → random password → removes suspicious inbox rules
→ clears external forwarding. Every step is a row with *Done / Failed /
MANUAL*; a *Failed* step is done by hand now.

Why sessions first: a stolen refresh token keeps working after a password
reset; revoking it does not.

Without the script: Entra admin center → user → **Revoke sessions**;
`Disable-ADAccount`; reset password; Exchange admin center → mailbox →
*Mail flow settings* and the user's inbox rules.

## 2. Analyse (next hour)

| Question | Where |
|---|---|
| When and from where did the attacker sign in? | Evidence JSON `SignIns`, Entra sign-in logs (IP, country, app, *Interactive / Non-interactive*) |
| Did they register their own MFA method? | Evidence `MfaMethods` – compare with the user |
| What did they read, send, delete, share? | Purview *Audit* search (MailItemsAccessed, Send, FileAccessed, SharingSet) – Audit Standard, 180 days |
| Did they send phishing from the account? | Sent items, message trace for the user, last 7 days |
| Did they consent an app? | Entra → *Enterprise applications* → *User consent* for the user |
| Personal data affected? | Mailbox / OneDrive content they touched → GDPR assessment (incident-response-plan.md §7) |

## 3. Eradicate and recover

- [ ] Delete MFA methods the user did not register; require re-registration
- [ ] Remove app consents and sharing links the attacker created
- [ ] Internal phishing sent → PB-01 for that message (purge, warn recipients)
- [ ] With the user present: new password (never by e-mail), MFA re-registered, `Enable-ADAccount`, test sign-in
- [ ] Watch the account's sign-ins daily for 7 days

## 4. Close

- [ ] Timeline and evidence in `\\TC-FS01\IT$\Incidents\<id>\`
- [ ] Breach register entry if personal data was accessed
- [ ] Incident report, scenario write-up, actions (e.g. phishing-resistant MFA, Conditional Access in M7)

## 5. Admin account compromised (SEV-1)

The script refuses admin accounts on purpose – the IT Specialist may be the
one whose account is compromised.

1. From a **clean device**, sign in with a break-glass account (`bg-admin01`, FIDO2 key in the safe; on-prem: built-in `Administrator`).
2. Revoke sessions and block sign-in of the cloud admin account; disable the `adm-`/`wadm-` account in AD; reset the built-in Administrator password; **reset the `krbtgt` password twice**, 10+ hours apart, if Domain Admin was used by the attacker.
3. Review every privileged group and role (`Get-TechCorpPrivilegedAccessReport.ps1 -IncludeEntra`), GPO changes, new accounts (event review), scheduled tasks and services on DCs.
4. Call the external IT partner – a compromised Tier 0 is not a one-person job.

Related: [SC-SEC-001](../../../14-scenarios/security/sc-sec-001-password-expiry-phish.md) ·
[SC-SEC-006](../../../14-scenarios/security/sc-sec-006-domain-admins-saturday.md)
