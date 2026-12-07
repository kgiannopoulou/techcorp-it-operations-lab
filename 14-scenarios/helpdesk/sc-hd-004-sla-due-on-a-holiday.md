# SC-HD-004: The SLA clock ran on a public holiday

| Field | Value |
|---|---|
| Scenario ID | SC-HD-004 |
| Category | Helpdesk process – SLA calendar maintenance |
| Difficulty | ⭐ |
| Priority (if real) | P4 |
| Status | Designed – calendar behaviour unit-tested (`Add-TcBusinessMinutes` over Christmas); **not yet performed for 2028** |
| Lab | `public-holidays.csv` → `Initialize-TechCorpHelpdesk.ps1` |

## 1. The report

> *"Three tickets escalated on 6 January 2028 – it was Epiphany, the office was closed!"*

## 2. Environment / context

The helpdesk calendar is built from
[public-holidays.csv](../../06-helpdesk/ticketing-system/config/public-holidays.csv),
which was filled in for Dec 2026 – Dec 2027 only. Greek Orthodox Easter moves
every year, so the list cannot be copied forward.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

Create a P3 ticket on Wednesday 5 Jan 2028 at 16:00 with no 2028 holidays in
the calendar: Zammad expects the first response on Thursday 6 January (Epiphany) at 11:00.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | SLA due time | Ticket sidebar | Due 6 Jan 2028 11:00 | The calendar thinks 6 Jan is a working day |
| 2 | Calendar | *Settings → Calendars → TechCorp Athens* | No 2028 holidays | Data missing |
| 3 | Module | `Add-TcBusinessMinutes -Start '2028-01-05 16:00' -Minutes 240` | Same 6 Jan result | Both read the same CSV |

## 5. Root cause

Holidays are data with an expiry date; nobody added next year's.

## 6. Resolution

Add the 2028 Greek public holidays (incl. Clean Monday, Orthodox Good
Friday/Easter Monday, Whit Monday from that year's Easter date) to the CSV,
commit, re-run `Initialize-TechCorpHelpdesk.ps1`; the ticket's due time moves
to Friday 7 January 2028 11:00.

## 7. Verification

The ticket shows the new due time; a unit test with a 2028 date passes.

## 8. Prevention

Yearly task in the [maintenance calendar](../../13-maintenance-calendar/README.md):
*"Add next year's public holidays to the helpdesk calendar"* (every November).

## 9. Skills practised

- Configuration as data · Calendar-aware SLA logic · Turning a one-off fix into a recurring task
