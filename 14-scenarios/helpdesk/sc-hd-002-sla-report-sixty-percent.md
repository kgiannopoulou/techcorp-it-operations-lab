# SC-HD-002: "Only 60 % within SLA – but I fixed everything the same day"

| Field | Value |
|---|---|
| Scenario ID | SC-HD-002 |
| Category | Helpdesk process – SLA reporting |
| Difficulty | ⭐⭐ |
| Priority (if real) | P4 – internal reporting |
| Status | Designed – the SLA arithmetic is unit-tested (`Get-TcTicketSla`, `Get-TcBusinessMinutes`); **not yet performed with a month of real tickets** |
| Lab | `Get-TechCorpHelpdeskReport.ps1 -InputCsv` on an edited export |

## 1. The report

> *"Your monthly report says only 60 % of tickets were resolved within SLA.
> People tell me IT is fast. Which is true?"* – Hange Zoe, Operations Manager

## 2. Environment / context

Busy week: most walk-up and phone requests were fixed on the spot, and the
tickets were typed in on Friday afternoon "to catch up".

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – what goes wrong</summary>

In an export, move `CreatedUtc` of five P3/P4 tickets to Monday morning and
their `FirstResponseUtc`/`ClosedUtc` to Friday 16:00 – the times when they
were *typed*, not when the work was done. Re-run the report.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Which tickets breached | Report – *Tickets* table, `Status = Breached` | All created by IT, channel walk-up/phone | Not random |
| 2 | Timeline of one ticket | Zammad ticket history | Created Monday by the agent, first reply Friday | Reply recorded 4 days after the work |
| 3 | Clocks | Report header *SLA clocks agree* | Zammad and the module agree | The arithmetic is right – the data is wrong |

## 5. Root cause

The tickets were created when the call came in but the replies were recorded
days later; the SLA measures what is recorded. The work was fast, the
**records** were late.

## 6. Resolution

For the report: add a note to the month and correct nothing (the history is
the record). For the process: record the acknowledgement while helping – a
walk-up gets its ticket and the first reply in the same two minutes.

## 7. Verification

Next month's report: walk-up/phone tickets show first responses within
minutes; within-SLA ≥ 90 %.

## 8. Prevention

- Ticketing process §2: *the ticket is the work log* for phone and walk-up work.
- The daily check (M12 maintenance calendar) lists tickets open > 1 business day without a public reply.

## 9. Skills practised

- Reading a KPI critically · Separating a measurement error from a performance problem · Business-hours SLA arithmetic
