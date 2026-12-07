# SC-BCK-001: "I saved over the 2027 budget – the totals are gone"

| Field | Value |
|---|---|
| Scenario ID | SC-BCK-001 |
| Category | Backup & recovery – file restore |
| Difficulty | ⭐ |
| Priority (if real) | P2 – month-end in two days |
| Status | Designed – the restore path is exercised by the automated drill (FS-03); **not yet performed in the lab** · helpdesk ticket EX-10 #84011 ([exercise report](../../16-reports/helpdesk/exercise-report.md)) |
| Lab | TC-FS01 with shadow copies, BJ-04 to the lab NAS disk, lab laptop as `nile.dok` |

## 1. The report

> *"I was cleaning up a copy and saved it over the real budget at about 12:00. Can you get the version from this morning back?"* – Nile Dok, Accountant (Teams, 12:05)

## 2. Environment / context

`T:\Budget 2027.xlsx` = `\\corp.techcorp.example\dfs\Departments\Finance`.
Shadow copies at 07:00 and 12:00 on weekdays; BJ-04 at 07:00, 11:00, 15:00, 19:00.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

As `nile.dok`, open the workbook at 11:58, clear Sheet1 and let AutoSave run
before 12:00 – the **12:00 shadow copy already contains the damage**. Save
again at 12:02.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Previous Versions | *Properties → Previous Versions* on the file | 07:00 and 12:00 entries | 12:00 may already be damaged |
| 2 | Open the 12:00 version read-only | *Open* in Previous Versions | Sheet1 empty | Take an older point |
| 3 | Backup points | `Get-TcBackupSnapshot … -Job BJ-04-TC-FS01` | 11:00 snapshot | Newer than 07:00 – less work lost |
| 4 | Restore beside the original | `Restore-TechCorpData.ps1 -Before '2027-03-15 11:58' -Include 'Departments/Finance/Budget 2027.xlsx' -Destination D:\Restore\HD-…` | `PASS Verify 1/1` | Correct version back |

## 5. Root cause

User error; the shadow-copy schedule happened to capture the bad edit.

## 6. Resolution

The restored file is put next to the original as
`Budget 2027 (restored 11-00).xlsx`; Nile compares and keeps it; about an
hour of typing is redone.

## 7. Verification

Nile confirms the totals; the ticket records restore point 11:00 and data loss ≈ 1 h.

## 8. Prevention

- Workbooks that matter move to SharePoint/Teams (version history on every save).
- Show Finance *Previous Versions* – self-service for the simple cases.

## 9. Skills practised

- Choosing the restore point from **when the data was last right**, not "the latest"
- Restoring beside, never over

## 10. Related

[RP-01](../../09-backup-disaster-recovery/recovery-procedures/rp-01-file-and-folder-restore.md) · FS-03
