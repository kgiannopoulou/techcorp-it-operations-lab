# KB HW-002: Monitor Shows "No Signal"

| Field | Value |
|---|---|
| Document ID | HD-KB-HW-002 |
| Category | Device (hardware) |
| Typical priority | P3 – one user, the laptop screen still works |
| Applies to | Desk monitors on USB-C docks, meeting-room screens (HDMI) |
| Related | [KB HW-001 Black screen](kb-hw-001-black-monitor-screen.md) · [SC-HW-002](../../14-scenarios/hardware/sc-hw-002-dock-one-monitor.md) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"The monitor says 'No signal' / 'No DP input' and goes to sleep."*

The monitor is powered and working – it is simply not receiving a picture.
The fault is the **source, the cable, the input selection or the dock**.

## 2. Questions to ask

| Question | Why |
|---|---|
| One monitor or both? | Both = dock or laptop; one = that monitor's cable/input/port |
| Which desk? Did you just move desks? | Hot-desking: different dock firmware or cabling |
| Is the laptop connected with the **dock's USB-C cable**, not the charger? | A plain USB-C charger carries no video |
| Does the laptop screen work? | Sets priority; confirms the laptop is on |
| Meeting room: which input is the screen on? | HDMI 1 vs HDMI 2 is the most common room fault |

## 3. First checks

1. **Input source:** monitor menu → *Input* → DisplayPort (desk) / the HDMI the room cable uses. Disable *auto input* if it keeps switching.
2. **Cable seated** at the monitor and the dock; the dock's video ports are the ones labelled DP/HDMI, not the USB ports.
3. **`Win + P` → Extend.**
4. **Dock reset:** dock power off 30 s → power → laptop USB-C.
5. **Swap:** connect the monitor's cable directly to the laptop's HDMI port. Picture → dock problem. Still no signal → cable/monitor.

## 4. Diagnostic commands

```powershell
# Displays Windows detects (Active = True means it is part of the desktop)
Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBasicDisplayParams | Select-Object InstanceName, Active
# Is the dock seen? (USB-C docks appear as USB hubs / ethernet adapters)
Get-PnpDevice -PresentOnly | Where-Object { $_.FriendlyName -match 'Dock|Hub|Thunderbolt|USB4|Ethernet' } | Select-Object Class, FriendlyName, Status
```

| Result | Meaning |
|---|---|
| Only one monitor listed while two are cabled | The dock delivers one stream: daisy-chain/MST limit or a USB-C port without DisplayPort Alt Mode |
| Dock ethernet/hub not listed | Laptop does not see the dock – wrong port, cable or dock power |
| Both monitors listed, *Active* False | Windows sees them but does not use them → `Win + P`, display settings |

## 5. Possible root causes

| Cause | Clue |
|---|---|
| Wrong input selected on the monitor | Monitor cycles inputs, message names the wrong port |
| Laptop on the charger, not the dock cable | No USB devices on the dock either |
| Loose / damaged DP or HDMI cable | Signal returns when the cable is moved |
| Dock firmware or power issue | Several desks with the same dock model affected after an update |
| Laptop's USB-C port has no video (some ports are data only) | Works in the other USB-C port |

## 6. Confirmed solutions

| Cause | Fix |
|---|---|
| Input | Select the right input, disable auto-select |
| Cable | Reseat; replace from the spares box; label the cable at both ends |
| Dock | Power-cycle; update dock firmware with the vendor tool ([drivers-and-firmware.md](../../04-endpoint-management/drivers/drivers-and-firmware.md)) |
| Port | Use the USB-C/Thunderbolt port marked with the DisplayPort or lightning symbol |

## 7. Verification

Both monitors show the desktop; unplug and replug the dock cable once – the
picture returns within 10 seconds on both monitors.

## 8. Escalation

Dock or monitor that fails with a known-good laptop and cable → vendor
warranty with the asset tag; swap in the spare dock/monitor the same day.
Same fault on several docks → problem record, check the dock firmware level
across the inventory.
