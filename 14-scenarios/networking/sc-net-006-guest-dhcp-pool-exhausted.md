# SC-NET-006: Visitors' phones get no Wi-Fi address

| Field | Value |
|---|---|
| Scenario ID | SC-NET-006 |
| Category | Networking |
| Difficulty | ⭐⭐ |
| Priority (if real) | P3 – visitors only, staff unaffected |
| Status | **Solved – container lab (emulated)** 2026-11-27 · evidence: [lab-report.md](../../16-reports/network/lab-report.md#sc-net-006) · helpdesk ticket EX-04 #84005 ([exercise report](../../16-reports/helpdesk/exercise-report.md)) |
| Lab | [Container lab](../../02-network-infrastructure/container-lab/README.md) `--exercise SC-NET-006` |

## 1. The report

> *"We have 30 people from a client here for the workshop – half of them say the guest Wi-Fi 'connects but has no internet'."* – Sasha Blouse, HR & Office Coordinator

## 2. Environment / context

Client workshop in both meeting rooms. Staff Wi-Fi and wired are fine. A
colleague had recently "tidied up" the guest DHCP scope.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

The GUEST pool is reduced to `10.10.50.50`–`10.10.50.51` (two addresses). Two visitor laptops get leases, the third device (a phone on the guest SSID) gets none.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Affected device | `ipconfig` / phone Wi-Fi details | 169.254.x.x or "no IP address" | DHCP fails, association is fine |
| 2 | Is it everyone? | Ask / second guest device | Early arrivals work, later ones don't | Points to a resource running out, not a broken path |
| 3 | DHCP server log | pfSense *Status → System Logs → DHCP* (lab: `cat /run/lab/dnsmasq.log`) | `no address available` | Pool exhausted |
| 4 | Leases | *Status → DHCP Leases* (lab: `fw.leases`) | Every address in the pool leased | Confirms |
| 5 | Scope | *Services → DHCP Server → GUEST* | Pool `.50–.51` instead of `.50–.250` | Change error |

## 5. Root cause

The guest pool was shrunk; with a 4-hour lease, the addresses never free up
during a busy event.

## 6. Resolution

Restore the pool `10.10.50.50`–`10.10.50.250` per
[vlan-subnets.csv](../../02-network-infrastructure/ip-addressing/vlan-subnets.csv);
devices retry automatically (or toggle Wi-Fi).

## 7. Verification

Lab: the phone gets `10.10.50.x` (check `SC6-FIXED`); production: guest count
in *Status → DHCP Leases* rises, visitors browse.

## 8. Prevention

- Scope changes only via change management, with the CSV as the source of truth.
- Capacity check: 201 guest addresses vs the largest expected event; lower the lease to 1 h if events grow.

## 9. Skills practised

- DORA when the server has nothing to offer; reading DHCP logs and lease tables
- "Works for some, not others" → look for exhausted resources
