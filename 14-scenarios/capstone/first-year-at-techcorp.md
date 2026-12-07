# Capstone: First Year at TechCorp – Scenario Week

| Field | Value |
|---|---|
| Scenario ID | SC-CAP-001 |
| Category | Capstone – everything at once |
| Difficulty | ⭐⭐⭐ |
| Status | Designed as a one-week exercise; the parts marked *performed* already have evidence, the rest run when the VirtualBox lab and lab tenant exist |
| Lab | Container network lab, Zammad, repository scripts; VirtualBox domain and lab tenant (pending) |

## Purpose

Real IT work does not arrive one topic at a time. This week replays the
first year of TechCorp after the move (Feb 2027 → Jan 2028) as five working
days of overlapping events, run **through the helpdesk** with the SLA clock
ticking. Each event is an existing scenario; the capstone tests the
prioritisation, communication and records around them.

## Rules of the week

- One person (me), business hours 08:30–17:30, every event is a Zammad ticket.
- Priorities from the impact × urgency matrix; a P1 interrupts everything.
- Every change goes through [change management](../../12-policies-procedures/change-management.md).
- The daily maintenance tasks (MT-D01 … D04) are done every morning **before** the events.
- At the end: the helpdesk report (SLA %), the monitor log and a one-page week report for the Operations Manager.

## The week

| Day | Time | Event | Scenario | Priority | Evidence so far |
|---|---|---|---|---|---|
| **Mon** – joiners and leavers | 09:00 | New Sales starter, no free licence | [SC-OPS-004](../operations/sc-ops-004-new-starter-no-licence-left.md) | P3 | Simulated (licence check) |
| | 10:30 | Visitors' phones get no Wi-Fi address | [SC-NET-006](../networking/sc-net-006-guest-dhcp-pool-exhausted.md) | P3 | **Performed** – container lab |
| | 15:00 | Account Executive leaves today 17:30 | [Offboarding](../../12-policies-procedures/offboarding.md), [SC-PS-003](../automation/sc-ps-003-leaver-script-stopped.md) | P3 | Script tested (mocks) |
| **Tue** – security | 08:45 | "Your password expires" e-mail reported by Sasha | [SC-SEC-001](../security/sc-sec-001-password-expiry-phish.md) | P2 | Phishing triage script run on the sample (CI) |
| | 11:00 | MFA prompt the user did not start | [SC-M365-007](../microsoft-365/sc-m365-007-mfa-prompt-not-started.md) | P1 | Designed |
| | 14:00 | ASR blocks a Finance macro at month-end | [SC-SEC-003](../security/sc-sec-003-asr-blocks-finance-macro.md) | P2 | Designed |
| **Wed** – outage | 13:05 | Internet down for everyone; 14 tickets | [SC-NET-008](../networking/sc-net-008-internet-down-nat.md) + [SC-HD-001](../helpdesk/sc-hd-001-outage-fourteen-tickets.md) | P1 | **Performed** – container lab + helpdesk exercise EX-06 |
| | 15:30 | Monitor ticket for TC-FS01 SMB | [Monitoring demo](../../16-reports/monitoring/monitoring-demo.md), [SC-NET-007](../networking/sc-net-007-file-server-alias-typo.md) | P2 | **Performed** – monitor vs Zammad, container lab |
| **Thu** – data | 09:15 | Budget workbook saved over | [SC-BCK-001](../backup/sc-bck-001-budget-saved-over.md) | P2 | Restore path exercised by the automated drill (FS-03) |
| | 11:00 | Restore test due (MT-Q01): last night's backup "green" but restores nothing | [SC-BCK-002](../backup/sc-bck-002-green-backup-empty-restore.md) | P2 | Designed |
| | 16:00 | Laptop lost on the metro | [SC-SEC-004](../security/sc-sec-004-laptop-lost-on-metro.md) | P1 | Designed |
| **Fri** – planning | 09:00 | Laptop dead, warranty ended last month | [SC-OPS-005](../operations/sc-ops-005-laptop-dies-out-of-warranty.md) | P3 | Designed |
| | 11:00 | Next year: holidays, licences true-up, refresh budget | [SC-OPS-003](../operations/sc-ops-003-no-holidays-for-next-year.md), [licence report](../../16-reports/assets/licence-report.md) | P4 | Simulated (scripts) |
| | 15:00 | Week report to the Operations Manager | – | – | – |

## What "passed" means

| Measure | Target |
|---|---|
| Tickets within SLA | ≥ 90 % (the helpdesk KPI) |
| P1 first update to all staff | ≤ 5 minutes after triage |
| Same-day leaver access removal | 100 % (BR-10) |
| Changes with a record and rollback | 100 % |
| Daily checks done before 09:30 | 5 / 5 |

## Expected lessons

The single IT person's constraint (BR-32) is the real subject: P1s on Tuesday
and Thursday push P3 work into the next day, so the week shows whether the
SLAs, the automation and the calendar leave enough slack – and what to hand
to a managed service if they do not.
