# Phishing Investigation Walkthrough – Four Reported Messages

| Field | Value |
|---|---|
| Document ID | SEC-REF-002 |
| Owner | IT Specialist |
| Status | Training material – synthetic messages, real analysis |
| Last reviewed | 2026-11-30 |
| Samples | [samples/](samples/) |

Practice for [phishing-response.md §2](phishing-response.md#2-triage-it-within-1-hour).
The four messages in [samples/](samples/) were written for this exercise:
every domain is under the reserved `.example` TLD and every IP is in a
documentation range (RFC 5737), so nothing in them points anywhere real. The
analysis below is the actual output of `Get-TechCorpPhishingReport.ps1` on
those files (the same run is a Pester test in CI), followed by the human
part of the triage. That part is an **exercise**: who reported what, the
recipient counts, clicks and phone calls are the scenario, not observations.

```powershell
./07-powershell/security/Get-TechCorpPhishingReport.ps1 -Path ./08-cybersecurity/phishing/samples -Now 2027-03-16
```

```text
PASS   NoIndicators   0  legit-001-supplier-order.eml
FAIL   Phishing      12  phish-001-password-expiry.eml
FAIL   Phishing       6  phish-002-ceo-payment-request.eml
FAIL   Phishing      10  phish-003-remittance-attachment.eml
4 message(s), 10 IOC(s) -> output/reports/phishing-2027-03-16.html
```

## 1. phish-001 – "ACTION REQUIRED: Your password expires today"

Reported by Sasha Blouse (HR & Office Coordinator), Mon 8 Mar 2027 11:20.

| Indicator | Weight | Detail |
|---|---:|---|
| LookalikeSender | 3 | `techc0rp.example` imitates `techcorp.example` (zero for o) |
| ReplyToMismatch | 2 | replies go to `helpdesk.verify@freemail.example`, not `techc0rp.example` |
| LinkTextMismatch | 3 | text shows `login.microsoftonline.com`, link goes to `login.micros0ftonline.example` |
| LookalikeLink | 3 | `login.micros0ftonline.example` imitates `microsoftonline.com` |
| UrgencyLanguage | 1 | password expires, verify your account, immediately, action required |
| **Score** | **12** | **Phishing** |

**The lesson of this one:** `spf=pass dkim=pass dmarc=pass`. The attacker
registered `techc0rp.example` and set up SPF and DKIM properly, so every
authentication check passes – for *their* domain. Authentication answers
"did this domain send it?", not "is this domain who it pretends to be?".

**Human check:** TechCorp's staff passwords never expire (user-accounts.md
§3), and IT never asks anyone to "verify" by link – two facts no filter
knows. Decision: **Phishing – credential harvesting**.

**Response:** *Real-time detections* shows the same message to 6 recipients; Safe Links
shows Sasha's click at 11:14 → the password was typed into the page → **PB-02** for
sasha.blouse (scenario [SC-SEC-001](../../14-scenarios/security/sc-sec-001-password-expiry-phish.md)).
Purge from all 6 mailboxes; block `techc0rp.example`, both sender addresses
and the URL; add `techc0rp.example` to the anti-phishing impersonation list.

## 2. phish-002 – "Confidential - payment today"

Sent to Dot Pixis (Finance Manager), Thu 11 Mar 2027 15:02.

| Indicator | Weight | Detail |
|---|---:|---|
| DisplayNameImpersonation | 3 | 'Erwin Smith' is a TechCorp employee, but the address is `erwin.smith.ceo@freemail.example` |
| ReplyToMismatch | 2 | replies go to `e.smith.office@quickmail.example`, not `freemail.example` |
| UrgencyLanguage | 1 | urgent, wire transfer, confidential, payment details |
| **Score** | **6** | **Phishing** |

**The lesson:** business e-mail compromise has **no link and no
attachment** – nothing for Safe Links or Safe Attachments to catch. The only
technical signals are the display name and the reply-to; the real defence is
the Finance rule "call back on a known number". Outlook's *External* tag
(exchange-online.md §3) is on the message – training should point at it.

**Human check:** Dot phoned Erwin's mobile: no such request. Decision:
**Phishing – CEO fraud (BEC)**, no money moved. Block both freemail
addresses; Teams post to Finance and Management; add the example to the
yearly training.

## 3. phish-003 – "Remittance advice 4471 - payment sent"

Sent to Nile Dok (Accountant), Tue 16 Mar 2027 09:48, quarantined by Defender.

| Indicator | Weight | Detail |
|---|---:|---|
| DmarcFail | 3 | `dmarc=fail` for `techcorp.example` |
| SpfFail | 2 | `spf=fail` from 192.0.2.150 |
| RiskyAttachment | 3 | `Remittance_Advice_4471.pdf.htm` (text/html) |
| DoubleExtension | 1 | `.pdf.htm` hides its real type – Windows hides the last extension |
| UrgencyLanguage | 1 | payment details |
| **Score** | **10** | **Phishing** |

**The lesson:** look at **both** `Authentication-Results` headers. The lower
one (`mx.vps-8812.hosting.example; spf=pass dkim=pass dmarc=pass`) was written
by the sender's own server and is worthless. Only the topmost one, added by
Exchange Online Protection, counts – and it says our own domain was spoofed
from a VPS. DMARC `p=quarantine` (exchange-online.md §2) is why it landed in
quarantine instead of the inbox. An `.htm` "remittance advice" is HTML
smuggling: opened locally, it builds a fake Microsoft sign-in page in the
browser, outside the reach of URL filters.

**Decision:** Phishing – credential harvesting via attachment. Keep in
quarantine (do not release), block the sending IP, confirm with Message trace
that no copy was delivered. Consider moving DMARC to `p=reject` once the
`dmarc@` reports show no legitimate failures for a month.

## 4. legit-001 – "Your order 7781 has been dispatched"

Reported by Sasha the same morning, after phish-001 – reasonable caution.
Score **0**: SPF/DKIM/DMARC pass for `papyrus-supplies.example`, the link
text and the link point to the same domain, no attachment, no pressure.
Office Coordinator did order paper and toner (purchase order in Finance).
Decision: **Legitimate** – reply to Sasha with thanks for reporting.

Not every report is phishing, and a quick "this one is fine, thanks for
checking" is what keeps people reporting.

## 5. What the script cannot see

| Gap | Why | Covered by |
|---|---|---|
| A compromised **real** supplier mailbox | Every technical check passes; only the request is unusual | Call-back rule, awareness training |
| QR codes in images ("quishing") | No URL in the text or HTML | Training; Defender for Office 365 image scanning |
| Links that turn malicious after delivery | The script sees the URL, not the page | Safe Links time-of-click check |
| Content of attachments | Only name and type are analysed | Safe Attachments detonation |

The indicators, weights and thresholds are unit tested in
[TechCorp.Security.Tests.ps1](../../07-powershell/tests/TechCorp.Security.Tests.ps1).
