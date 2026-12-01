# Restore Test Plan and Failure Simulations

| Field | Value |
|---|---|
| Document ID | BCK-PRC-003 |
| Owner | IT Specialist |
| Status | Automated drill running (FS-01 … FS-06); lab simulations planned (FS-07 … FS-12) |
| Last reviewed | 2026-12-01 |
| Requirements | BR-24 (restore tests quarterly, documented), BR-21, BR-22 |

> A backup that has never been restored is a hope, not a backup.

## 1. What a restore test must prove

| # | Question | How it is proven |
|---|---|---|
| 1 | Was the failure **noticed**? | The detection named in the simulation fired (ticket, daily check, anomaly, full verify) |
| 2 | Is the **right** restore point used? | Newest clean point *before* the damage – never one that already contains it |
| 3 | Did **every** file come back **unchanged**? | SHA-256 of every restored file = the hash in the backup manifest; no file missing, none extra |
| 4 | Was the **data loss** acceptable? | Failure time − restore point ≤ RPO (BR-21) |
| 5 | Was it **fast** enough? | Restore time ≤ RTO (BR-22) |
| 6 | Would someone else manage? | The runbook was followed as written; gaps go back into it |

A test passes only when all six are yes.

## 2. Failure simulations

The catalogue is **[failure-simulations.csv](failure-simulations.csv)**
(FS-01 … FS-12). CI checks that each row has a runbook, a backup job and an
RPO/RTO within the business requirements, and that every automated row has a
passing entry in the log.

| ID | Failure | Injected how | Recovery | Runs |
|---|---|---|---|---|
| FS-01 | File deleted | Delete one file | Single-file restore | **Automated** |
| FS-02 | Department folder deleted | Delete `Departments\HR` | Folder to a new location, verify, swap | **Automated** |
| FS-03 | Workbook saved over | Overwrite one file | Previous version beside it | **Automated** |
| FS-04 | Ransomware encrypts Sales; next backup captures it | Random bytes + `.locked` + ransom note – **no malware** | Snapshot flagged; restore from the last clean point | **Automated** |
| FS-05 | Backup data rots on the NAS | Flip bytes in one stored object | Full verify finds it; restore + repair from offsite | **Automated** |
| FS-06 | Site loss: file server **and** NAS | Delete share and primary repository | Whole share from the offsite copy | **Automated** |
| FS-07 | TC-DC01 lost | Detach the VM's disk | Seize FSMO, metadata clean-up, rebuild | Lab |
| FS-08 | OU with six users deleted | `Remove-ADOrganizationalUnit -Recursive` | Recycle Bin; authoritative restore if needed | Lab |
| FS-09 | TC-FS01 does not boot | Break the boot configuration | VM image restore as a new VM | Lab |
| FS-10 | Hyper-V host lost | Stop the whole lab host | VMs restored in order onto other hardware | Lab |
| FS-11 | SharePoint files deleted > 93 days ago | Delete + empty both recycle bins | M365 backup service | Lab tenant |
| FS-12 | Firewall configuration lost | Factory-reset the pfSense VM | `config.xml` from the NAS | Lab |

## 3. The automated drill

[`Invoke-TechCorpRestoreDrill.ps1`](../../07-powershell/backup/Invoke-TechCorpRestoreDrill.ps1)
performs FS-01 … FS-06 end to end, on real files, in a sandbox folder:

1. Builds a synthetic copy of the TC-FS01 shares from
   [folders.csv](../../03-windows-server/file-services/folders.csv) (seeded, so every run creates the same files).
2. Runs job BJ-04 for four simulated days – D-3, D-2, D-1 at 19:00 (each copied
   offsite), D at 07:00 and 11:00 – with users' changes in between.
3. Injects each failure in order through the day, detects it, restores with
   the same engine the restore script uses, proves the result by hash and
   measures data loss and restore time.
4. Writes CSV + HTML, and with `-MarkdownPath` a report for `16-reports/`.

```powershell
./07-powershell/backup/Invoke-TechCorpRestoreDrill.ps1                    # any PC, ~10 s
./07-powershell/backup/Invoke-TechCorpRestoreDrill.ps1 -Date 2027-03-31 -MarkdownPath ./16-reports/backup/restore-drill-2027-03-31.md
```

It runs in CI on every push (Linux, PowerShell 7) and in the Pester suite on
Windows PowerShell 5.1, so a change to the backup engine that breaks a restore
fails the build.

What it does **not** prove: restore speed for real data volumes, VM and AD
restores, Microsoft 365 – those are the lab simulations.

## 4. Quarterly schedule (BR-24)

| Quarter | Automated drill | Lab simulation(s) | Extra |
|---|---|---|---|
| Q1 | Recorded run | FS-08 (AD objects) + FS-12 (firewall) | Check the backup encryption key in the safe opens the offsite copy |
| Q2 | Recorded run | FS-09 (VM image) | Restore one mailbox folder (FS-11 style, current data) |
| Q3 | Recorded run | FS-07 (DC rebuild) | Review retention vs. GDPR deletion requests |
| Q4 | Recorded run | FS-10 (host loss, full order) | DR-TT-01 tabletop with the CEO |

Additionally: after **every change** to a backup job, the NAS or the suite –
one restore of the affected job before the change is closed.

## 5. Recording a test

One row per simulation in **[restore-test-log.csv](restore-test-log.csv)**:
`TestID` (RT-YYYY-NNN), date, simulation, job, environment (*Synthetic drill*,
*Lab*, *Production*), restore point, data loss, restore time, files verified,
result and a link to the evidence. CI rejects a row whose evidence file does
not exist. Failed tests are logged too – with the fix in *Notes*.

| Environment | Meaning |
|---|---|
| Synthetic drill (author PC / CI) | The automated drill on generated files |
| Lab | VirtualBox lab VMs / lab tenant |
| Production | The real TechCorp systems (after go-live) |

## 6. Results so far

| Date | Tests | Result | Report |
|---|---|---|---|
| 2026-12-01 | FS-01 … FS-06, synthetic drill | 6/6 PASS; FS-06 lost 21 h of 24 h RPO → BCK-CHG-004 | [restore-drill-2026-12-01.md](../../16-reports/backup/restore-drill-2026-12-01.md) |
| – | FS-07 … FS-12 | Not yet performed – lab VMs not built | – |
