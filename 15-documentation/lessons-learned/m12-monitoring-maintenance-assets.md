# Lessons Learned: Milestone 12 – Monitoring, Maintenance and Asset Management

| Field | Value |
|---|---|
| Document ID | DOC-LL-009 |
| Related phase / scenario | Phase 11 (M12), SC-OPS-001 … SC-OPS-005 |
| Date | 2026-12-07 |

## What happened

Turned "keep it running" into data and scripts: ten availability checks
that open and close helpdesk tickets, 24 recurring tasks that become a dated
calendar, and a licence register whose demand is computed from the people
and hardware data. The monitor's full cycle (outage → one ticket → no
duplicate → closed on recovery) was **performed against the real lab
helpdesk**; the office checks themselves wait for the office.

## What went well

- Linking each check to a priority, a helpdesk group and a KB article meant
  an alert arrives as a ticket someone can act on, not as a red light.
- Expressing tasks as rules (`PatchTuesday+2`, `M1-15`, `MM-DD`) instead of a
  hand-written calendar: next year's calendar is one command, and holidays
  are handled once, in the same list the SLA clock uses.
- Computing licence demand (`employees`, `virtual-servers/2`, `tier:Creative`)
  instead of typing "20": a new starter or a fifth VM shows up as a FAIL by
  itself (SC-OPS-004).

## What went wrong / was harder than expected

| Problem | Found when | Change |
|---|---|---|
| The first live demo logged *"One or more errors occurred"* for a refused port | Reading the run log | .NET wraps the socket error in an AggregateException; the module reports `GetBaseException().Message`. The demo was repeated so the evidence shows the real error |
| Licence report showed `7.684 EUR` | Running on this PC (Greek culture) | Numbers in reports are formatted with the invariant culture |
| The Pester mock saw the script's own `$zammad` variable | First test run | The mock's in-memory helpdesk is `$fakeZammad` – mocks run in the caller's scope chain |
| `[Globalization.ISOWeek]` does not exist in Windows PowerShell 5.1 | Writing the workload check | Weeks are keyed by their Monday date instead |
| Monitoring from a VM on the host it monitors | Designing MON-PRC-001 | An external uptime check and device e-mails are the second line (SC-OPS-001) |
| The de-duplication key is a ticket title a person can edit | Thinking through SC-OPS-002 | Rule "never rename a monitoring ticket" + weekly review of monitor tickets |

## What I learned (technical)

- A monitor needs state (is there an open ticket?) to avoid alert storms;
  the helpdesk itself can be that state.
- Retries and a timeout per check decide the difference between a lost
  packet and an outage.
- Licensing metrics differ: per user, per device, per core with VM rights –
  Windows Server Standard covers two VMs per fully licensed host.
- A calendar is only correct if its inputs are maintained – the yearly
  holiday task is itself on the calendar, and the script fails without it.

## What I will do differently

| Action | Where it is documented | Done |
|---|---|---|
| Monitor demo against the real helpdesk | 16-reports/monitoring/monitoring-demo.md | ☑ |
| Calendar and licence report re-run in CI | docs-ci.yml | ☑ |
| Run MON-01 … MON-10 in the VirtualBox lab | 10-monitoring-maintenance/README.md | ☐ |
| Availability % per service from monitor-log.csv in the monthly report | 10-monitoring-maintenance/README.md §5 | ☐ |
