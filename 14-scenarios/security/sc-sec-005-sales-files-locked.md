# SC-SEC-005: Every file in the Sales folder ends in ".locked"

| Field | Value |
|---|---|
| Scenario ID | SC-SEC-005 |
| Category | Security – ransomware |
| Difficulty | ⭐⭐⭐ |
| Priority (if real) | P1 – SEV-1 |
| Status | Designed – expected investigation written; **not yet performed in the lab** (evidence pending) |
| Lab | TC-FS01 with shadow copies, lab laptop VM on VLAN 20, **isolated lab network** |

## 1. The report

> *"I can't open any proposal in T:, they're all called .locked and there's a READ_ME file."* – Jean Kirstein, Sales & Marketing Manager (walk-up, 10:05)

## 2. Environment / context

`\\corp.techcorp.example\dfs\Departments\Sales` on TC-FS01; shadow copies at
07:00 and 12:00 on weekdays (file-server.md); Sales users have Modify on their
folder (AGDLP, M5). Several Sales users are connected.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

**No real ransomware, ever.** On the lab laptop, as a lab Sales user, a
short PowerShell loop *renames* every file under the mapped `T:` to
`<name>.locked` (contents untouched) and writes `READ_ME.txt`. Run it from a
scheduled task so it looks like a background process.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Who is writing? | TC-FS01: `Get-SmbOpenFile \| Group ClientComputerName, ClientUserName` | One client (the lab laptop, user `connie.springer`) with hundreds of handles | Source found |
| 2 | Stop it | Defender → isolate the laptop (or cable); `Disable-ADAccount connie.springer`; `Close-SmbSession -ClientComputerName <ip> -Force` | Renaming stops | Contained |
| 3 | Scope | `Get-ChildItem T:\ -Recurse -Filter *.locked \| Measure` ; other departments | Only Sales (the user's rights) | Least privilege limited the damage |
| 4 | Recovery point | `vssadmin list shadows /for=D:` | 07:00 copy, before the first rename at 09:52 | Data loss ≤ 3 h of work |
| 5 | Entry point | Laptop timeline in Defender | Scheduled task created by the user at 09:50 (in a real case: attachment, macro, download) | Rebuild, find the delivery |

## 5. Root cause

(Lab) a script running as the user on one laptop. In reality: whatever ran
that script – the timeline answers it.

## 6. Resolution

1. Laptop rebuilt (never cleaned).
2. Sales folder restored from the 07:00 shadow copy into `Sales-restore`, checked with Jean, swapped in; files changed 07:00–09:52 recovered from users' local copies / OneDrive where possible.
3. Account re-enabled with a new password after the cause is known.
4. Incident report; breach assessment (proposals contain client contact data, but were renamed, not stolen – confirm no exfiltration in firewall logs).

## 7. Verification

No `.locked` files; FSRM / event review quiet; the restored sample opens; the
rebuilt laptop passes `Test-TechCorpHardening.ps1`.

## 8. Prevention

- ASR *advanced protection against ransomware* and the macro rules already in Block; consider **controlled folder access** for Documents on laptops.
- M10: backup copy that a domain account cannot delete (BCK-CHG-001/002); the backup flags encrypted snapshots; restore drill FS-04 and [RP-06](../../09-backup-disaster-recovery/recovery-procedures/rp-06-ransomware-and-site-recovery.md); restore test every quarter (BR-24).
- An FSRM file group for known ransomware extensions on the department shares, with an e-mail alert.

## 9. Skills practised

- Finding the writer from the server side (SMB sessions)
- Containment order: device → account → share
- Restoring from shadow copies under pressure; RPO in practice

## 10. Related

- [PB-04](../../08-cybersecurity/incident-response/playbooks/pb-04-ransomware.md) · [file-server.md](../../03-windows-server/file-services/file-server.md) · SC-ACC-004 (Recycle Bin)
