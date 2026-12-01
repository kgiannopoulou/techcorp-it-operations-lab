# RP-03: Active Directory Recovery

| Field | Value |
|---|---|
| Runbook ID | RP-03 |
| Covers | FS-07 domain controller lost · FS-08 objects/OU deleted · GPO damaged |
| Backup jobs | BJ-01/02 (DC images), BJ-06 (system state), BJ-07 (GPOs) |
| Target | Objects: 1 h · a DC: 1 business day (BR-22) |
| Runs on | TC-DC02 / TC-DC01 (adm- account), DSRM for authoritative restore |
| Status | Designed – lab run pending |

## 1. Which tool for which problem

| Problem | Tool | Restore from backup? |
|---|---|---|
| User, group or OU deleted (≤ 180 days) | **AD Recycle Bin** (enabled in M5) | No |
| Attributes changed wrongly (e.g. a bulk script) | Re-run the M5 deploy from the CSVs – it converges | No |
| GPO edited wrongly / deleted | `Restore-GPO` from BJ-07 | GPO backup only |
| One DC dead, the other healthy | **Rebuild** the dead DC | No |
| Object gone and the Recycle Bin cannot help (deleted > 180 days, or the Recycle Bin copy was purged) | **Authoritative restore** from system state (BJ-06) | Yes |
| **Both** DCs lost / AD database corrupt everywhere | Restore TC-DC01 image or system state (BJ-01/06), rebuild TC-DC02 | Yes |

**Never** restore a DC from a backup older than the tombstone lifetime
(180 days) – the job retention keeps AD backups ≤ 150 days and CI enforces it.

## 2. Deleted objects – Recycle Bin (FS-08)

```powershell
# what was deleted, newest first
Get-ADObject -Filter 'isDeleted -eq $true' -IncludeDeletedObjects -Properties whenChanged, lastKnownParent |
    Sort-Object whenChanged -Descending | Select-Object -First 20 Name, lastKnownParent, whenChanged
# parent OU first, then its children
Get-ADObject -Filter 'Name -eq "Sales" -and isDeleted -eq $true' -IncludeDeletedObjects | Restore-ADObject
Get-ADObject -Filter 'lastKnownParent -eq "OU=Sales,OU=Users,OU=TechCorp,DC=corp,DC=techcorp,DC=example"' -IncludeDeletedObjects | Restore-ADObject
```

Group memberships come back with the users (that is what the Recycle Bin
adds). Then: `Set-ADOrganizationalUnit … -ProtectedFromAccidentalDeletion $true`,
delta sync (`Start-ADSyncSyncCycle -PolicyType Delta` on TC-SYNC01), and
`Test-TechCorpAd.ps1`.

## 3. Domain controller lost, the other healthy (FS-07)

1. On TC-DC02: `repadmin /replsummary`, `dcdiag /q` – TC-DC02 is healthy apart from replication to DC01.
2. **Seize** the FSMO roles held by TC-DC01 (it will never come back as it was):

   ```powershell
   Move-ADDirectoryServerOperationMasterRole -Identity TC-DC02 `
       -OperationMasterRole SchemaMaster, DomainNamingMaster, PDCEmulator, RIDMaster, InfrastructureMaster -Force
   ```

3. **Metadata clean-up**: delete the TC-DC01 computer object in *Active
   Directory Users and Computers* → *Domain Controllers* ("This DC is
   permanently offline") – it removes the NTDS settings; then remove TC-DC01
   from *Sites and Services* and its DNS records (A, NS, `_msdcs` SRV).
4. Make TC-DC02 the time source (PDC emulator, [ad-ds-deployment.md](../../03-windows-server/active-directory/ad-ds-deployment.md)) and point DHCP option 6 at 10.10.30.12 first.
5. Build a **new** TC-DC01 (same name and IP are fine after the clean-up) from
   [server-build.md](../../03-windows-server/installation/server-build.md), promote it, wait for replication.
6. Move the roles back to TC-DC01 (without `-Force`) and restore the DHCP DNS order.

## 4. Authoritative restore of a subtree (when the Recycle Bin cannot help)

On TC-DC01, with the backup from **before** the deletion:

1. `bcdedit /set safeboot dsrepair` → restart → log on as `.\Administrator` with the **DSRM password** (vault).
2. `wbadmin get versions -backupTarget:\\TC-NAS01\system-state` → pick the version.
3. `wbadmin start systemstaterecovery -version:<MM/dd/yyyy-HH:mm> -backupTarget:\\TC-NAS01\system-state -quiet`
4. Before rebooting, mark the subtree authoritative:

   ```text
   ntdsutil
   activate instance ntds
   authoritative restore
   restore subtree "OU=Sales,OU=Users,OU=TechCorp,DC=corp,DC=techcorp,DC=example"
   quit
   quit
   ```

5. `bcdedit /deletevalue safeboot` → restart normally. Replication pushes the
   restored objects to TC-DC02 (higher version numbers win). Back-links (group
   memberships) are fixed with the LDIF file ntdsutil writes – `ldifde -i -f <file>.ldf`.
6. Everything else in AD is as it was **before** the restore point only if it
   was not marked authoritative – that is why only the subtree is marked.

## 5. Both domain controllers lost

Restore TC-DC01 from its VM image (BJ-01) or system state (BJ-06) – Windows
Server's virtualisation safeguards (VM-GenerationID) protect an image restore
on Hyper-V. As it is the **only** DC, mark SYSVOL authoritative (DFSR:
`msDFSR-Options = 1` on its subscription object, as in Microsoft's
"authoritative synchronization of DFSR-replicated SYSVOL"). Then rebuild
TC-DC02 by promotion. Reset the `krbtgt` password twice (10 h apart) if the
cause was an attacker.

## 6. GPO damaged

```powershell
Get-ChildItem \\TC-NAS01\config-drop\gpo   # newest folder before the bad change
Restore-GPO -Name 'C-AllComputers-SecurityBaseline' -Path \\TC-NAS01\config-drop\gpo\2027-03-14
```

A deleted GPO: `Import-GPO -BackupGpoName <name> -TargetName <name> -CreateIfNeeded -Path …`
then re-link it ([gpo-plan.csv](../../03-windows-server/group-policy/gpo-plan.csv) has the links).

## 7. Verification

`dcdiag /q` and `repadmin /replsummary` clean on both DCs ·
`Test-TechCorpAd.ps1` PASS · a user from the restored OU signs in on a laptop ·
`Get-TechCorpPrivilegedAccessReport.ps1` – nobody gained rights in the restore.

## Rollback

The Recycle Bin restore is reversible (delete again). An authoritative restore
is **not** – take a system-state backup of the current state first
(`wbadmin start systemstatebackup`) before step 3 of section 4.

Related: [SC-ACC-004](../../14-scenarios/accounts/sc-acc-004-deleted-user-recycle-bin.md) · [SC-BCK-003](../../14-scenarios/backup/sc-bck-003-dc01-will-not-boot.md)
