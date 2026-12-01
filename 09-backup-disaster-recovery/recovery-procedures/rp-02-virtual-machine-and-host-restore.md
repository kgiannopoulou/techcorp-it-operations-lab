# RP-02: Restore a Virtual Machine or the Whole Hyper-V Host

| Field | Value |
|---|---|
| Runbook ID | RP-02 |
| Covers | FS-09 VM does not boot · FS-10 TC-HV01 lost |
| Backup jobs | BJ-01, BJ-02, BJ-03, BJ-05 (nightly VM images) |
| Target | RTO ≤ 1 business day per server (BR-22) |
| Runs on | NAS backup suite console (MGMT VLAN) · TC-HV01 |
| Status | Designed – lab run pending (lab: Windows Server Backup bare-metal recovery) |

## 1. Decide: fix, restore or rebuild?

| Situation | Do |
|---|---|
| VM boots to an error after an update, < 1 h to fix is likely | Fix first (Startup Repair, uninstall update from WinRE) – a restore loses today's changes |
| VM unrecoverable, data matters (TC-FS01) | **Restore** last night's image (this runbook) + today's files from BJ-04 |
| A **domain controller** with the other DC healthy | **Do not restore** – rebuild ([RP-03](rp-03-active-directory-recovery.md)) |
| TC-SYNC01 | Rebuild from the exported configuration is as fast as a restore; restore if the export is old |
| Host hardware failed | Vendor NBD call **and** section 4 now |

## 2. Restore one VM (TC-FS01 example)

1. Shut down the broken VM; rename it `TC-FS01-broken` (evidence, rollback).
2. Suite console → *Restore* → *Entire VM* → newest **verified** restore point →
   **restore as a new VM** (`TC-FS01-restored`), network **disconnected**.
3. Start it, sign in with the local account / `adm-`, check:
   - `Get-Volume` – D: present, size as before;
   - `Get-SmbShare` – Company, Departments, Managers, IT$;
   - event log: no disk or NTDS errors.
4. Shut down `TC-FS01-broken`, connect the restored VM to VLAN 30, start.
5. Bring the data forward: files changed since the image (21:30) come from
   BJ-04 (four runs a day):

   ```powershell
   .\Restore-TechCorpData.ps1 -Repository \\TC-NAS01\backup\files -Job BJ-04-TC-FS01 `
       -Destination D:\Restore\since-image -Ticket INC-2027-0012
   ```

   Compare and copy back what changed after 21:30 (the script's record lists
   the snapshot; `robocopy D:\Restore\since-image\… D:\Shares\… /XO /E` copies
   only newer files).
6. Verify (section 5), then delete `TC-FS01-broken` after 7 days.

## 3. Restore order after losing several VMs

TC-DC01 → (network checks) → TC-FS01 → TC-SYNC01 → TC-DC02 rebuilt from
TC-DC01. Start each one only when the previous one passes its checks; a
file server without a DC gives "trust relationship" errors and wastes time.

## 4. Host lost (FS-10)

| Step | Detail |
|---|---|
| 1 | Microsoft 365 keeps working – tell staff to use OneDrive/Teams for today |
| 2 | Vendor call (3-year NBD warranty) – parts next business day |
| 3 | Meanwhile: a temporary Hyper-V host (spare desktop with enough RAM, or a loan server) – Windows Server evaluation is fine for weeks |
| 4 | Install Hyper-V with the same virtual switch name, VLAN 30 tagged on the VM adapters; connect it to TC-HV01's trunk ports Gi1/0/42–43 (VLANs 10, 30 – [switch-port-plan.csv](../../02-network-infrastructure/switching/switch-port-plan.csv)) |
| 5 | Restore the VMs from TC-NAS01 in the order in section 3 |
| 6 | When TC-HV01 is repaired: live-migrate or restore the VMs back, retire the temporary host |

Lab: the same exercise on VirtualBox – delete the lab VMs and restore them
from the Windows Server Backup images on the lab NAS disk
(*bare-metal recovery* from the Windows Server ISO).

## 5. Verification

```powershell
.\Get-TechCorpServerHealth.ps1 -ComputerName TC-FS01        # disks, services from server-roles.csv
.\Test-TechCorpServicePort.ps1                              # 445/135/5985 answer
.\Test-TechCorpAd.ps1 -FileServer TC-FS01                   # shares + NTFS as planned
```

Plus: a user from each department opens their drive; a test print.

## Rollback

The broken VM is kept (renamed, stopped) until the restored one has run a
full business day without problems.

Related: [disaster-recovery-plan.md](../disaster-recovery-plan.md) · [RP-03](rp-03-active-directory-recovery.md)
