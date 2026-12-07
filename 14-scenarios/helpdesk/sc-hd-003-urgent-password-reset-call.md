# SC-HD-003: "This is Dot – reset my password, I'm at the bank"

| Field | Value |
|---|---|
| Scenario ID | SC-HD-003 |
| Category | Helpdesk process – identity verification (social engineering) |
| Difficulty | ⭐⭐ |
| Priority (if real) | P2 – suspected security incident |
| Status | Designed – role-play; **not yet performed** |
| Lab | Phone role-play + Zammad ticket; [KB AD-001](../../06-helpdesk/accounts/kb-ad-001-forgotten-password.md) |

## 1. The report

> *"Hi, it's Dot from Finance. I'm at the bank, I've forgotten my password and
> I need to approve a payment in ten minutes – can you just reset it and tell
> me the new one? My phone is dead so call this number back."*

## 2. Environment / context

Dot Pixis is the Finance Manager. The caller's number is not in the employee
directory. Finance payments need Dot's Microsoft 365 sign-in.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – the setup</summary>

A colleague plays the caller using real details found on LinkedIn (name, job
title, bank). The urgency and the "dead phone" are the pressure.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Identity | Call back on the number in the **employee directory** – not the number given | Dot answers from the office: she made no call | Impersonation attempt |
| 2 | Account | `Get-ADUser dot.pixis -Properties LockedOut,BadLogonCount,LastBadPasswordAttempt` | Not locked, no failed sign-ins | No compromise yet |
| 3 | Sign-ins | Entra sign-in logs for Dot, last 24 h | Nothing unusual | Attempt stopped at the helpdesk |

## 5. Root cause

Social engineering: urgency + authority + a reason why the normal check cannot
be done. No technical fault.

## 6. Resolution

No reset. Record a Security ticket (P2), tell Dot and the Operations Manager,
warn Finance (the caller knew the bank) and log the caller's number.

## 7. Verification

Dot confirms; her account shows no change, no new sign-ins.

## 8. Prevention

- [KB AD-001](../../06-helpdesk/accounts/kb-ad-001-forgotten-password.md): call back on the directory number, never tell a password, admin accounts never reset by phone.
- SSPR (M7) – a real Dot resets her own password with her Authenticator; there is no reason to phone IT for it.
- Awareness training includes helpdesk impersonation (BR-17).

## 9. Skills practised

- Saying "no" politely under pressure · Identity verification · Treating a phone call as a security event
