# KB HW-001: Black Monitor Screen

| Field | Value |
|---|---|
| Document ID | HD-KB-HW-001 |
| Category | Device (hardware) |
| Typical priority | P3 – one user, workaround (laptop screen / other desk); P2 if the user cannot work at all |
| Applies to | Laptops TC-LT-xxx, USB-C docks, 24" desk monitors (2 per desk, BR-04) |
| Related | [KB HW-002 No Signal](kb-hw-002-monitor-no-signal.md) · [SC-HW-002 one monitor on a dock](../../14-scenarios/hardware/sc-hw-002-dock-one-monitor.md) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"My screen is black."* – this can mean five different things. The first job
> is to find out **which screen** and **how black**.

## 2. Questions to ask

| Question | Why |
|---|---|
| Is it the laptop screen, one external monitor, or both monitors? | Separates laptop, dock and monitor faults |
| Is the monitor's power LED on? Which colour (white / amber / off)? | Off = power; amber = no signal (→ [KB HW-002](kb-hw-002-monitor-no-signal.md)); white = picture problem |
| Do you see a mouse pointer or a message on it? | A pointer on black = Windows/Explorer, not hardware |
| Did it happen after a sleep, a dock change, a Windows or BIOS update? | Recent change first |
| Can you still work on the laptop screen? | Sets the priority |

## 3. First checks (2 minutes, in this order)

1. **Wake it:** press a key, move the mouse; press `Win + Ctrl + Shift + B` (resets the graphics driver – the screen flickers once).
2. **Power:** monitor power LED; press the monitor's power button; check the power cable at both ends.
3. **Projection mode:** `Win + P` → *Extend*. A laptop closed on a dock with *PC screen only* gives a black desk monitor.
4. **Brightness:** laptop `Fn` brightness keys; monitor OSD brightness not at 0.
5. **Laptop lid closed on a dock?** Open it: if the laptop screen shows the desktop, the fault is on the dock/monitor side.

## 4. Diagnostic commands (on the laptop)

```powershell
# Which displays does Windows see? (one line per connected monitor)
Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBasicDisplayParams | Select-Object InstanceName, Active
# Graphics driver state and version
Get-PnpDevice -Class Display | Select-Object FriendlyName, Status, DriverVersion -ErrorAction SilentlyContinue
Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion, Status
# Display/driver errors in the last day
Get-WinEvent -FilterHashtable @{ LogName = 'System'; StartTime = (Get-Date).AddDays(-1) } |
    Where-Object { $_.ProviderName -match 'Display|dxgkrnl|nvlddmkm|igfx' } | Select-Object -First 10 TimeCreated, ProviderName, Message
```

| Result | Meaning |
|---|---|
| Monitor missing from `WmiMonitorBasicDisplayParams` | Windows does not see it: cable, dock or monitor input |
| Display adapter `Status` = Error / Code 43 | Driver problem – roll back or reinstall the driver |
| `Display` event 4101 "driver stopped responding and has recovered" | Driver crash – update driver (Lenovo/Dell update tool, [drivers-and-firmware.md](../../04-endpoint-management/drivers/drivers-and-firmware.md)) |
| Everything OK but black | Projection mode, brightness or the monitor itself |

## 5. Possible root causes

| Cause | How common | Clue |
|---|---|---|
| Projection mode / lid closed | Very | Laptop screen fine when opened |
| Monitor off or power cable loose (cleaners, hot-desking) | Very | Power LED off |
| Dock lost power or needs a reset | Common | Both monitors black, USB devices on the dock dead too |
| Graphics driver crashed after sleep | Common | `Win+Ctrl+Shift+B` brings it back; event 4101 |
| Faulty cable / monitor | Rare | Same monitor black with another laptop |
| Laptop does not wake (no picture anywhere, fans off) | Rare | Power LED on laptop blinking – see power button reset |

## 6. Confirmed solutions

| Cause | Fix |
|---|---|
| Projection mode | `Win + P` → *Extend*; *Settings → Display → Multiple displays* → remember positions |
| Power | Reseat power cable, switch the monitor on, check the desk power strip |
| Dock | Unplug the dock's power for 30 s, reconnect power first, then USB-C to the laptop |
| Driver | `Win+Ctrl+Shift+B`; if it repeats: install the approved driver from the vendor update tool; if a new driver caused it: *Device Manager → Roll Back Driver* |
| Hardware | Swap the monitor with a spare / the next desk to confirm, then log a warranty case |

## 7. Verification

- Both monitors show the desktop, in the right order (drag a window across).
- Sleep and wake the laptop once (`Start → Power → Sleep`, then wake) – the picture comes back.
- If a driver was changed: no new Display events after 10 minutes of normal use.

## 8. Escalation

| When | To |
|---|---|
| Monitor confirmed faulty (fails on two laptops) | Monitor vendor warranty (asset tag + serial from [hardware-inventory.csv](../../01-office-deployment/equipment-inventory/hardware-inventory.csv)); give the user the spare monitor |
| Laptop shows no picture at all and will not boot | Laptop vendor next-business-day on-site; user gets a spare laptop (P2) |
| Repeated driver crashes on several laptops after an update | Problem record; pause the driver in the update ring ([M7](../../05-microsoft-365/intune/README.md)) |
