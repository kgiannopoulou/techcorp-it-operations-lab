# Security Awareness Training and Phishing Simulation

| Field | Value |
|---|---|
| Document ID | SEC-PRC-005 |
| Owner | IT Specialist (delivery), HR Manager (attendance records) |
| Status | Draft – first session at the office move (Feb 2027) |
| Last reviewed | 2026-11-30 |
| Related requirements | BR-17, BR-29 |

## 1. Programme

| When | Who | What | Length |
|---|---|---|---|
| Day 1 (onboarding) | Every new starter | AUP signature (BR-29), passwords + MFA, how to report (Report button, ext. 200), the call-back rule | 30 min with IT |
| Yearly (January) | Everyone | Refresher with this year's real examples (anonymised), quiz | 45 min, in person |
| Twice a year | Everyone | Phishing simulation (§3) | – |
| After an incident | Affected team | 15-minute "what happened, what to look for" | 15 min |
| Yearly | Finance + Management | Payment fraud / CEO fraud: call-back rule, bank-detail changes | 30 min |

HR records attendance in the employee file; the IT Specialist keeps the
slides and quiz in `\\TC-FS01\IT$\Awareness`.

## 2. Five rules everybody learns

1. **Report, don't delete.** The Report button helps everyone; reporting late is still better than never.
2. **IT never asks for your password** – not by e-mail, not by phone, not in Teams.
3. **Approve only MFA prompts you started.** An unexpected prompt means someone has your password – deny it and call IT.
4. **Money and bank details are confirmed by phone**, on a number you already have – never the one in the e-mail.
5. **Check the sender, not the name.** The *External* tag on a message "from the CEO" is the clue.

## 3. Phishing simulation (SEC-CHG-004)

Microsoft's Attack simulation training needs Defender for Office 365 Plan 2;
Business Premium includes Plan 1. Instead:

| Item | Choice |
|---|---|
| Tool | **GoPhish** (open source) on a lab VM in VLAN 30 |
| Approval | Written approval from the CEO and Operations Manager **before each campaign**; HR informed; scope = staff mailboxes only |
| Delivery | Advanced delivery policy in Defender (*third-party phishing simulations*) for the GoPhish sending IP and domain, so the real filters do not interfere |
| Templates | Based on the walkthrough samples (password expiry, shared document) – never fake HR, payroll or bonus messages (unfair, damages trust) |
| Landing page | Teaching page "This was a TechCorp training exercise – here are the 3 clues" – no credentials are stored |
| Results | Aggregated per department only; nobody is named or punished |

Target: click rate under 10 %, report rate above 50 % by the second year.

## 4. Evidence

Attendance list per session, campaign approval e-mails, aggregated
simulation results → `16-reports/` once the first session has been held.
Nothing has been run yet.
