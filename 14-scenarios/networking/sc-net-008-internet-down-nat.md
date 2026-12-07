# SC-NET-008: "The internet is down" for the whole office

| Field | Value |
|---|---|
| Scenario ID | SC-NET-008 |
| Category | Networking |
| Difficulty | ⭐⭐⭐ |
| Priority (if real) | **P1** – company-wide outage |
| Status | **Solved – container lab (emulated)** 2026-12-07 · evidence: [lab-report.md](../../16-reports/network/lab-report.md#sc-net-008) · helpdesk ticket EX-06 #84007 ([exercise report](../../16-reports/helpdesk/exercise-report.md)) |
| Lab | [Container lab](../../02-network-infrastructure/container-lab/README.md) `--exercise SC-NET-008` |

## 1. The report

> *"Nothing works – no websites, Teams disconnected, Outlook offline. Is the internet down?"* – Hange Zoe, Operations Manager (phone)

## 2. Environment / context

All VLANs affected. The ISP's status page shows no outage. During the lunch
break the outbound NAT page was "cleaned up" to remove old entries.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

The outbound NAT (masquerade) rule on WAN is deleted. Internal traffic, DNS and the firewall's own internet access keep working.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Internal services | S: drive, printer, ping gateway | Work | LAN, switching, routing internally fine |
| 2 | From a laptop to the internet | `Test-NetConnection 1.1.1.1 -Port 443` | Times out | Outbound broken for clients |
| 3 | From the firewall itself | pfSense *Diagnostics → Test Port* 1.1.1.1:443 | **Open** | WAN link and ISP are fine – don't call the ISP yet |
| 4 | Names | `Resolve-DnsName www.microsoft.com` | Resolves | DNS is not the cause (the resolver uses the firewall's own WAN address) |
| 5 | NAT | *Firewall → NAT → Outbound* (lab: `nft list chain inet tc postrouting`) | No rule for the internal networks | Root cause: private addresses leave un-translated and replies never come back |

## 5. Root cause

Without outbound NAT, packets leave with `10.10.x.x` source addresses; the
internet cannot route replies to private addresses.

## 6. Resolution

Restore *Automatic outbound NAT* (or the hybrid rules in
[inter-vlan-routing.md](../../02-network-infrastructure/routing/inter-vlan-routing.md)),
apply. Existing connections recover within seconds; Teams reconnects.

## 7. Verification

From STAFF: TCP 1.1.1.1:443 open and the server sees **203.0.113.10** as the
source (lab `SC8-FIXED`); P1 ticket updated with timeline and closed after
users confirm.

## 8. Prevention

- Config backup before every firewall change (pfSense keeps config history – restore takes a minute).
- P1 communication: Teams post / SMS to managers at start, every 30 min, and at resolution ([ticketing-process.md](../../06-helpdesk/ticketing-process/ticketing-process.md#7-major-incidents-p1)).

## 9. Skills practised

- Testing from the firewall vs from a client to locate the break
- Why "DNS works, browsing doesn't" points away from DNS
- Running a P1: communicate, fix, verify, write up
