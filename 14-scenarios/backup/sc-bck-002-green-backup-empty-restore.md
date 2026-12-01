# SC-BCK-002: The backup has been green for six weeks – and the restore is empty

| Field | Value |
|---|---|
| Scenario ID | SC-BCK-002 |
| Category | Backup & recovery – job scope |
| Difficulty | ⭐⭐ |
| Priority (if real) | P2 (P1 if found during an incident) |
| Status | Designed – **not yet performed in the lab** |
| Lab | TC-FS01 with a second data disk, BJ-04 run by `Backup-TechCorpData.ps1` |

## 1. The report

> *"The quarterly restore test of Customer Support's folder says 0 files. The job e-mail is green every day."* – own finding, Q1 restore test (BR-24)

## 2. Environment / context

Six weeks ago the file server got a new disk (`E:`) and
`Departments\Support` was moved there with a DFS folder-target change.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

Move `D:\Shares\Departments\Support` to `E:\Shares\Support` and update the DFS
folder target – users see no difference. The backup job still points at
`D:\Shares` and succeeds every night, just without Support.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | What is in the snapshot? | `Get-TcBackupManifest … \| Where-Object Path -like 'Departments/Support/*' \| Measure-Object` | 0 for six weeks, files before | Data left the job's scope |
| 2 | When did it change? | `Get-TcBackupSnapshot` – Files column | A drop of ~40 files on one day | Matches the disk change |
| 3 | Where is the data now? | `Get-DfsnFolderTarget '\\corp.techcorp.example\dfs\Departments\Support'` | A share on E: | The job needs the new path |
| 4 | Is anything else outside? | DFS targets vs. job sources | Only Support | Scope fixed in one place |

## 5. Root cause

A storage change without updating the backup job. "Job succeeded" only means
"backed up what it was told to".

## 6. Resolution

BJ-04 source extended to `E:\Shares` (backup-jobs.csv + job), an immediate
backup, restore test repeated – PASS. Support files from those six weeks were
never backed up: nothing was lost, the exposure is recorded.

## 7. Verification

The restore test of Support passes; the weekly check compares file counts per
top-level folder with the live share.

## 8. Prevention

- **Change checklist**: every storage / DFS change has an "update backup jobs" step.
- Alert when a snapshot's file count drops by more than 10 % (the ransomware rule only flags 30 %).

## 9. Skills practised

- "Green" ≠ restorable – the restore test is the real check (3-2-1-1-**0**)
- Reading backup manifests to see *what* was protected

## 10. Related

[backup-strategy.md](../../09-backup-disaster-recovery/backup-strategy/backup-strategy.md) · [restore-test-plan.md](../../09-backup-disaster-recovery/restore-testing/restore-test-plan.md)
