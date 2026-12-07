# Ticketing Process – From Report to Closure

| Field | Value |
|---|---|
| Document ID | HD-PRC-001 |
| Owner | IT Specialist |
| Status | Approved – exercised with 10 tickets in the lab helpdesk on 2026-12-07 ([report](../../16-reports/helpdesk/exercise-report.md)) |
| Last reviewed | 2026-12-07 |
| Related requirements | BR-19 (business-hours availability), BR-26 (identity checks before access changes), BR-32 (one IT person – simple, documented); SLAs from [it-responsibilities.md §5](../../00-company-overview/it-responsibilities.md#5-support-hours-priorities-and-slas) |

## Purpose

One process for every request and incident, so that nothing is lost, the most
urgent work is done first, every user hears back within the promised time,
and every solved problem makes the next one faster. TechCorp has one IT
person: the process must be light, but it may not be skipped – an
undocumented fix cannot be repeated, measured or handed over.

## 1. Scope and roles

| Role | Who | In this process |
|---|---|---|
| Requester | Any of the 20 employees | Reports, answers questions, confirms the fix |
| Agent (1st and 2nd line) | IT Specialist (Eren Yeager) | Triage, diagnosis, fix, communication, closure |
| Approver | Department manager / Operations Manager (Hange Zoe) | Approves software, access and changes |
| Major-incident lead | IT Specialist, CEO informed | P1 only – see §7 |
| 3rd line | Vendors ([it-responsibilities.md §6](../../00-company-overview/it-responsibilities.md#6-escalation-contacts-vendors)) | Hardware warranty, ISP, Microsoft, printer lease |

## 2. Intake – every request becomes a ticket

| Channel | How | Ticket created by |
|---|---|---|
| E-mail | `support@techcorp.example` | Zammad, automatically |
| Teams | *IT Help* channel or chat | Agent, within the response time |
| Phone (ext. 200) / walk-up | Security issues and "I cannot work at all" | Agent, **while** helping – the ticket is the work log |
| Web form | Zammad customer portal | Requester |

**Rule:** no ticket, no work – except a P1 or a security incident, where the
ticket is opened in parallel, not first. A walk-up fix still gets a ticket
afterwards (two minutes; it is the only record that the problem exists).

## 3. Ticket lifecycle

```mermaid
stateDiagram-v2
    [*] --> New: report received
    New --> Open: triaged, acknowledged (first response)
    Open --> PendingReminder: waiting for user / vendor / approval
    PendingReminder --> Open: reply or reminder date
    Open --> Resolved: fix applied and verified by IT
    Resolved --> Closed: user confirms / 3 working days without reply
    Resolved --> Open: user says it is not fixed
    Closed --> [*]
```

| State (Zammad) | Meaning | SLA clock |
|---|---|---|
| new | Not yet looked at | Running – first response due |
| open | IT is working on it | Running – resolution due |
| pending reminder | Waiting for someone else, with a date | Paused for solution time only when waiting for the user |
| pending close | Resolved, waiting for confirmation | Stopped |
| closed | Done | Stopped |

## 4. Triage – category and priority

Every ticket gets **one category** (the `Category` field, values from
[categories.csv](../ticketing-system/config/categories.csv)) and **one
priority** from the impact × urgency matrix. The matrix is implemented and
unit-tested in `Get-TcPriority` (TechCorp.Helpdesk module), so the scripts and
the people use the same rule.

| Impact ↓ / Urgency → | High – cannot work, no workaround | Medium – degraded or workaround | Low – request / question |
|---|---|---|---|
| **Company** – everyone, or a security incident | **P1** | P2 | P3 |
| **Department** – a team or a key person | P2 | P3 | P4 |
| **User** – one person | P3 | P3 | P4 |

- A confirmed **security incident** is at least P2 (suspicious e-mail that
  nobody clicked: P3).
- The requester's own priority is a hint, not the answer – ask the two
  questions: *"Can you work at all?"* and *"Is anyone else affected?"*
- Re-prioritise when the facts change (a P3 printer fault becomes P2 on payroll day).

## 5. SLAs and the business-hours clock

Targets from [it-responsibilities.md §5](../../00-company-overview/it-responsibilities.md#5-support-hours-priorities-and-slas),
as data in [priorities-slas.csv](../ticketing-system/config/priorities-slas.csv):

| Priority | First response | Resolution | Example |
|---|---|---|---|
| P1 – Critical | 15 min | 4 h | Internet down, ransomware |
| P2 – High | 1 h | 1 business day (9 h) | Finance share unavailable, CEO laptop dead |
| P3 – Normal | 4 business hours | 3 business days | Printer driver, Outlook slow |
| P4 – Low | 1 business day | 5 business days | New software, monitor arm |

The clock runs Mon–Fri 08:30–17:30 Europe/Athens and stops on Greek public
holidays ([business-hours.csv](../ticketing-system/config/business-hours.csv),
[public-holidays.csv](../ticketing-system/config/public-holidays.csv)). The
same calendar is loaded into Zammad and used by
`Get-TechCorpHelpdeskReport.ps1`; the two calculations are compared on every
report. **First response** = the first reply the user can see (phone call back,
portal or e-mail reply), not an internal note.

## 6. Troubleshooting method (10 steps)

Every incident is worked the same way; each step leaves a line in the work log
(an internal note), so the ticket shows *how* the answer was found.

| # | Step | Question to answer | Example (EX-05, S: drive) |
|---|---|---|---|
| 1 | **Identify** | What exactly is wrong, in the user's words? Error text, screenshot | "Windows cannot access \\\\corp…\\Company" |
| 2 | **Scope** | One user, one department, everyone? Since when? | STAFF and PRINTERS – everyone |
| 3 | **Recent change** | What changed just before? (change log, updates, moves) | Firewall alias edited last night |
| 4 | **Theory** | Most likely cause first, simplest test first | Path blocked, server up |
| 5 | **Test** | One test that proves or kills the theory | Port 445 from STAFF: filtered; from MGMT: open |
| 6 | **Plan** | Fix, its risk, rollback, approval if it is a change | Correct the alias; rollback = previous config |
| 7 | **Fix** | Apply one change at a time | `HOST_FS` = 10.10.30.20 |
| 8 | **Verify** | Same test as step 5, and from the user's side | Port 445 open; user reconnects S: |
| 9 | **Prevent** | Why could it happen? What stops a repeat? | Re-run the verification matrix after every firewall change |
| 10 | **Document** | Ticket resolution, KB article, scenario, change record | KB link + NET change note |

Never "try things" in production without writing them down: an undocumented
change during troubleshooting is the most common cause of the *next* incident.

## 7. Major incidents (P1)

A P1 is a company-wide outage or an active security incident. The IT
Specialist stops all other work.

| Minute | Action |
|---|---|
| 0 | Declare P1 in the ticket; tell the Operations Manager (phone) |
| 5 | First message to all staff – SMS / Teams if Teams works – canned response *Major incident update*: what is affected, what to do, next update time |
| 15 | First response SLA – the ticket shows the scope and the first diagnosis |
| every 30 | Update to all staff, even "no news" |
| Security? | Switch to the [incident response plan](../../08-cybersecurity/incident-response/incident-response-plan.md) – evidence before fixes |
| Vendor? | ISP / Microsoft ticket opened within 30 minutes, reference in our ticket |
| Fixed | Verify from a user's device, final message, ticket resolved |
| +2 business days | Short post-incident review in the ticket: timeline, cause, prevention, change record |

Out of hours there is no on-call: the CEO and Operations Manager have the IT
Specialist's mobile for P1 only (best effort).

## 8. Escalation

| Type | When | How |
|---|---|---|
| **Functional** (to a vendor) | Hardware fault under warranty, ISP line, Microsoft service incident, printer lease | Open the vendor case, put its number in the ticket, set *pending reminder* with the vendor's promised date |
| **Hierarchical** (to management) | SLA at risk, approval needed, a request against policy, a user disputes the priority | Operations Manager by Teams/phone, note in the ticket |
| **Security** | Anything that might be a compromise | Immediately – [phishing response](../../08-cybersecurity/phishing/phishing-response.md) or [IR plan](../../08-cybersecurity/incident-response/incident-response-plan.md) |

An SLA that will be missed is escalated **before** it is missed: tell the
requester the new expected time and why.

## 9. Communication

- Use the [canned responses](../ticketing-system/config/canned-responses.csv)
  as a starting point (text modules in Zammad: type `::` and the keyword), then
  personalise.
- Plain language, no jargon, say what the user must do (or not do).
- IT never asks for a password – not by phone, not by e-mail, not in a ticket.
- Identity check before any account change: call back on the number in the
  employee directory, or in person.

## 10. Resolution, closure and knowledge

1. Write the **resolution** as a public reply: what was wrong, what was done, what the user should check.
2. Write the **root cause** and the **verification** as an internal note.
3. Set *pending close*; the ticket closes after the user confirms, or after 3 working days without a reply.
4. Ask: *will this happen again?* If yes – write or update the
   [knowledge-base article](../knowledge-base.md); if it was a new kind of problem –
   add a [scenario](../../14-scenarios/scenario-index.md); if the fix changed the
   design – record a change (e.g. NET-CHG-003).
5. A problem that comes back three times in a month gets a **problem record**
   (a ticket of type *Problem*, linked to the incidents) – the fix is then the root cause, not the symptom.

## 11. Measures (monthly report)

| KPI | Target | Source |
|---|---|---|
| Tickets resolved within SLA | ≥ 90 % | `Get-TechCorpHelpdeskReport.ps1` |
| First responses within SLA | ≥ 95 % | same |
| Tickets per category | trend only – input for training and automation | same |
| Re-opened tickets | ≤ 5 % | Zammad report |
| User satisfaction (quarterly survey) | ≥ 4 / 5 | Forms survey |

## 12. Tooling

| What | Where |
|---|---|
| Helpdesk system (Zammad, lab stack) | [zammad.md](../ticketing-system/zammad.md) |
| Configuration as data | [ticketing-system/config](../ticketing-system/config/) |
| Build / exercise / report scripts | [07-powershell/helpdesk](../../07-powershell/helpdesk/) |
| Ticket record template (offline) | [ticket-template.md](../../15-documentation/templates/ticket-template.md) |
