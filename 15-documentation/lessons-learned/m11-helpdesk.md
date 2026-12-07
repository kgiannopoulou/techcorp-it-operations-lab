# Lessons Learned: Milestone 11 – Helpdesk

| Field | Value |
|---|---|
| Document ID | DOC-LL-007 |
| Related phase / scenario | Phase 8 (M11), SC-HD-001 … SC-HD-005, exercise tickets EX-01 … EX-10 |
| Date | 2026-12-07 |

## What happened

Built the helpdesk the way the rest of the lab is built – as code and data:
a ticketing process with an impact × urgency matrix and business-hours SLAs,
ten first-line knowledge-base articles, request forms, and a real ticketing
system (Zammad in Docker) that is configured **entirely from CSV files** by
a PowerShell script. Ten exercise tickets – each one recording technical work
really performed elsewhere in the lab (container network lab, restore drill,
phishing triage) – were worked through the process and measured against
their SLAs by two independent clocks.

## What went well

- **Configuration as data** paid off at once: the helpdesk was rebuilt from
  nothing (`docker compose down -v`, bootstrap, initialise, exercise, report)
  and produced the same result – the build procedure is proven, not just written.
- **Two SLA clocks** – Zammad's and the unit-tested module's – agree on every
  ticket. A disagreement would mean either the calendar data or one of the
  calculations is wrong; the report fails if they differ.
- Linking every exercise ticket to the evidence of the work it records keeps
  the helpdesk honest: no ticket claims a fix that was not done.

## What went wrong / was harder than expected

| Problem | Found when | Change |
|---|---|---|
| Every ticket closed without a *first response* | First exercise run | Zammad counts replies on a communication channel (phone/web/e-mail), not *notes* – the acknowledgement is now sent on the user's channel |
| `403 Forbidden` creating a ticket | First exercise run | New groups do not give the agent access automatically – the initialise script grants full access to every helpdesk group |
| `502 Bad Gateway` halfway through the first build | Creating the *Category* field | A custom field is a database migration that restarts Zammad – the step runs last and the script waits for the API |
| A list of objects arrived as one object (PS 5.1) | Looking up the category field | `Invoke-RestMethod` in Windows PowerShell 5.1 emits a JSON array as one item – the wrapper now re-emits it |
| Re-runs always "updated" some customers | Idempotency check | Zammad stores notes HTML-escaped (`&amp;`) – values are decoded before comparing |
| The first holiday example in the build guide was wrong by 30 minutes | Writing the unit tests | Examples in documentation are now copied from test cases, not worked out by hand |
| Clean rebuild crashed: *property 'name' cannot be found* | Second rebuild from an empty Zammad | A PowerShell function that returns an empty list gives its caller `$null` – every list fetch is now wrapped in `@(...)` and the mock in the tests starts from an empty helpdesk |
| `-WhatIf` planned to grant agent access that already existed | Reviewing the dry-run output | `ForEach-Object Name` (member form) calls *ShouldProcess*, so under `-WhatIf` it returns nothing. Replaced everywhere (also in the backup and joiner scripts) and a standards test now forbids it |
| CI failed on Windows PowerShell 5.1 only | First push | `.Count` on a single object and `@()` around a generic `List` behave differently in 5.1 – the tests now wrap results in `@()` and use `.ToArray()` |

## What I learned (technical)

- An SLA is only as good as its calendar: business hours, time zone (with
  daylight saving) and public holidays – and Greek Orthodox Easter moves every
  year, so the holiday list is a yearly maintenance task (SC-HD-004).
- First response means *the user heard from us*. Internal notes, however
  useful, do not stop the clock.
- The ticket is the work log. Recording a walk-up fix days later makes a fast
  helpdesk look slow (SC-HD-002) – the KPI measures the records.
- Priority is impact × urgency, not the requester's job title (SC-HD-005); a
  security incident is never below P2.

## What I will do differently

| Action | Where it is documented | Done |
|---|---|---|
| Helpdesk built and exercised from the repository | zammad.md, exercise report | ☑ |
| Offline re-check of the helpdesk evidence in CI | docs-ci.yml | ☑ |
| Add next year's public holidays every November | Maintenance calendar (M12) | ☐ |
| Monitoring opens tickets automatically for outages (SC-HD-001) | M12 monitoring | ☐ |
| Connect the `support@` mailbox as the e-mail channel | Lab tenant (pending) | ☐ |
| Role-play SC-HD-003 and SC-HD-005 with a colleague | Scenario files | ☐ |
