# KB PRN-001: Printer Offline

| Field | Value |
|---|---|
| Document ID | HD-KB-PRN-001 |
| Category | Printing & scanning |
| Typical priority | P3 (one user); P2 if TC-PRN01 is down for everyone or TC-PRN02 on Finance payroll day |
| Applies to | TC-PRN01 (colour MFP, 10.10.40.10), TC-PRN02 (Finance mono, 10.10.40.11), queues on the print server TC-FS01 |
| Related | [printing.md](../../04-endpoint-management/printers/printing.md) · [SC-M365-002 scans not arriving](../../14-scenarios/microsoft-365/sc-m365-002-scans-not-arriving.md) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"My printer says Offline and nothing comes out."*

Laptops never print to the printer directly: **laptop → `\\TC-FS01\TC-PRN01`
(SMB) → print server → printer (TCP 9100)**. "Offline" can be on either hop.

## 2. Questions to ask

| Question | Why |
|---|---|
| Which printer? Is it on, any message on its panel (paper jam, toner, error)? | Half of "offline" tickets are at the printer |
| Just you or everyone? | One user → laptop queue; everyone → server or printer |
| From the office or from home? | From home printing to the office is not supported without VPN – expected |
| Do the copier and scan functions work? | Printer is alive on the network |

## 3. First checks

1. **At the printer:** powered on, no error on the panel, network cable/link light, IP on the network report page = 10.10.40.10.
2. **Print queue on TC-FS01:** *Print Management → Printers* – status, stuck jobs.
3. **On the laptop:** *Settings → Bluetooth & devices → Printers* – is the queue `\\TC-FS01\TC-PRN01` (not a WSD or direct-IP copy someone added)?

## 4. Diagnostic commands

```powershell
# On the laptop - which printers and ports does it use?
Get-Printer | Select-Object Name, Type, PortName, PrinterStatus
# Can the laptop reach the print server? (SMB, allowed STAFF -> SERVERS)
Test-NetConnection TC-FS01 -Port 445
# On / against the print server (adm- account) - can the SERVER reach the printer?
Invoke-Command -ComputerName TC-FS01 { Test-NetConnection 10.10.40.10 -Port 9100 }
Get-PrintJob -ComputerName TC-FS01 -PrinterName TC-PRN01 | Select-Object Id, UserName, JobStatus, SubmittedTime
Get-Service -ComputerName TC-FS01 -Name Spooler | Select-Object Status
```

| Result | Meaning |
|---|---|
| Port is `WSD-…` or `IP_10.10.40.10` on the laptop | A direct queue added by hand – STAFF → PRINTERS 9100 is allowed, but it bypasses the server (no driver control); remove it |
| TC-FS01:445 fails from the laptop | Network / firewall path – not a printer problem ([KB NET-001](../networking/kb-net-001-no-internet.md)) |
| Server → printer 9100 fails | Printer off/network down, wrong IP, or the PRINTERS VLAN port |
| Job stuck *Error / Printing* at the top of the queue | It blocks every job behind it |
| Spooler stopped | Server-side outage – everyone affected |

## 5. Possible root causes

Printer powered off / asleep and not waking · paper jam or empty toner ·
printer got a different IP (should be a DHCP reservation/static) · a stuck job
blocks the queue · spooler service crashed on TC-FS01 · wrong local queue on
the laptop · driver update on the server not yet on the client.

## 6. Confirmed solutions

| Cause | Fix |
|---|---|
| Printer state | Clear jam / replace toner (managed print contract), power-cycle the printer |
| Stuck job | `Get-PrintJob -ComputerName TC-FS01 -PrinterName TC-PRN01 \| Where-Object JobStatus -match 'Error' \| Remove-PrintJob` |
| Spooler | `Restart-Service -InputObject (Get-Service -ComputerName TC-FS01 -Name Spooler)` – tell users to resend |
| Wrong queue on laptop | Remove it; `gpupdate /force` re-adds `\\TC-FS01\TC-PRN01` (GPP printers) |
| IP changed | Restore the static address 10.10.40.10 on the printer, matching the [IP plan](../../02-network-infrastructure/ip-addressing/ip-addressing-plan.md) |

## 7. Verification

The user prints a test page from their laptop to `\\TC-FS01\TC-PRN01` and
collects it (card release); the queue on TC-FS01 is empty afterwards.

## 8. Escalation

Hardware error code on the panel, repeated jams, or a scan/fax module fault →
printer leasing company (managed print contract) with the asset tag and the
error code; point users to the other printer meanwhile (Finance confidential
prints: hold until TC-PRN02 is back, or print to TC-PRN01 with card release).
