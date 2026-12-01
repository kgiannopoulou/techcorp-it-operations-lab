# 09 – Backup & Disaster Recovery

**Status:** 🟡 Milestone 10 – strategy, job register, runbooks and scripts done; automated restore drill passing (6/6 failure simulations, every push in CI) · lab restores pending

Meeting BR-20 – BR-24: 3-2-1 backups, RPO ≤ 24 h, RTO ≤ 4 h (file) / 1
business day (server), restore tests documented every quarter. This
milestone practises three things: **create backups**, **simulate failures**
and **test restoration**.

## What is here

| Folder / file | Contents |
|---|---|
| [backup-strategy/backup-strategy.md](backup-strategy/backup-strategy.md) | 3-2-1-1-0 design, what is and is not backed up, where the copies live, how the backups are protected from ransomware, retention, monitoring, cost |
| [backup-strategy/backup-jobs.csv](backup-strategy/backup-jobs.csv) | **Job register** – BJ-01 … BJ-11 with schedule, RPO/RTO, retention, copy target, runbook and lab method (CI-checked) |
| [disaster-recovery-plan.md](disaster-recovery-plan.md) | When a disaster is declared, recovery objectives per service, recovery order, scenarios, cloud restore times, contacts |
| [recovery-procedures/](recovery-procedures/) | **Six runbooks**: RP-01 files/folders · RP-02 VM / Hyper-V host · RP-03 Active Directory · RP-04 Microsoft 365 · RP-05 firewall/switch · RP-06 ransomware and site loss |
| [restore-testing/restore-test-plan.md](restore-testing/restore-test-plan.md) | What a restore test must prove, quarterly schedule, how to record a test |
| [restore-testing/failure-simulations.csv](restore-testing/failure-simulations.csv) | **12 failure simulations** (FS-01 … FS-12): how each failure is injected, detected and recovered – 6 automated, 6 for the lab |
| [restore-testing/restore-test-log.csv](restore-testing/restore-test-log.csv) | Every restore test performed, with evidence links (CI checks them) |

Scripts (in [07-powershell/backup](../07-powershell/backup/)), built on the
[TechCorp.Backup](../07-powershell/modules/TechCorp.Backup/TechCorp.Backup.psm1) engine:

| Script | Practises | Changes anything? |
|---|---|---|
| `Backup-TechCorpData.ps1` | **Create backups**: hash-verified, incremental snapshot of a folder (job BJ-04), offsite copy, GFS retention, ransomware anomaly check | Yes – `-WhatIf` |
| `Restore-TechCorpData.ps1` | **Restore**: picks the last clean point before the damage, restores beside the original, proves every file by SHA-256, falls back to the offsite copy | Yes (new folder only) – `-WhatIf` |
| `Test-TechCorpBackup.ps1` | Daily check: restorable, within RPO, copied offsite, nothing suspicious; NAS-suite / M365 job history | No |
| `Invoke-TechCorpRestoreDrill.ps1` | **Simulate failures and test restoration**: six failures injected into a synthetic copy of the shares and recovered, data loss and restore time measured | Only its own sandbox |

## How it fits together

```mermaid
flowchart LR
    B[Create backups<br/>BJ-01..11 · 3-2-1-1-0<br/>Backup-TechCorpData] --> M[Monitor<br/>Test-TechCorpBackup daily<br/>-Full weekly]
    M --> S[Simulate failures<br/>FS-01..12<br/>restore drill in CI]
    S --> R[Restore<br/>RP-01..06<br/>Restore-TechCorpData]
    R --> L[Record + learn<br/>restore-test-log · 16-reports<br/>BCK-CHG]
    L --> B
```

## What is real and what is not

- **Real and run**: the backup engine and the four scripts; the restore
  drill **actually** deletes, overwrites, encrypts (random bytes – no
  malware), corrupts and destroys data in a sandbox and recovers it – 6/6
  PASS on 2026-12-01 ([report](../16-reports/backup/restore-drill-2026-12-01.md)),
  and again on every push in CI. 108 new Pester tests (514 in total, green on Linux and on Windows PowerShell 5.1 and 7).
- **Synthetic**: the data (seeded generated documents), the clock (four
  simulated days), and the restore speed (a few MB – see the DR plan for the
  real volumes).
- **Not yet performed**: VM, Active Directory, Microsoft 365 and network
  restores (FS-07 … FS-12) – they need the lab VMs and tenant. The six
  scenarios in [14-scenarios/backup](../14-scenarios/backup/) are *Designed*.

## Design changes in Milestone 10

| ID | Change | Why |
|---|---|---|
| BCK-CHG-001 | TC-NAS01 is **not domain-joined**; no SMB share of the backup repository; the backup suite uses a **local** account on TC-HV01; NAS management from the MGMT VLAN only, with MFA | A stolen domain admin credential must not be able to delete the backups (SC-BCK-005) |
| BCK-CHG-002 | The offsite copy is a **copy with a 30-day object lock** (compliance mode), not a cloud sync; read-only NAS snapshots for 14 days ([hardware-inventory.csv](../01-office-deployment/equipment-inventory/hardware-inventory.csv) TC-NAS01 updated) | A sync mirrors deletion and encryption; the immutable copy is the one that survives ransomware |
| BCK-CHG-003 | Anything holding the AD database is kept **≤ 150 days** (tombstone lifetime 180); a lost DC is **rebuilt** while the other is healthy – images and system state are for "both DCs lost" and authoritative restores | Restoring AD older than the tombstone lifetime brings back lingering objects; a rebuild loses nothing that replication still has |
| BCK-CHG-004 | A **second offsite copy at 13:00** on working days (BJ-04 data) | Restore drill FS-06: a site loss at 16:00 lost 21 h of work against a 24 h RPO – too close |
| BCK-CHG-005 | Exchange Online deleted-item retention raised from 14 to **30 days** for all mailboxes | The cheapest first line before the backup service; matches the OneDrive/Team 30-day restores |

Scenarios: [14-scenarios/backup](../14-scenarios/backup/) (SC-BCK-001 … 006) ·
Lessons: [m10-backup-recovery.md](../15-documentation/lessons-learned/m10-backup-recovery.md)
