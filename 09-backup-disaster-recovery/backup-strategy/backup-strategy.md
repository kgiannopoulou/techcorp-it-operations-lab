# Backup Strategy

| Field | Value |
|---|---|
| Document ID | BCK-PRC-001 |
| Owner | IT Specialist |
| Approved by | Operations Manager (Hange Zoe) |
| Status | Designed – Milestone 10 |
| Last reviewed | 2026-12-01 |
| Requirements | BR-20 (3-2-1), BR-21 (RPO ≤ 24 h), BR-22 (RTO ≤ 4 h file / ≤ 1 business day server), BR-24 (restore tests), BR-26 (GDPR), BR-31 (opex) |

## 1. Goal

Every piece of data TechCorp cannot recreate is backed up **3-2-1-1-0**:

| Rule | Meaning at TechCorp |
|---|---|
| **3** copies | Production data + TC-NAS01 + offsite cloud copy |
| **2** media | SSD RAID10 in TC-HV01 + HDD RAID5 in TC-NAS01 (+ object storage) |
| **1** offsite | Cloud object storage in an EU region (GDPR, BR-26) |
| **1** immutable / offline | Offsite copy with a 30-day object lock; NAS snapshots read-only for 14 days |
| **0** errors | Every backup verified (hash / suite verification), restores tested quarterly (BR-24) |

Shadow copies on TC-FS01 (twice a day) and the Microsoft 365 recycle bins are
**convenience, not backup** – same system, same administrator, same attacker.

## 2. What is backed up – the job register

The single source of truth is **[backup-jobs.csv](backup-jobs.csv)** (BJ-01 …
BJ-11). CI checks every row: known systems, known requirements, a runbook that
exists, RPO within BR-21, retention notation, and that nothing holding the AD
database is kept longer than the tombstone lifetime.

| Job | What | How | When | RPO / RTO |
|---|---|---|---|---|
| BJ-01, BJ-02 | TC-DC01, TC-DC02 VM images | NAS backup suite, agentless Hyper-V, application-consistent | Daily 21:00 / 21:15 | 24 h / 8 h |
| BJ-03 | TC-FS01 VM image (OS + data volume) | Same | Daily 21:30 | 24 h / 8 h |
| **BJ-04** | **Department shares** (`D:\Shares`) – file level | NAS suite in production; [`Backup-TechCorpData.ps1`](../../07-powershell/backup/Backup-TechCorpData.ps1) in the lab | Mon–Fri 07, 11, 15, 19 h; weekend 19 h | 24 h / 4 h |
| BJ-05 | TC-SYNC01 VM image | Same as BJ-01 | Daily 21:45 | 24 h / 8 h |
| BJ-06 | AD **system state** of TC-DC01 | `wbadmin start systemstatebackup` | Daily 22:00 | 24 h / 4 h |
| BJ-07 | All GPOs | `Backup-GPO -All` + HTML report | Sunday + after every change | 168 h / 2 h |
| BJ-08 | Exchange Online mailboxes | Microsoft 365 backup service (SaaS, EU) | Daily | 24 h / 4 h |
| BJ-09 | OneDrive, SharePoint, Teams files | Same | Daily | 24 h / 4 h |
| BJ-10 | Firewall `config.xml` | pfSense export (encrypted) + AutoConfigBackup | After every change + Sunday | 168 h / 2 h |
| BJ-11 | Switch running-config | `copy running-config scp:` to the NAS | After every change + Sunday | 168 h / 2 h |

### Not backed up – on purpose

| Item | Why not | How it comes back |
|---|---|---|
| Laptops | No data lives only on a laptop: Desktop/Documents are redirected to OneDrive (KFM, M6) | Rebuild from the standard build (M6) – 1 hour; OneDrive data from BJ-09 |
| TC-HV01 host OS | Nothing on it but Hyper-V | Reinstall from [server-build.md](../../03-windows-server/installation/server-build.md); VMs from BJ-01 … BJ-05 |
| Teams chat messages | No supported restore API for a small business | Retention policy keeps them for eDiscovery; business decisions go in channels/files |
| Printers, APs | Configuration is short and documented | Re-apply from the procedure |

## 3. Where the copies live

```mermaid
flowchart LR
    subgraph Office["Comms room"]
        HV["TC-HV01<br/>DC01 · DC02 · FS01 · SYNC01"] -->|"nightly VM images<br/>4×/day shares"| NAS["TC-NAS01<br/>RAID5 · not domain-joined<br/>read-only snapshots 14 d"]
        DC["TC-DC01 system state · GPOs"] --> NAS
        FW["TC-FW01 / TC-SW01 configs"] --> NAS
    end
    NAS -->|"nightly 23:00 + 13:00 (BCK-CHG-004)<br/>encrypted, verified"| CLOUD[("Cloud object storage EU<br/>object lock 30 d")]
    M365["Microsoft 365<br/>Exchange · OneDrive · SharePoint · Teams"] -->|daily| SAAS[("M365 backup service EU")]
```

