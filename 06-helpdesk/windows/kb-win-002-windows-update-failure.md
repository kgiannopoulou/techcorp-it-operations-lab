# KB WIN-002: Windows Update Fails

| Field | Value |
|---|---|
| Document ID | HD-KB-WIN-002 |
| Category | Software |
| Typical priority | P3 – the laptop works; becomes P2 for a security update older than the BR-16 deadline (14 days, critical 72 h) |
| Applies to | Windows 11 Pro laptops, update rings (Intune – [M7](../../05-microsoft-365/intune/README.md)) |
| Related | [KB WIN-001 Slow computer](kb-win-001-slow-computer.md) · [hardening baseline](../../08-cybersecurity/hardening/hardening-baseline.csv) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"Windows says updates failed and it keeps asking me to restart."* – or IT
> sees it first: the laptop is *not compliant* (missing updates) in Intune.

## 2. Questions to ask

| Question | Why |
|---|---|
| What does *Settings → Windows Update* say? Error code (0x8…)? | The code points to the cause |
| How long since the last restart? | Many updates need two restarts |
| Is the laptop usually at home / on battery / closed? | Updates download and install only when it is on and online |
| Did it run out of space or show a "not enough space" message? | Feature updates need ~20 GB |

## 3. First checks

1. Restart (a real restart), then *Check for updates* again.
2. Free space on C: ≥ 20 GB.
3. On power, online, VPN not required (updates come from Microsoft, not the office).
4. *Settings → Windows Update → Update history*: which update fails, with which code.
5. Is the update **paused** by IT in the ring (known bad update)? Then the failure is expected – tell the user.

## 4. Diagnostic commands

```powershell
# Last installed updates and their dates
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 5 HotFixID, Description, InstalledOn
# Windows Update client errors in the last 7 days (event 20 = install failure, with the code)
Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WindowsUpdateClient'; StartTime = (Get-Date).AddDays(-7) } |
    Where-Object Id -in 20, 25, 31 | Select-Object TimeCreated, Id, Message
# Service state (should be Manual/Running when needed, never Disabled)
Get-Service wuauserv, bits, cryptsvc | Select-Object Name, Status, StartType
# Component store health (read-only check, takes 1-2 min)
DISM /Online /Cleanup-Image /ScanHealth
```

| Code / finding | Meaning | Fix (§6) |
|---|---|---|
| `0x80070070` | Not enough disk space | Free space |
| `0x800f081f`, `0x800f0831` | Component store damaged / missing source | DISM repair |
| `0x80240034`, `0x80244022` | Download failed / service unavailable | Network / retry, reset components |
| `0x80070002` | Files missing in the download cache | Reset components |
| Service `Disabled` | Somebody (or a "tuning" tool) disabled it | Re-enable – policy violation, note it |
| ScanHealth: *component store is repairable* | Corruption | DISM RestoreHealth + SFC |

## 5. Possible root causes

Not enough free space · laptop rarely on long enough · corrupted update cache
or component store · services disabled · a known faulty update (paused in the
ring) · third-party AV/VPN interfering (not allowed on TechCorp laptops).

## 6. Confirmed solutions

```powershell
# Run as the device's local admin (LAPS) or adm- account, in an elevated PowerShell
# 1. Repair the component store, then system files
DISM /Online /Cleanup-Image /RestoreHealth
sfc /scannow
# 2. Reset the update cache (services stopped first, folders renamed - not deleted - for rollback)
Stop-Service wuauserv, bits, cryptsvc -Force
Rename-Item C:\Windows\SoftwareDistribution SoftwareDistribution.old
Rename-Item C:\Windows\System32\catroot2 catroot2.old
Start-Service cryptsvc, bits, wuauserv
```

Expected: DISM ends with *The restore operation completed successfully*; SFC
with *did not find any integrity violations* or *successfully repaired*; the
next *Check for updates* downloads again from 0 %. Delete the `.old` folders
after the update succeeds.

As a last resort: Windows 11 *System → Recovery → Fix problems using Windows
Update* (reinstalls the current version, keeps apps and files).

## 7. Verification

- *Update history* shows the update *Successfully installed*.
- Laptop is *compliant* in Intune within 24 h (or `Test-TechCorpEndpoint.ps1` – patch check PASS).

## 8. Escalation

- Same failure on several laptops → known issue: check *Microsoft 365 admin
  center → Windows release health*, pause the update in the ring, problem record.
- Repair fails twice → reinstall the laptop from the [build procedure](../../04-endpoint-management/windows-11/laptop-build.md) (data is in OneDrive; 2 h).
