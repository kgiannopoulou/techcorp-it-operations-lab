# SC-BCK-005: Ransomware – and the backup share is encrypted too

| Field | Value |
|---|---|
| Scenario ID | SC-BCK-005 |
| Category | Backup & recovery – ransomware resilience |
| Difficulty | ⭐⭐⭐ |
| Priority (if real) | P1 – SEV-1 |
| Status | Designed – recovery from the offsite copy is exercised by the automated drill (FS-06); **not yet performed in the lab** |
| Lab | Isolated lab network; the **old design** (NAS share mapped with a domain account) built first to show why BCK-CHG-001 exists |

## 1. The report

> *"The file server has .locked files everywhere – and the backup console shows no restore points."* – own finding after PB-04 containment (07:40)

## 2. Environment / context

The design this scenario disproves (before BCK-CHG-001/002): TC-NAS01 joined
to the domain, backups on an SMB share writable by `adm-eren.yeager`, and a
cloud **sync** of that share instead of a locked copy.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

**No real ransomware.** With a captured `adm-` credential, a script renames
and overwrites the files on the file server **and** on `\\TC-NAS01\backup`,
and deletes every snapshot it can reach. The cloud sync replicates the damage
overnight.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | NAS repository | `Test-TechCorpBackup.ps1 -Repository \\TC-NAS01\backup` | FAIL – objects missing / renamed | Backups gone |
| 2 | Who wrote there? | NAS log, `4624` events, SMB sessions | `adm-eren.yeager` from TC-FS01 | A domain credential reached the backups |
| 3 | Cloud copy | Provider console | The sync mirrored the deletion | A sync is not a backup |
| 4 | What survives? | Read-only NAS snapshots? Object lock? | Neither existed in the old design | Everything since the last manual USB copy is lost |

## 5. Root cause

Backups reachable with the same credentials as production, and a cloud
*sync* instead of an immutable copy.

## 6. Resolution

In the lab the environment is rebuilt with the **new** design and the attack
repeated: the script cannot authenticate to the NAS (not domain-joined, no
SMB repository), the offsite copy is locked for 30 days, and the backup
itself flags the encrypted snapshot (FS-04). Recovery per RP-06 from the
locked copy.

## 7. Verification

The attack script fails against the NAS; `Test-TechCorpBackup.ps1` FAILs the
suspicious snapshot; the restore from the offsite copy is verified by hash.

## 8. Prevention

BCK-CHG-001 (isolation), BCK-CHG-002 (object lock), tiered admin accounts
(M5/M9), review of privileged logons (M9 log review).

## 9. Skills practised

- Thinking like the attacker: the backups are target number one
- 3-2-1-**1**: why the immutable/offline copy is the one that matters

## 10. Related

[RP-06](../../09-backup-disaster-recovery/recovery-procedures/rp-06-ransomware-and-site-recovery.md) · [PB-04](../../08-cybersecurity/incident-response/playbooks/pb-04-ransomware.md) · [SC-SEC-005](../security/sc-sec-005-sales-files-locked.md)
