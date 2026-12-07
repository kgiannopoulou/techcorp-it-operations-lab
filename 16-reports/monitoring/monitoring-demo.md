# Monitoring Demonstration – Alert to Ticket and Back

| Field | Value |
|---|---|
| Document ID | MON-RPT-001 |
| Date | 2026-12-07 |
| Performed by | IT Specialist (Eren Yeager) |
| Environment | Lab PC: Zammad 7.3 in Docker (the M11 helpdesk), `Invoke-TechCorpMonitor.ps1`, a Python TCP service on 127.0.0.1:18081 standing in for TC-FS01's SMB port |
| Raw evidence | [monitor-log.csv](monitor-log.csv) – written by the script, one row per check per run |

## Purpose

Prove the monitoring rules of [MON-PRC-001](../../10-monitoring-maintenance/README.md)
end to end with the real helpdesk: an outage becomes **one** ticket with the
right priority and group, repeated failures do not create more, and recovery
closes it with a note.

## Steps and results

| Run (local time) | Lab service | Check LAB-02 | Monitor action | Helpdesk |
|---|---|---|---|---|
| 17:17:50 | running | up – port 18081 open (1 attempt) | none | – |
| 17:17:54 | **stopped** | down after 2 attempts – *connection actively refused* | **opened** P2 ticket, group *Service Desk* | #84013 `[LAB-02] Lab file service (stand-in for TC-FS01 SMB) is down` |
| 17:18:04 | still stopped | down after 2 attempts | none – *ticket #84013 already open* | still one ticket |
| 17:18:11 | started again | up | internal note "Recovered …", **closed** | #84013 closed |

LAB-01 (Zammad web, HTTP 200) and LAB-03 (DNS) stayed up in every run.
Zammad's own record: #84013 created 15:17:59 UTC, closed 15:18:12 UTC,
priority *P2 - High*, group *Service Desk*.

An earlier attempt a minute before (#84012) ran the same cycle; it was
repeated only because its log showed the unhelpful .NET message *"One or
more errors occurred"* – the script now reports the underlying socket error.

## What this proves / does not prove

| Proves | Does not prove |
|---|---|
| The open → no duplicate → close logic works against the real Zammad API, with priority and group taken from the check | That the office checks (MON-01 … MON-10) pass – the office network does not exist yet |
| Error messages are specific enough to start troubleshooting from the ticket | Behaviour over weeks (flapping, maintenance windows) |
| The log gives per-run evidence for availability reporting | The external uptime check and UPS e-mails (vendor features) |
