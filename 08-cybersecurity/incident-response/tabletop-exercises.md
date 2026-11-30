# Tabletop Exercises

| Field | Value |
|---|---|
| Document ID | SEC-PRC-006 |
| Owner | IT Specialist (facilitator), Operations Manager (sponsor) |
| Status | Designed – **none held yet** |
| Last reviewed | 2026-11-30 |
| Related requirements | BR-26; CIS Control 17 |

A tabletop is a 60-minute meeting in which the incident roles walk through a
scenario on paper. It tests the plan and the people, not the technology, and
costs nothing. One per year, in the first quarter, plus one after any SEV-1.

## How to run one

1. Participants: incident lead, decision maker, executive, the department in the scenario (5–6 people).
2. The facilitator reads one *inject* at a time; the group says what they do, who does it, with what.
3. A scribe records decisions and every "we don't know / we don't have that".
4. Last 10 minutes: three things that went well, three gaps, owners and dates → lessons learned.

## TT-01: "The CEO's urgent payment" (BEC)

| Inject | Information | Questions for the group |
|---|---|---|
| 1 | Thu 15:02 – Dot (Finance) receives "Confidential – payment today" from "Erwin Smith" (phish-002 sample) | What should Dot do? Who gets a phone call? |
| 2 | Dot had already transferred €18,400 at 15:20 before calling | Who calls the bank, how fast, with what information? Who else is told? |
| 3 | 16:00 – Erwin's real mailbox shows a sign-in from abroad last week | Is this now PB-02 too? Severity? |
| 4 | Friday – a client says they received an invoice with new bank details from Erwin | Client communication, GDPR, police, insurance? |

## TT-02: "Saturday night in Domain Admins"

Based on the sample week of events (SC-SEC-006).

| Inject | Information | Questions |
|---|---|---|
| 1 | Monday 08:30 – the daily event review shows: Administrator signed in to TC-DC02 Sat 02:09 over VPN, Bertolt Hoover added to Domain Admins 02:13, Security log cleared 02:20, PsExec service on TC-FS01 02:31 | Severity? Who is called first? What do you **not** do yet? |
| 2 | Nobody at TechCorp used the Administrator account; the VPN account was `bertolt.hoover` | Contain what, in which order? Who can still be trusted to do it? |
| 3 | The external partner can come on Tuesday | What happens until then? |
| 4 | TC-FS01 Sales share shows files renamed `.locked` | Switch to PB-04? |

## TT-03: "The laptop on the metro"

| Inject | Information | Questions |
|---|---|---|
| 1 | Sun 21:40 – Reiner texts the IT mobile: the laptop bag was stolen on the metro | What can be done on a Sunday, by whom, from where? |
| 2 | The laptop was signed in, lid closed (sleep), no PIN written down | BitLocker in sleep – what protects the data? Notification needed? |
| 3 | The bag also contained a printed client price list | Is this a personal-data breach? |

## Record

| Exercise | Date held | Participants | Gaps found | Report |
|---|---|---|---|---|
| TT-01 | – | – | – | – |
| TT-02 | – | – | – | – |
| TT-03 | – | – | – | – |
