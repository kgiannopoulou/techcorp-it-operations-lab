# PB-04: Ransomware

| Field | Value |
|---|---|
| Document ID | SEC-PRC-014 |
| Owner | IT Specialist |
| Status | Draft |
| Last reviewed | 2026-11-30 |
| Default severity | **SEV-1** |

**Triggers:** files on `\\corp.techcorp.example\dfs` or OneDrive renamed to an
unknown extension or unreadable; a ransom note (`README`, `HOW_TO_DECRYPT`);
Defender *ransomware activity* alert; many users report "my files won't open".

## First 15 minutes – stop the spread

1. **Find the device that is writing** – it is a laptop, not the server:
   - TC-FS01: `Get-SmbOpenFile | Group-Object ClientComputerName, ClientUserName | Sort Count -Desc` – the client with hundreds of open files;
   - an FSRM file-screen notification (SRMSVC in the Application log) names the user, if the ransomware writes a screened file type;
   - Defender portal: the alerting device.
2. **Isolate that device** (Defender → *Isolate device*), or pull its network cable / turn Wi-Fi off. Don't power it off.
3. **Disable the user account** that is writing and revoke its sessions (PB-02 step 1) – ransomware writes with the user's rights.
4. Still spreading or the source is unknown → **disconnect TC-FS01's data share**: `Close-SmbSession -Force` and `Revoke-SmbShareAccess` for the department share, or take TC-FS01 off the network. A stopped file server is better than an encrypted one.
5. Call the Decision maker (SEV-1) and the external IT partner. Start the timeline.

## Assess

| Question | Where |
|---|---|
| Which folders, how many files, since when? | FSRM / file timestamps; `Get-ChildItem -Recurse \| Where LastWriteTime -gt <start>` |
| Are backups and shadow copies intact? | `vssadmin list shadows /for=D:`; backup console and the **offline / immutable copy** (M10); `Test-TechCorpBackup.ps1` flags snapshots that already contain encrypted files |
| Was data stolen before encryption ("double extortion")? | Firewall logs for large uploads from the device; Defender timeline |
| Personal data involved? | HR / Finance folders → GDPR 72 h clock (incident-response-plan.md §7) |
| How did it get in? | The device's timeline: phishing, RDP, USB, vulnerable software |

**TechCorp does not pay.** The decision is the Executive's, but the plan
assumes recovery from backups.

## Recover

1. Rebuild the source laptop (never clean it).
2. Restore the affected folders from the latest clean **shadow copy** (Previous Versions, twice a day – RPO ≤ 12 h on working days) or from backup (BR-21: RPO ≤ 24 h; BR-22: RTO ≤ 1 working day for the server).
3. Restore into a new folder first, check a sample with the owner, then replace.
4. OneDrive / SharePoint: *Restore your OneDrive* / *Restore this library* to a time before the encryption (30 days).
5. Re-enable the user with a new password and MFA re-registration; watch for 7 days.

## Close

Incident report within 5 days; breach register; insurer informed; what
stopped it from spreading further, what would have stopped it earlier
(ASR *advanced protection against ransomware*, controlled folder access,
macro rules).

Related: [file-server.md](../../../03-windows-server/file-services/file-server.md) (shadow copies, file screens) ·
[SC-SEC-005](../../../14-scenarios/security/sc-sec-005-sales-files-locked.md) · M10 backup and recovery: [RP-06](../../../09-backup-disaster-recovery/recovery-procedures/rp-06-ransomware-and-site-recovery.md)
