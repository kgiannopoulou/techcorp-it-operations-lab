# SC-OPS-001: The monitor said nothing when the server died

| Field | Value |
|---|---|
| Scenario ID | SC-OPS-001 |
| Category | Monitoring – design |
| Difficulty | ⭐⭐ |
| Priority (if real) | P1 – all servers down |
| Status | Designed – design walk-through; the office servers do not exist yet |
| Lab | – |

## 1. The report

Monday 08:40, Sasha (Sales): *"Nothing works – no S: drive, can't log in to
the laptop with the new password."* No monitoring ticket was opened overnight.

## 2. Environment / context

All VMs (TC-DC01, TC-FS01, TC-SYNC01) run on one Hyper-V host, TC-HV01. The
availability monitor ([MON-PRC-001](../../10-monitoring-maintenance/README.md))
runs as a scheduled task on TC-SYNC01. TC-DC02 is a VM on the same host.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – what goes wrong</summary>

TC-HV01's power supply fails on Sunday night. Every VM stops – including the
one the monitor runs on. A monitor cannot report its own death.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Scope | Ping 10.10.30.10 / .20 / host iLO-iDRAC | Nothing answers, iDRAC answers | Host, not network |
| 2 | Last monitor run | `monitor-log.csv` on TC-SYNC01 (once it is back) | Last row Sunday 23:55 | Monitor stopped with the host |
| 3 | Host | iDRAC system event log | PSU failure, host powered off | Hardware – warranty call (NBD) |

## 5. Root cause

The monitor ran on the infrastructure it watched: a single point of failure
for both the service and the alerting.

## 6. Resolution

Replace the PSU under warranty ([asset management §4](../../11-it-asset-management/README.md#4-warranty-claims-rma)),
start the VMs in order (DCs first), run the daily check.

## 7. Verification

Daily check all PASS; the monitor's next run closes nothing (no tickets were opened) – so the outage ticket is opened by hand and its times recorded for BR-19.

## 8. Prevention

- **External** uptime check (free tier) on the office's public address and VPN port, e-mailing the IT Specialist's phone – it does not depend on anything in the office.
- The host's iDRAC e-mails hardware events; the UPS card e-mails on battery.
- A "heartbeat": the monitor's first check each morning is that its own log has a row from the last 10 minutes.

## 9. Skills practised

- Monitoring design (who watches the watcher) · Hardware fault isolation
