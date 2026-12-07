# SC-OPS-003: SLA clocks ran over Epiphany

| Field | Value |
|---|---|
| Scenario ID | SC-OPS-003 |
| Category | Maintenance – calendar |
| Difficulty | ⭐ |
| Priority (if real) | P4 – reporting accuracy |
| Status | Simulated – `Get-TechCorpMaintenanceCalendar.ps1 -Year 2028` run on 2026-12-07 |
| Lab | Repository scripts |

## 1. The report

January report: three tickets "breached" their SLA on 6 January – a public
holiday on which nobody was supposed to be working.

## 2. Environment / context

The helpdesk SLA calendar and the maintenance calendar both read
[public-holidays.csv](../../06-helpdesk/ticketing-system/config/public-holidays.csv).
Greek holidays tied to Orthodox Easter move every year, so the list must be
extended each November (task MT-Y01).

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – what goes wrong</summary>

MT-Y01 was skipped: the file has no dates for the new year, so every day
except weekends counts as a business day.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Holiday list | `Get-TechCorpMaintenanceCalendar.ps1 -Year 2028 -Summary` | `FAIL Holiday list 2028: 0 public holidays … (MT-Y01)`, exit 2 | List not extended |
| 2 | SLA calendar | Zammad → Calendars → TechCorp Athens | No 2028 holidays | Clocks ran on holidays |

Actual output (2026-12-07):

```text
Check  : Holiday list
Target : 2028
Status : FAIL
Detail : 0 public holidays for 2028 in public-holidays.csv (Greece has 12-14; add them - MT-Y01)
```

## 5. Root cause

A yearly task with no reminder of its own.

## 6. Resolution

Add the year's holidays to the CSV, re-run `Initialize-TechCorpHelpdesk.ps1`
(it updates the calendar), recalculate the January report.

## 7. Verification

The calendar script passes for the year; `Get-TcTicketSla` gives the corrected due times.

## 8. Prevention

- MT-Y01 is in the [maintenance calendar](../../13-maintenance-calendar/README.md) for 15 November.
- The calendar script FAILs a year without holidays – run in CI every push.

## 9. Skills practised

- Data-driven calendars · Checking automation inputs, not only outputs
