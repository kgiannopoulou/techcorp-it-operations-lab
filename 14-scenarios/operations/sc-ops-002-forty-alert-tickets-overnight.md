# SC-OPS-002: Forty alert tickets overnight for one printer

| Field | Value |
|---|---|
| Scenario ID | SC-OPS-002 |
| Category | Monitoring – alert handling |
| Difficulty | ⭐⭐ |
| Priority (if real) | P3 – printer; the noise is the problem |
| Status | Designed – the de-duplication rule itself is tested (`Operations.Tests.ps1`, live demo [MON-RPT-001](../../16-reports/monitoring/monitoring-demo.md)) |
| Lab | Zammad lab stack |

## 1. The report

Tuesday morning the queue has 40 new tickets *"PRN02 … is down"*, one every
five minutes since 18:40.

## 2. Environment / context

The monitor opens **one** ticket per outage: it finds the check's open
ticket by the `[MON-09]` prefix of the title. On Monday 18:35 the IT
Specialist was working the first ticket and renamed it to
*"Printer 2 offline – toner door"*.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – what goes wrong</summary>

Rename the open monitoring ticket so the title no longer starts with
`[MON-09]`. The next run finds no open ticket for MON-09 and opens a new one –
every five minutes, all night.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Pattern | Zammad search `tags:monitor` | 40 tickets, same check, every 5 min | Monitor, not 40 outages |
| 2 | Monitor log | `monitor-log.csv`, Action column | `Open` on every run since 18:40 | It never saw an open ticket |
| 3 | The first ticket | Ticket history | Title changed 18:35 | The rename broke the match |

## 5. Root cause

The de-duplication key (the title prefix) was edited by hand.

## 6. Resolution

Restore the `[MON-09]` prefix on the original ticket; merge the 39 copies into
it; the next run reports *still down – already open*.

## 7. Verification

Two more runs: no new tickets; `monitor-log.csv` shows `StillDown`.

## 8. Prevention

- Documented rule in MON-PRC-001: the `[MON-nn]` prefix is the key – add notes, never rename.
- Weekly task MT-W01 reviews monitor tickets for flapping and duplicates.

## 9. Skills practised

- Reading automation logs · Alert de-duplication · Zammad merge
