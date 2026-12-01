# RP-06: Recovery after Ransomware or Site Loss

| Field | Value |
|---|---|
| Runbook ID | RP-06 |
| Covers | FS-04 ransomware on the shares · FS-06 file server and NAS lost · fire, flood, theft |
| Backup jobs | BJ-04 (shares), BJ-01 … BJ-05 (images), offsite copy with 30-day lock |
| Target | Shares: RTO 4 h after containment · whole site: see the [DR plan](../disaster-recovery-plan.md) |
| Runs on | A **clean** admin PC (rebuilt or never joined to the infected network) |
| Status | Shares part tested in the automated drill (FS-04, FS-06); lab run pending |

Containment comes first and is in
[PB-04](../../08-cybersecurity/incident-response/playbooks/pb-04-ransomware.md).
This runbook starts when the spreading has stopped.

## 1. Find the last clean restore point

Ransomware is often in the network **before** files are encrypted, and the
next scheduled backup happily stores encrypted files. So:

1. **When did the damage start?** Oldest `.locked`/renamed file
   (`Get-ChildItem -Recurse | Sort-Object LastWriteTime | Select-Object -First 5`),
   FSRM / Defender alerts, the timeline in PB-04.
2. **Which snapshots are already infected?** The backup flags them itself:

   ```powershell
   .\Test-TechCorpBackup.ps1 -Repository \\TC-NAS01\backup\files   # FAIL "newest snapshot … is suspicious"
   Import-Module .\07-powershell\modules\TechCorp.Backup\TechCorp.Backup.psd1
   Get-TcBackupSnapshot -Repository \\TC-NAS01\backup\files -Job BJ-04-TC-FS01 |
       Format-Table Id, Time, Files, Suspicious, Anomaly
   ```

3. Restore point = newest snapshot **before** the start time that is
   complete and not suspicious – `Restore-TechCorpData.ps1 -Before <start>`
   picks it and warns about the snapshots it skipped.
4. Keep the infected snapshots – they are evidence, and retention would
   delete them anyway.

## 2. Restore the shares (FS-04)

```powershell
.\Restore-TechCorpData.ps1 -Repository \\TC-NAS01\backup\files -Job BJ-04-TC-FS01 `
    -Before '2027-03-15 13:10' -Include 'Departments/Sales' `
    -Destination D:\Restore\INC-2027-0007 -Ticket INC-2027-0007
```

1. Move the encrypted folder to `D:\Quarantine\INC-2027-0007` (do not delete).
2. Restore into `D:\Restore\…`, script verifies every hash.
3. The department manager checks a sample.
4. Move the restored folder into place; permissions inherit (M5).
5. Files changed between the restore point and the infection: ask users;
   check OneDrive copies.

## 3. NAS also lost or encrypted (FS-06)

The offsite copy is locked for 30 days – the attacker cannot have deleted it.

1. New or wiped NAS (or any Windows server with enough disk for the restore).
2. Offsite storage account → credentials and **encryption key** from the vault /
   the sealed envelope (without the key the copy is unreadable).
3. Restore in the DR order: DC → file server image → newest file snapshot:

   ```powershell
   .\Restore-TechCorpData.ps1 -Repository <offsite copy> -Job BJ-04-TC-FS01 -Destination D:\Shares-restore -Ticket INC-2027-0007
   ```

4. Data loss = time since the last offsite copy (worst case before
   BCK-CHG-004: ~21 h at 16:00; with the 13:00 copy: ≤ 11 h).
5. Restore time = internet download – [DR plan §5](../disaster-recovery-plan.md#5-how-long-does-a-restore-from-the-cloud-take).

## 4. Before reconnecting anything

| Check | Why |
|---|---|
| The entry point is found and closed (PB-04) | Otherwise it happens again tonight |
| Every restored server is patched and passes `Test-TechCorpHardening.ps1` | The image is from before the attack – and before the fix |
| All admin passwords and `krbtgt` (twice) reset; break-glass accounts checked | The attacker had credentials |
| The NAS and backup suite credentials changed | Same |
| A new **full** backup + offsite copy before users return | The next incident should not start from zero |

## 5. Verification

`Test-TechCorpBackup.ps1 -Full` all PASS on the new repository · no
`*.locked` files (`Get-ChildItem -Recurse -Filter *.locked`) · daily check
green · managers confirm their folders.

## Rollback

Nothing is deleted: quarantine and infected snapshots are kept until the
incident is closed and the insurer / authority (GDPR Art. 33) no longer needs
them.

Related: [SC-SEC-005](../../14-scenarios/security/sc-sec-005-sales-files-locked.md) · [SC-BCK-005](../../14-scenarios/backup/sc-bck-005-backups-encrypted-too.md) · [restore drill report](../../16-reports/backup/restore-drill-2026-12-01.md)
