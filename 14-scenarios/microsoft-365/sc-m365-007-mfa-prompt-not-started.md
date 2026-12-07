# SC-M365-007: "I got an MFA request I didn't start – I pressed Deny"

| Field | Value |
|---|---|
| Scenario ID | SC-M365-007 |
| Category | Microsoft 365 – identity / security |
| Difficulty | ⭐⭐ |
| Priority (if real) | P2 – security incident, one account (ticketing process: security ≥ P2) |
| Status | Designed – not yet performed in the lab tenant |
| Lab | Lab tenant |

## 1. The report

> *"My phone asked me to type a number for a sign-in at 23:10 last night. I wasn't doing anything, so I denied it. Then it asked again."* – Historia Reiss, HR Manager

## 2. Environment / context

Number matching is on (M365-CHG-004), so the user could not simply approve
the prompt – but **an MFA prompt means the password is already known**.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

From a lab VM with a VPN exit in Greece, sign in to `https://myapps.microsoft.com`
as the test user with her correct password, several times.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Sign-in logs for the user, last 24 h | *Entra → Sign-in logs* or `Get-MgAuditLogSignIn -Filter "userPrincipalName eq '…'"` | Interrupted sign-ins at 23:10, *MFA denied by user*, unknown IP, Greece (so CA004 did not block) | Password compromised |
| 2 | Was any attempt successful? | Same, *Status = Success* from that IP | None | Contained by MFA |
| 3 | Where did the password come from? | Ask; check [phishing reports](../../08-cybersecurity/phishing/) and `Get-TechCorpPhishingReport.ps1` | She entered it on a "payslip" page last week | Phishing (PB-01) |
| 4 | Persistence | Inbox rules, MFA methods registered, app consents | Nothing new | – |

## 5. Root cause

Password phished; MFA with number matching stopped the attacker at the second factor.

## 6. Resolution

1. Reset the password (SSPR from her own phone, or IT), **revoke sessions** (`Revoke-MgUserSignInSession`).
2. Check registered methods – remove anything she does not recognise.
3. Incident record per [PB-01](../../08-cybersecurity/incident-response/playbooks/pb-01-phishing-reported.md); block the sender/URL.
4. Offer a passkey (phishing-resistant) – HR handles personal data (BR-26).

## 7. Verification

No further prompts; sign-in logs show only her own sign-ins; the old password fails.

## 8. Prevention

- The ticket is the success story: *Deny + call IT* is exactly what the awareness programme teaches.
- Add the attacker IP range to a blocked named location if it repeats.
- Candidate: Entra ID P2 risk-based policies (*sign-in risk*) – not in Business Premium, noted for the budget.

## 9. Skills practised

- Reading interrupted sign-ins and the MFA result
- Treating an MFA prompt as evidence of a compromised password
- Session revocation and method review