## 4. Protecting the backups themselves (ransomware)

The attacker in [PB-04](../../08-cybersecurity/incident-response/playbooks/pb-04-ransomware.md)
goes for the backups first. So (BCK-CHG-001, BCK-CHG-002):

| Control | Detail |
|---|---|
| NAS **not joined to the domain** | A stolen `adm-` account or Domain Admins membership gives no access to TC-NAS01 |
| Own admin account, MFA, MGMT VLAN only | NAS management (443) reachable from VLAN 10 only (firewall rule MGMT 1); default `admin` disabled |
| No SMB share of the backup repository | The suite writes over its own authenticated protocol; the only SMB share is `config-drop` (BJ-07/10/11), write-only for one local NAS account, no delete |
| Backup credential on the host is **local**, not domain | The suite connects to TC-HV01 with a local administrator account used for nothing else; `Backup Operators` stays empty ([privileged-access.csv](../../08-cybersecurity/access-control/privileged-access.csv)) |
| Read-only NAS snapshots, 14 days | Even the NAS admin cannot delete them before they expire |
| Offsite object lock (compliance mode), 30 days | Nobody – including us and the provider support – can delete or overwrite a copy inside 30 days |
| Encryption | Repository and copy encrypted (AES-256); the key is stored in the IT password vault **and** sealed in the Operations Manager's safe – without it the offsite copy is useless |
| Anomaly check in every backup | `Get-TcSnapshotAnomaly`: ransomware extensions, ransom notes, mass change → the job fails and the snapshot is never used as a restore point |

## 5. Retention

Notation in the CSV: `D14;W8;M12;L30` = 14 daily, 8 weekly, 12 monthly
(grandfather-father-son), locked for 30 days. Implemented and unit tested by
`Get-TcRetentionPlan`.

| Data | NAS | Offsite | Why |
|---|---|---|---|
| File shares (BJ-04), FS01 image | D14 · W8 · M12 | D30 · W12 · L30 | A user notices a lost file weeks later; year-end needs last year's files |
| **Anything holding the AD database** (BJ-01/02/06) | ≤ **150 days** (D14;W8;M3 / D30;M4) | D30 · L30 | Never restore AD from a backup older than the **tombstone lifetime (180 days)** – deleted objects would come back as lingering objects. CI enforces it |
| SYNC01 image | D7 · W4 | D30 · L30 | Rebuilt rather than restored in most cases |
| GPOs, firewall, switch | W12 · M12 | W12 · L30 | Configuration history for change reviews |
| Microsoft 365 | 90 days + 12 monthly | (provider: second EU region) | Beyond the 93-day SharePoint recycle bin and 30-day mailbox recovery |

## 6. Monitoring

| Check | Tool | When | On failure |
|---|---|---|---|
| Every job ran and is within its RPO | `Test-TechCorpBackup.ps1 -JobHistoryCsv` (suite export) + repository checks | Daily 08:00 (with the daily check) | Fix the same day; two failures in a row = incident |
| Offsite copy current (≤ 26 h) | Same script, `-CopyRepository` | Daily | Same day – SC-BCK-004 is what happens otherwise |
| Every stored object re-hashed | `Test-TechCorpBackup.ps1 -Full` | Weekly, Sunday | Repair from the offsite copy (`Repair-TcBackupObject`) |
| Restore test | [restore-test-plan.md](../restore-testing/restore-test-plan.md) | Quarterly + after every change to a backup job | Logged in [restore-test-log.csv](../restore-testing/restore-test-log.csv) |
| NAS disk health (SMART, RAID) | NAS alerts by e-mail to `it@` | Continuous | Replace the disk (spare on the shelf) |

## 7. Cost (BR-31)

| Item | €/year | Source |
|---|---:|---|
| Offsite object storage, ~4 TB with lock | 350 | [equipment-list.md](../../01-office-deployment/equipment-inventory/equipment-list.md) |
| Microsoft 365 backup service, 20 users | 480 | Same |
| NAS backup suite | 0 | Included with the NAS (licence-free suite) – or a free community edition for ≤ 10 workloads; chosen at purchase, this document states what it must do |

## 8. Lab equivalent

The lab has no NAS appliance and no backup-suite licence. Each job has a
`LabMethod` in the CSV: Windows Server Backup inside the VMs to a second
virtual disk ("lab NAS"), `Backup-GPO`, pfSense export – and for the file
shares the repository's own engine, [`TechCorp.Backup`](../../07-powershell/modules/TechCorp.Backup/TechCorp.Backup.psm1),
which implements the same job (hash-verified, incremental, GFS retention,
offsite copy, anomaly check) so restores can be practised and tested in CI.

## Rollback

A backup job change that breaks restores is reverted from git (the CSV and the
script) and the previous job settings are re-applied; the next restore test
must pass before the change is tried again.
