# RP-01: Restore Files and Folders

| Field | Value |
|---|---|
| Runbook ID | RP-01 |
| Covers | FS-01 deleted file · FS-02 deleted folder · FS-03 saved over · FS-05 damaged backup data |
| Backup job | BJ-04 (department shares), shadow copies on TC-FS01 |
| Target | RTO ≤ 4 h (BR-22), usually < 30 min · data loss ≤ 4 h on working days |
| Runs on | TC-FS01 (adm- account) or the admin PC |
| Status | Procedure + script tested in the automated drill; lab run pending |

## 1. Ask first (2 minutes)

| Question | Why |
|---|---|
| Which file/folder, exact path (`T:\…` → `\\corp.techcorp.example\dfs\…`)? | Restore exactly that – not the whole share |
| When was it last right? | Picks the restore point |
| Deleted, overwritten, or "strange name / won't open"? | Many files renamed or unreadable = **ransomware** → stop, [RP-06](rp-06-ransomware-and-site-recovery.md) |
| Does the user have the right to it? | Restore only what they could read (HR, Payroll, Managers are restricted – BR-26) |

Log the ticket (`HD-YYYY-NNNN`).

## 2. Choose the quickest source

| Last right … | Source | Who |
|---|---|---|
| Today, after 07:00 or 12:00 | **Shadow copy**: *Properties → Previous Versions* | User (self-service) or helpdesk |
| Last 14 days | **TC-NAS01** (BJ-04, 4× a day) | IT |
| Up to 12 months | NAS weekly / monthly snapshots | IT |
| NAS damaged or gone | **Offsite copy** (fallback, [RP-06](rp-06-ransomware-and-site-recovery.md)) | IT |

## 3. Restore (backup)

Always restore **beside** the original, never over it:

```powershell
# Lab (and what the NAS suite's "restore to alternate location" does in production)
.\Restore-TechCorpData.ps1 -Repository \\TC-NAS01\backup\files -Job BJ-04-TC-FS01 `
    -Before '2027-03-15 12:05' -Include 'Departments/Finance/Budget 2027.xlsx' `
    -Destination D:\Restore\HD-2027-0101 -Ticket HD-2027-0101
```

- `-Before` = when the user says it was last right → the script picks the
  newest **complete, non-suspicious** snapshot before it.
- `-Include` = a file, a folder (`Departments/HR`) or a pattern (`*.xlsx`).
- The script proves every restored file by SHA-256 and writes a record for the
  ticket (`output/restores/restore-HD-2027-0101.csv`).

## 4. Hand back

| Case | Step |
|---|---|
| File deleted | Move the restored file into the original folder (nothing to overwrite) |
| Saved over | Leave the restored copy beside the original as `<name> (restored 2027-03-15 11-00).xlsx`; the **owner** decides which one to keep |
| Folder deleted | Owner checks a sample in `D:\Restore\…`, then move the folder back; permissions are inherited from the parent (department roots are protected, M5) |

Check the NTFS permissions afterwards:
`Get-Acl '<path>' | Format-List` – inherited, no explicit entries.

## 5. If the restore reports a damaged backup object (FS-05)

`FAIL … backup object missing or corrupt` means the NAS copy of that file is
bad (disk fault, bit rot):

```powershell
.\Restore-TechCorpData.ps1 … -FallbackRepository <offsite copy>   # file comes from the offsite copy by its hash
.\Test-TechCorpBackup.ps1 -Repository \\TC-NAS01\backup\files -Full  # how much else is damaged?
# repair the NAS repository from the offsite copy
Import-Module .\07-powershell\modules\TechCorp.Backup\TechCorp.Backup.psd1
Repair-TcBackupObject -Repository \\TC-NAS01\backup\files -From <offsite copy>
```

Then check the NAS disks (SMART, RAID scrub) – corruption has a cause.

## 6. Verification

- Script: `PASS Verify  n/n files match the snapshot hashes`.
- The user opens the file and confirms in the ticket.
- Restore time and restore point noted in the ticket (feeds the RPO/RTO report).

## 7. Close

Ticket closed with: restore point used, data lost (if any), cause (accident /
sync conflict / application). Three restores for the same cause in a month →
problem record (e.g. training, OneDrive sync settings).

## Rollback

Nothing is overwritten by this runbook – delete `D:\Restore\<ticket>` after
the ticket is closed (retention clean-up removes forgotten folders after 30 days).

Related: [SC-BCK-001](../../14-scenarios/backup/sc-bck-001-budget-saved-over.md) · [SC-BCK-002](../../14-scenarios/backup/sc-bck-002-green-backup-empty-restore.md) · [restore-test-plan.md](../restore-testing/restore-test-plan.md)
