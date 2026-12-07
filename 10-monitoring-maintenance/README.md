# 10 – Monitoring & Maintenance

**Status:** ✅ Milestone 12 – monitoring designed, scripted and **demonstrated** against the lab helpdesk; office deployment pending

| Field | Value |
|---|---|
| Document ID | MON-PRC-001 |
| Owner | IT Specialist |
| Last reviewed | 2026-12-07 |
| Requirements | BR-19 (99.5 % business-hours availability), BR-20, BR-23, BR-32 |
| Source data | [monitoring/monitoring-checks.csv](monitoring/monitoring-checks.csv) (office), [monitoring/lab/lab-checks.csv](monitoring/lab/lab-checks.csv) (demonstration) |
| Scripts | [Invoke-TechCorpMonitor.ps1](../07-powershell/maintenance/Invoke-TechCorpMonitor.ps1), [Invoke-TechCorpDailyCheck.ps1](../07-powershell/maintenance/Invoke-TechCorpDailyCheck.ps1), [Get-TechCorpServerHealth.ps1](../07-powershell/maintenance/Get-TechCorpServerHealth.ps1) |

Knowing something is wrong **before the users do** – and turning it into a
ticket, so every outage is measured against BR-19 like any other incident.

## 1. Three layers

| Layer | What | How often | Tool | Result |
|---|---|---|---|---|
| **Availability** | Is it reachable? Gateway, internet, DCs, DNS, file shares, NAS, printers, switch | Every 5 min | `Invoke-TechCorpMonitor.ps1` (scheduled task) | Helpdesk ticket opened on failure, closed on recovery |
| **Health** | Is it healthy? Disks, services, reboot pending, time, replication, last night's backups | Daily 08:00 | `Invoke-TechCorpDailyCheck.ps1` + `Test-TechCorpBackup.ps1` (M8, M10) | One HTML page, exit code; any FAIL is raised as a ticket by hand |
| **Security** | Is it under attack? Defender incidents, sign-ins, security events | Daily | Defender portal + `Get-TechCorpSecurityEventReport.ps1` (M9) | Incidents in the *Security* group |

Plus what the devices tell us themselves: NAS (SMART, RAID) and UPS (on
battery, battery test) send e-mail to `it@`; Microsoft 365 service health and
the message centre arrive in the admin mobile app.

## 2. The availability checks

[monitoring-checks.csv](monitoring/monitoring-checks.csv) – each check has
the priority the impact × urgency matrix gives its outage, the helpdesk
category (= group) and the first KB article to follow:

| Id | Check | Type | Priority | Why that priority |
|---|---|---|---|---|
| MON-01 | Firewall / gateway 10.10.10.1 | Ping | P1 | Whole office offline |
| MON-02 | Internet through NAT (`msftconnecttest.com`) | Http 200 | P1 | Proves routing + NAT + DNS together ([SC-NET-008](../14-scenarios/networking/sc-net-008-internet-down-nat.md)) |
| MON-03 / 04 | TC-DC01 / TC-DC02 LDAP | Tcp 389 | P2 | One DC down: the other carries sign-in |
| MON-05 | `tc-fs01` resolves to 10.10.30.20 | Dns | P2 | A wrong record took the S: drive down ([SC-NET-007](../14-scenarios/networking/sc-net-007-file-server-alias-typo.md)) |
| MON-06 | TC-FS01 SMB | Tcp 445 | P2 | S: drive, scan to folder |
| MON-07 | TC-NAS01 | Tcp 443 | P3 | Backups fail silently otherwise |
| MON-08 / 09 | Printers | Tcp 9100 | P3 | One device, workaround: the other printer |
| MON-10 | TC-SW01 | Ping | P1 | Every desk and access point |

Every target is cross-checked in CI against the hardware inventory and IP
plan; every category and KB id against the helpdesk.

### Rules of the monitor

- **Retries** before "down" (a lost packet is not an outage).
- **One ticket per outage.** The title `[MON-nn] … is down` identifies the
  check's open ticket; while it is open, further failures add nothing
  (14 tickets for one outage was [SC-HD-001](../14-scenarios/helpdesk/sc-hd-001-outage-fourteen-tickets.md)).
  The prefix is the key: add notes, merge, but **never rename** a monitoring
  ticket ([SC-OPS-002](../14-scenarios/operations/sc-ops-002-forty-alert-tickets-overnight.md)).
- **Closes itself on recovery** with an internal note – the IT Specialist
  adds the root cause before the monthly report.
- **Runs where the failure is not.** On TC-SYNC01 (a VM that monitors the
  others) – but if TC-HV01 or the switch dies, the monitor dies with them.
  The second line is an **external** free uptime check on the office's
  public address and VPN port, which e-mails the IT Specialist's phone;
  the UPS card e-mails on power loss (BR-23).

## 3. Demonstration (lab)

The office does not exist yet, so the full cycle was demonstrated on the
lab PC against the real lab helpdesk (Zammad, M11) with a TCP service that
was stopped and started on purpose:

| Run | Lab service | Monitor did | Ticket |
|---|---|---|---|
| 1 | up | nothing | – |
| 2 | stopped | opened a P2 ticket in *Service Desk* | #84013 |
| 3 | still stopped | nothing new – "already open" | #84013 |
| 4 | started again | internal note + closed | #84013 closed |

Evidence: [monitoring demo report](../16-reports/monitoring/monitoring-demo.md)
and the raw [monitor-log.csv](../16-reports/monitoring/monitor-log.csv). The
same cycle runs in CI against a mocked helpdesk and real loopback sockets
(`Operations.Tests.ps1`).

## 4. Scheduling (production)

```powershell
# on TC-SYNC01, as a non-admin service account, every 5 minutes, 07:00-20:00 Mon-Sat
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy RemoteSigned -File C:\TechCorp\07-powershell\maintenance\Invoke-TechCorpMonitor.ps1 -LogPath D:\Monitor\monitor-log.csv'
```

The API token comes from the machine's credential store
(`$env:TC_ZAMMAD_TOKEN` set from a SecretManagement vault in the task
wrapper), never from the script or the repository.

## 5. Availability reporting (BR-19)

`monitor-log.csv` has one row per check per run, so the monthly report can
compute business-hours availability per service:
*minutes down during 08:30–17:30 on business days ÷ business minutes*. 99.5 %
≈ 50 minutes a month. The ticket times (opened → closed) give the same
answer from the helpdesk side.

## Related

- [Maintenance calendar](../13-maintenance-calendar/README.md) – when each recurring task runs
- [Asset management](../11-it-asset-management/README.md) – what exists, under warranty, licensed
- Scenarios: [SC-OPS-001](../14-scenarios/operations/sc-ops-001-monitor-silent-when-host-died.md), [SC-OPS-002](../14-scenarios/operations/sc-ops-002-forty-alert-tickets-overnight.md)
