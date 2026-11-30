# SC-SEC-001: "I clicked the password link – and now my colleagues got an invoice from me"

| Field | Value |
|---|---|
| Scenario ID | SC-SEC-001 |
| Category | Security – phishing / compromised account |
| Difficulty | ⭐⭐ |
| Priority (if real) | P1 – SEV-2: account in an attacker's hands |
| Status | Designed – expected investigation written; **not yet performed in the lab** (evidence pending) |
| Lab | Lab tenant (two test users), TC-DC01, TC-SYNC01; phish-001 sample delivered with GoPhish |

## 1. The report

> *"This morning I got a mail that my password expires today. I clicked and typed my password, it said 'verified'. Now Historia asks why I sent an invoice."* – Sasha Blouse, HR & Office Coordinator (phone, 11:40)

## 2. Environment / context

Sasha uses TC-LT-007, MFA via Microsoft Authenticator (security defaults, M6).
The MFA prompt was approved "because it came right after typing the password".
The message is [phish-001](../../08-cybersecurity/phishing/samples/phish-001-password-expiry.eml).

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

GoPhish sends phish-001 to the lab user; the landing page is an
adversary-in-the-middle **simulation** that only records that the form was
submitted. Then, signed in as the lab user from a second browser profile
(the "attacker"), create an inbox rule named `.` that forwards mail
containing "invoice" to an external lab mailbox and moves it to *RSS Feeds*,
set mailbox forwarding, and send one mail with a fake invoice link to a
colleague test account.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Is the mail phishing? | `Get-TechCorpPhishingReport.ps1` on the `.eml` | Score 12: lookalike `techc0rp`, link text ≠ link, reply-to elsewhere | Phishing although SPF/DKIM/DMARC **pass** |
| 2 | Contain first | `Invoke-TechCorpAccountContainment.ps1 -Identity sasha.blouse -Ticket INC-2027-0003 -IncludeCloud -SyncServer TC-SYNC01` | Evidence saved; sessions revoked; disabled; rule `.` removed (forward external, RSS Feeds, filter "invoice", meaningless name); forwarding cleared | Attacker is out |
| 3 | When did the attacker get in, from where? | Evidence `SignIns`, Entra sign-in logs | Sign-in 11:15 from a foreign IP, *Non-interactive* token use afterwards | Token theft – a password reset alone would not have stopped it |
| 4 | Extra MFA method? | Evidence `MfaMethods` | A second Authenticator registration Sasha does not recognise | Delete it |
| 5 | What was sent? | Message trace, Sasha, last 24 h | 1 mail to Historia with an invoice link | PB-01 for that message |
| 6 | Who else got phish-001? | Defender *Real-time detections* | 6 recipients, 1 click (Sasha) | Purge from all mailboxes |

## 5. Root cause

A convincing credential-phishing page from a lookalike domain, and an MFA
prompt approved because it arrived at the expected moment – MFA with
push approval does not stop an adversary-in-the-middle page.

## 6. Resolution

1. Containment script (step 2), then MFA method deleted, Sasha's sign-in reset in person.
2. PB-01 for phish-001 and for the internal invoice mail: purge, block `techc0rp.example`, Teams post.
3. GDPR: mailbox contents read by the attacker? Purview audit (MailItemsAccessed) → breach register entry; notification decision with the DPO service.

## 7. Verification

Sign-ins for 7 days only from the office and Sasha's home IP; no inbox rules
except Sasha's own; `Get-Mailbox sasha.blouse | Select ForwardingSmtpAddress` empty;
the containment step table has no *Failed* rows.

## 8. Prevention

- M7: Conditional Access + **phishing-resistant MFA** (passkeys / number matching with location), token protection where available.
- Impersonation protection for `techcorp.example` lookalikes; awareness example for the yearly session.
- Alert on new inbox rules that forward externally (Defender alert policy).

## 9. Skills practised

- Header analysis, lookalike domains, why DMARC pass ≠ safe
- Session revocation vs password reset; evidence before cleanup
- Attacker persistence: inbox rules, forwarding, MFA methods

## 10. Related

- [PB-02](../../08-cybersecurity/incident-response/playbooks/pb-02-compromised-account.md) · [walkthrough §1](../../08-cybersecurity/phishing/phishing-investigation-walkthrough.md#1-phish-001--action-required-your-password-expires-today) · [Invoke-TechCorpAccountContainment.ps1](../../07-powershell/security/Invoke-TechCorpAccountContainment.ps1)
