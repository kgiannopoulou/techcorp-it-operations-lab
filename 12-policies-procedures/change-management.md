# Change Management

| Field | Value |
|---|---|
| Document ID | POL-PRC-004 |
| Owner | IT Specialist (approval: Operations Manager) |
| Status | Approved |
| Last reviewed | 2026-12-07 |
| Related requirements | BR-19, BR-32, BR-33 |

With one IT person, nobody else checks the work. A light change process is
the second pair of eyes: think before, tell people, be able to go back.

## Change types

| Type | Examples | Approval | Notice |
|---|---|---|---|
| **Standard** – pre-approved, low risk, has a procedure | New starter, password reset, monthly patching per the calendar, adding a member to a group with owner approval | None beyond the ticket | As in the calendar |
| **Normal** – anything else that can affect users | New GPO or Intune profile, firewall rule, Conditional Access policy, firmware, new server role | Operations Manager, in the ticket, before the change | All staff for user-visible changes (3 days for network) |
| **Emergency** – exploited vulnerability, P1 fix | Block an attacker, emergency patch | Operations Manager by phone; record afterwards | As soon as possible |

## Change record

Every normal and emergency change gets an ID `<AREA>-CHG-NNN` (e.g.
`M365-CHG-002`, `SEC-CHG-001`) and is recorded in the **"Design changes"**
section of the area's README with: what and why, risk, the test (lab, CI or
report-only), the window, the rollback, and the result. The repository's git
history is the audit trail; the ticket links to the commit.

## Rules

1. **Test first** – lab, CI, `-WhatIf`, report-only (Conditional Access) or a pilot ring.
2. **One change at a time** – never two DCs, never two unrelated changes in one window ([maintenance calendar §3](../13-maintenance-calendar/README.md#3-change-windows)).
3. **Rollback ready** – written down before starting; for data changes a backup checked that morning.
4. **Verify** – the daily check / monitor is green afterwards; then close the change.
5. **Freeze** – no normal changes in the two weeks before the office move (BR-33) or on the last working day before a holiday.
