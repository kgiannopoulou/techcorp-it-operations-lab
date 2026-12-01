# RP-04: Microsoft 365 Restore

| Field | Value |
|---|---|
| Runbook ID | RP-04 |
| Covers | FS-11 old SharePoint files · deleted mail · deleted user / team · OneDrive encrypted |
| Backup jobs | BJ-08 (Exchange Online), BJ-09 (OneDrive, SharePoint, Teams files) |
| Target | RTO ≤ 4 h (BR-22) |
| Runs on | Admin PC, `adm-` cloud account (SharePoint / Exchange admin roles) |
| Status | Designed – lab tenant run pending (the lab tenant has native retention only) |

## 1. Microsoft's retention first – it is fast but limited

| Lost | Native recovery | How long | Who |
|---|---|---|---|
| File in OneDrive / SharePoint | Recycle bin → second-stage recycle bin | **93 days** in total | User / site admin |
| Many files changed (sync error, ransomware) | *Restore your OneDrive* / *Restore this library* | **30 days** | User / IT |
| E-mail deleted and emptied | *Recover deleted items* (Recoverable Items) | **30 days** – raised from the default 14 (BCK-CHG-005) | User / IT |
| User deleted | Entra ID *Deleted users* (mailbox + OneDrive come back) | **30 days** | IT |
| Team / Microsoft 365 group deleted | Entra ID *Deleted groups* → restore (site, mailbox, team) | **30 days** | IT |
| Leaver's OneDrive | Kept for the manager (M6 leaver process) | Retention setting | IT |

Prerequisite (BCK-CHG-005), once and in the joiner process:

```powershell
Get-Mailbox -ResultSize Unlimited | Set-Mailbox -RetainDeletedItemsFor 30
```

## 2. Beyond that – the backup service

Anything older, purged, or damaged in Microsoft 365 **and** in its recycle
bins (an attacker with an admin account can empty them) → BJ-08/09:

1. Backup service console (EU) → user / site → browse by **date**.
2. Restore to the **original location with a new name** or to an
   alternate folder (`Restored-2027-03-15`) – never overwrite.
3. Large restores (a whole site): run outside working hours; SharePoint
   throttles; tell the owner the expected time.

## 3. Common cases

```powershell
# mailbox item search across the recoverable items (Exchange Online PowerShell)
Get-RecoverableItems -Identity jean.kirstein@techcorp.example -SubjectContains 'Offer' -FilterStartTime (Get-Date).AddDays(-30)
Restore-RecoverableItems -Identity jean.kirstein@techcorp.example -SubjectContains 'Offer'

# deleted Microsoft 365 group (Team) - Graph
Get-MgDirectoryDeletedItemAsGroup | Select-Object DisplayName, Id, DeletedDateTime
Restore-MgDirectoryDeletedItem -DirectoryObjectId <id>
```

OneDrive encrypted by ransomware on a laptop: contain first
([PB-04](../../08-cybersecurity/incident-response/playbooks/pb-04-ransomware.md)),
then *OneDrive settings → Restore your OneDrive* to a time before the
encryption; files older than 30 days of damage → backup service.

## 4. Verification

The owner opens the restored files / mail; version history shows the
restored version; for a group: the Team, its SharePoint site and its
mailbox are all back (`Test-TechCorpM365.ps1` team rows PASS).

## 5. Lab

The lab tenant has no backup-service licence. FS-11 in the lab shows the
**gap**: delete files, empty both recycle bins → no native way back. That is
the evidence for paying for BJ-08/09 (€480 / year, BR-31).

## Rollback

Restores go to new names or folders – remove them if the owner chooses the
current version.

Related: [sharepoint-and-onedrive.md](../../05-microsoft-365/sharepoint/sharepoint-and-onedrive.md) · [SC-BCK-006](../../14-scenarios/backup/sc-bck-006-teams-files-gone-100-days.md) · [SC-M365-003](../../14-scenarios/microsoft-365/sc-m365-003-leaver-mailbox-deleted.md)
