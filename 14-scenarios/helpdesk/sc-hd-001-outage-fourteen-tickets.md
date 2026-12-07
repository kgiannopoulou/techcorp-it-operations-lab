# SC-HD-001: Fourteen tickets for one outage

| Field | Value |
|---|---|
| Scenario ID | SC-HD-001 |
| Category | Helpdesk process – major incident |
| Difficulty | ⭐⭐ |
| Priority (if real) | P1 – company-wide outage |
| Status | Designed – process walk-through; the outage itself was performed as EX-06 in the [helpdesk exercise](../../16-reports/helpdesk/exercise-report.md) |
| Lab | Zammad lab stack ([zammad.md](../../06-helpdesk/ticketing-system/zammad.md)) |

## 1. The report

At 13:05 the IT Help Teams channel, the phone and `support@` light up at the
same time: *"Internet down?"*, *"Outlook offline"*, *"Teams keeps
reconnecting"* – fourteen new tickets in ten minutes, from every department.

## 2. Environment / context

One IT Specialist. The outbound NAT rule disappeared in a lunchtime clean-up
([SC-NET-008](../networking/sc-net-008-internet-down-nat.md)). While the
fourteen tickets are being answered one by one, nobody is fixing the firewall.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – what goes wrong</summary>

Create 14 tickets from different customers with the API, all describing
symptoms of one outage, then try to handle them individually and watch the
P1 first-response SLA (15 min) run out on all of them.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Scope | Zammad overview *Unassigned & Open*, sorted by creation | 14 tickets, 6 departments, same 10 minutes | One cause, not 14 problems |
| 2 | Priority | Impact × urgency ([ticketing process §4](../../06-helpdesk/ticketing-process/ticketing-process.md#4-triage--category-and-priority)) | Company + High | **P1** – stop everything else |
| 3 | Communication | Canned response *Major incident update* (`::p1update`) | One message to all staff | Phones stop ringing |
| 4 | Ticket handling | Pick the first ticket as the **parent**, merge or link the others | One ticket carries the work log | One SLA clock, one timeline |

## 5. Root cause

No major-incident step: each report was treated as its own incident, so the
time went into answering people instead of restoring the service.

## 6. Resolution

Declare P1 in the parent ticket; send the all-staff update (next update in 30
minutes); merge the duplicates into the parent (*… → Merge*) so every requester
gets the final message; fix the NAT rule; final update; post-incident note.

## 7. Verification

Zammad shows one open P1 with 13 merged tickets; the first-response SLA on the
parent is met; all 14 requesters received the resolution message.

## 8. Prevention

- [Major-incident section](../../06-helpdesk/ticketing-process/ticketing-process.md#7-major-incidents-p1) of the ticketing process – first message within 5 minutes.
- Monitoring alerts IT before users do (M12) – the outage should be a ticket from the monitor, not from staff.

## 9. Skills practised

- Spotting a pattern in a queue · Major-incident communication · Ticket merging
