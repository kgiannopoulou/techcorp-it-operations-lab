# Phishing: Reporting, Triage and Response

| Field | Value |
|---|---|
| Document ID | SEC-PRC-004 |
| Owner | IT Specialist |
| Status | Draft – becomes Approved after the first lab run with the GoPhish simulation |
| Last reviewed | 2026-11-30 |
| Related requirements | BR-17, BR-26 |
| Playbook | [PB-01 Phishing reported](../incident-response/playbooks/pb-01-phishing-reported.md) |

## Purpose

Every suspicious message a user reports gets a decision within **one
working hour** (P2), and a message that reached several people is removed
from every mailbox – not just the reporter's.

## 1. How users report

| Situation | What the user does |
|---|---|
| Suspicious mail, nothing clicked | **Report → Report phishing** in Outlook / OWA. It goes to Microsoft and to `phishing@` (SEC-CHG-005). Then delete it |
| Clicked a link, **did not** type anything | Report it **and** call IT (ext. 200) – the laptop gets a Defender quick scan |
| Typed a password or approved an MFA prompt | **Call IT immediately**, don't wait for an e-mail answer → [PB-02](../incident-response/playbooks/pb-02-compromised-account.md) |
| Opened an attachment | Call IT, unplug the network cable / turn Wi-Fi off → [PB-03](../incident-response/playbooks/pb-03-malware-detected.md) |
| A request to pay or change bank details | Phone the requester on a **known** number before doing anything (Finance rule, [awareness-training.md](awareness-training.md)) |

Nobody is blamed for reporting – including for reporting late. The thank-you
reply is part of the procedure.

## 2. Triage (IT, within 1 hour)

1. Open `phishing@` in OWA. **Never click links or open attachments** in the
   reported message.
2. Download the message as `.eml` to `C:\Triage\` on the admin PC and run:

   ```powershell
   .\Get-TechCorpPhishingReport.ps1 -Path C:\Triage -OutputFolder \\TC-FS01\IT$\Security\Phishing
   ```

   The script reads the headers, SPF/DKIM/DMARC from the **topmost**
   `Authentication-Results`, the sender IP, links (and the text they hide
   behind), attachments and wording, and gives a score: **≥ 5 Phishing**,
   **2–4 Suspicious**, **0–1 NoIndicators**, plus an IOC list.
3. **Read the report and the message yourself.** The script finds technical
   indicators; it does not know that "Erwin" never e-mails Finance about
   payments, or that the supplier did change banks last month. Decide:

   | Decision | When |
   |---|---|
   | **Phishing** | Credential harvesting, malware, impersonation, payment fraud |
   | **Spam / marketing** | Unwanted but harmless – *Report junk*, no further action |
   | **Legitimate** | Release / reply to the user; if the filter got it wrong, submit as *not junk* in *Submissions* |

4. Record the decision on the helpdesk ticket (category *Security – phishing*).

A worked example of all four sample messages is in
[phishing-investigation-walkthrough.md](phishing-investigation-walkthrough.md).

## 3. Response to a confirmed phishing message

| # | Step | How |
|---|---|---|
| 1 | **Who else got it?** | Defender portal → *Email & collaboration → Explorer / Real-time detections* (Defender for Office 365 P1), filter on sender or subject; or message trace in the Exchange admin center |
| 2 | **Did anyone click?** | Same view → *URL clicks* tab (Safe Links click data) |
| 3 | **Remove it everywhere** | Purview → *Content search* (sender + subject + date), then `New-ComplianceSearchAction -SearchName <name> -Purge -PurgeType SoftDelete` – role group *TC-Phishing-Response* (SEC-CHG-002). Max. 10 items per mailbox per action |
| 4 | **Block** | Defender portal → *Policies → Tenant Allow/Block Lists*: sender addresses/domains and URLs from the IOC CSV. Lookalike domain → also *Impersonation protection* in the anti-phishing policy |
| 5 | **Clicked or typed?** | Typed credentials / approved MFA → PB-02 now. Opened an attachment → PB-03 |
| 6 | **Tell people** | One short Teams post in *TechCorp – General* with a screenshot (links blurred): "If you got this, it's already removed; if you clicked, call IT" |
| 7 | **Close** | Ticket: decision, recipients, clicks, actions, IOCs. If it reached > 5 people or anyone typed a password → incident record in [16-reports](../../16-reports/) |

## 4. Reading headers by hand

When the script is not available, or to check its result:

| Header | Question | Red flag |
|---|---|---|
| `From` | Who does it claim to be? | Employee's name with an outside address; `techc0rp`, `techcorp-support` |
| `Reply-To` | Where do replies go? | A different domain from `From` – classic CEO fraud |
| `Return-Path` | Envelope sender (bounces) | Unrelated bulk-mail domain (only a weak signal – mailing services do this legitimately) |
| `Authentication-Results` (top one) | Did SPF/DKIM/DMARC pass for the `From` domain? | `dmarc=fail` for **our own** domain = spoofed. But `pass` only means "the sender owns *that* domain" – a lookalike domain passes |
| `Received` (read bottom → top) | Which server handed it to Microsoft? | First external hop from a VPS / residential range; a second `Authentication-Results` lower down is written by the sender and proves nothing |
| Links | Where does it really go? | Visible text shows one domain, `href` another |

Tools: Microsoft *Message Header Analyzer* (mha.azurewebsites.net) for
pasting headers; never upload attachments of messages that may contain client
data to public sandboxes.

## 5. Metrics (monthly report, M12)

Reports received · confirmed phishing · median time to decision · users who
clicked · simulation click rate (awareness-training.md).
