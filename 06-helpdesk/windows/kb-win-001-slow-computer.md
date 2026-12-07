# KB WIN-001: "My Computer Is Slow"

| Field | Value |
|---|---|
| Document ID | HD-KB-WIN-001 |
| Category | Device / Software |
| Typical priority | P3 – one user, still working; P2 if a whole department is slow (then it is probably not the laptops) |
| Applies to | Windows 11 Pro laptops (Standard, Developer, Creative tiers) |
| Related | [endpoint-troubleshooting.md](../../04-endpoint-management/troubleshooting/endpoint-troubleshooting.md) · [KB NET-001](../networking/kb-net-001-no-internet.md) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"Everything is so slow today."* – "slow" is a symptom, not a fault. Find out
> **what** is slow (start-up, one app, files, internet) and **since when**.

## 2. Questions to ask

| Question | Why |
|---|---|
| What exactly is slow – starting the laptop, one program, opening files from S:, websites, Teams? | Points to CPU/RAM, an app, the file server, or the network |
| Since when? After an update, a new program, a move to another desk? | Recent change |
| Is it slow for colleagues too? | Many users → server/network (not this KB) |
| When did you last restart (not close the lid – *restart*)? | Fast Startup means "shut down" is not a restart; uptime of weeks is common |
| Is the fan loud, is the laptop hot? | Thermal throttling / runaway process |

## 3. First checks

1. **Uptime:** *Task Manager → Performance → CPU → Up time*. More than 7 days → restart first (pending updates also slow the laptop).
2. **Task Manager → Processes**, sort by CPU, Memory, Disk: one process at the top for minutes?
3. **Power mode:** *Settings → System → Power* – *Best performance* on AC; battery saver off.
4. **Free disk space** on C: (below 10 % slows Windows and blocks updates).
5. **Defender full scan running?** (`MsMpEng.exe` high CPU) – normal once a week; wait or schedule.

## 4. Diagnostic commands

```powershell
# Uptime - a laptop that has not restarted for weeks
(Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
# Top 5 processes by CPU time and by memory
Get-Process | Sort-Object CPU -Descending | Select-Object -First 5 Name, Id, CPU, @{n='MemMB';e={[int]($_.WorkingSet64/1MB)}}
Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 5 Name, Id, @{n='MemMB';e={[int]($_.WorkingSet64/1MB)}}
# Free space on C:
Get-Volume -DriveLetter C | Select-Object SizeRemaining, Size, @{n='FreePct';e={[int](100*$_.SizeRemaining/$_.Size)}}
# Disk health (SMART summary)
Get-PhysicalDisk | Select-Object FriendlyName, MediaType, HealthStatus, OperationalStatus
# Start-up apps that slow sign-in
Get-CimInstance Win32_StartupCommand | Select-Object Name, Command, Location
# Is a reboot pending? (updates waiting)
Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
```

Or run the endpoint check, which covers most of the above in one go:
`07-powershell/endpoint/Test-TechCorpEndpoint.ps1`.

| Result | Meaning |
|---|---|
| Uptime > 7 days, reboot pending | Restart fixes most "slow" tickets – then re-check |
| One process at 25–100 % CPU for minutes | That app (or a stuck update/indexer) – see causes |
| Memory > 90 % used | Too many browser tabs / Docker / VMs on a 16 GB laptop; Developer tier has 32 GB |
| `HealthStatus` ≠ Healthy | Failing SSD – back up OneDrive status, replace (escalate) |
| C: free < 10 % | Clean up (Storage Sense, Downloads, old Docker images) |

## 5. Possible root causes

| Cause | Clue |
|---|---|
| No restart for weeks, updates pending | Uptime, RebootRequired key |
| Runaway process (Teams, browser tab, OneDrive initial sync, search indexer) | Task Manager top process |
| Low memory for the workload | Memory > 90 %, disk activity from paging |
| Full disk | Free space < 10 % |
| Thermal throttling (blocked vents, on a bed/sofa) | Hot, loud, CPU speed low in Task Manager |
| Failing SSD | SMART warning, event 7 / 153 in the System log |
| Network/file-server slowness mistaken for laptop slowness | Only S: or websites slow → network/server tickets |

## 6. Confirmed solutions

| Cause | Fix |
|---|---|
| Uptime / updates | Restart; install pending updates |
| Runaway process | End task once; if it repeats – update or reinstall the app from the [app catalogue](../../04-endpoint-management/software-installation/app-catalogue.csv) |
| Memory | Close unused apps; Developer: limit WSL2/Docker memory (`.wslconfig`); upgrade tier if the job needs it (manager approval) |
| Disk | Storage Sense on; move personal files to OneDrive (Files On-Demand) |
| Thermal | Clean vents, use on a desk or the dock |
| SSD | Replace under warranty; user works on the spare laptop (data is in OneDrive) |

## 7. Verification

The task the user called slow is timed before and after (e.g. "Excel opens
the budget in 40 s → 6 s"). Ask the user to confirm the next morning – slowness
that returns after a restart is a different cause.

## 8. Escalation

- Disk or hardware warning → laptop vendor warranty (next business day on-site).
- Several users slow at the same time → not a laptop problem: check the file
  server and network ([server health](../../07-powershell/maintenance/Get-TechCorpServerHealth.ps1), monitoring).
