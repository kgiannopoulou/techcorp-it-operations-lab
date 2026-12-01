# SC-BCK-006: "The client mock-ups in our Team channel are gone – we last used them in August"

| Field | Value |
|---|---|
| Scenario ID | SC-BCK-006 |
| Category | Backup & recovery – Microsoft 365 |
| Difficulty | ⭐⭐ |
| Priority (if real) | P3 |
| Status | Designed – **not yet performed in the lab tenant** |
| Lab | Lab tenant (native retention only – that is the point of the scenario) |

## 1. The report

> *"We need the client mock-ups from the 'Client X' channel for a follow-up. The folder is empty."* – Levi Ackerman, Development Team Lead

## 2. Environment / context

Teams files live in the team's SharePoint site. A developer "cleaned up" the
channel 100 days ago. The two SharePoint recycle bins keep items for **93
days** in total.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

Delete the folder, then empty the first- and second-stage recycle bins (this
stands in for the 93 days passing).

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Site recycle bin (both stages) | SharePoint site → Recycle bin | Empty | Past 93 days |
| 2 | Restore this library | Library settings | Only 30 days back | Not enough |
| 3 | Who deleted it and when | Purview audit search, `FileDeleted` | A team member, 100 days ago | Accident, not attack |
| 4 | Backup service | BJ-09 → site → 100 days ago | Folder present (production) / **nothing** (lab tenant) | The backup is the only way |

## 5. Root cause

Native retention is built for "oops" within weeks – it is not a backup (BR-20).

## 6. Resolution

Production: restore the folder from BJ-09 to `Restored-<date>` in the same
library. Lab: documented as the gap that justifies the €480/year backup service.

## 7. Verification

Levi opens the restored files; version history shows the restore.

## 8. Prevention

- Retention label "Client deliverables – 3 years" on the Development site (M13 policies).
- Teach the team: deleting in Teams *Files* is a SharePoint delete.

## 9. Skills practised

- Microsoft 365 retention limits per workload
- Using the audit log to answer "who and when"

## 10. Related

[RP-04](../../09-backup-disaster-recovery/recovery-procedures/rp-04-microsoft-365-restore.md) · FS-11
