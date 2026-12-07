# KB NET-001: No Internet Connection

| Field | Value |
|---|---|
| Document ID | HD-KB-NET-001 |
| Category | Network |
| Typical priority | P3 for one user (Wi-Fi/4G hotspot workaround) · P2 one department · **P1 everyone** |
| Applies to | Office (wired VLAN 20, staff Wi-Fi), home working |
| Related | [KB NET-002 DNS](kb-net-002-dns-resolution-failure.md) · [SC-NET-001](../../14-scenarios/networking/sc-net-001-staff-pc-no-ip.md) · [SC-NET-008](../../14-scenarios/networking/sc-net-008-internet-down-nat.md) · [network troubleshooting](../../02-network-infrastructure/troubleshooting/network-troubleshooting.md) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"The internet is down."* – the user sees "no internet"; the cause can be
> the cable, Wi-Fi, an IP address, DNS, the firewall or the ISP. **Scope first.**

## 2. Questions to ask

| Question | Why |
|---|---|
| Is it just you? Ask the person next to you | One user → laptop/port; everyone → firewall/ISP (P1, §8) |
| Office or home? Wired (dock) or Wi-Fi? | Different paths |
| Do Teams calls / Outlook work while websites don't? | Works by IP but not by name → DNS ([KB NET-002](kb-net-002-dns-resolution-failure.md)) |
| Can you open the S: drive or print? | LAN fine → problem is between the firewall and the internet |
| What does the network icon show (globe, exclamation, X)? | No connection vs connected without internet |

## 3. First checks – bottom-up

1. **Physical:** dock cable in, dock link light; Wi-Fi on, airplane mode off, connected to *TechCorp* (not *TechCorp-Guest*).
2. **Address:** does the laptop have a 10.10.20.x address?
3. **Gateway:** can it ping 10.10.20.1?
4. **Internet by IP:** can it reach 1.1.1.1?
5. **Name resolution:** does `www.microsoft.com` resolve?

Stop at the first step that fails – that layer is the problem.

## 4. Diagnostic commands

```powershell
ipconfig /all                                   # address, gateway, DNS servers, DHCP server, lease
Test-NetConnection 10.10.20.1                   # gateway (TC-FW01 VLAN 20 interface)
Test-NetConnection 1.1.1.1 -Port 443            # internet by IP, HTTPS
Resolve-DnsName www.microsoft.com               # name resolution
Test-NetConnection www.microsoft.com -Port 443  # the full path
# Or everything at once, including the inter-VLAN policy:
./07-powershell/network-diagnostics/Test-TechCorpNetwork.ps1
```

| Result | Meaning | Next |
|---|---|---|
| `169.254.x.x` address | No DHCP lease | Port/VLAN or DHCP problem – §6 row 2, [SC-NET-001](../../14-scenarios/networking/sc-net-001-staff-pc-no-ip.md) |
| `10.10.50.x` address in the office | On the guest network | Reconnect to *TechCorp* / check the desk port VLAN |
| Gateway does not answer | Layer 2: cable, port, VLAN, switch | Check switch port (`show interfaces status`), [KB HW-002](../hardware/kb-hw-002-monitor-no-signal.md) for dock issues |
| Gateway OK, 1.1.1.1 fails | Firewall or ISP | Scope check – one user (firewall rule?) or everyone (P1) |
| 1.1.1.1 OK, names fail | DNS | [KB NET-002](kb-net-002-dns-resolution-failure.md) |
| All OK but browser fails | Proxy setting, browser, certificate | Reset browser / check proxy in *Settings → Network → Proxy* |

## 5. Possible root causes

| Cause | Scope |
|---|---|
| Cable / dock / Wi-Fi off | One user |
| Desk port in the wrong VLAN or err-disabled | One desk ([SC-NET-005](../../14-scenarios/networking/sc-net-005-desk-port-err-disabled.md)) |
| DHCP pool exhausted | New devices only ([SC-NET-006](../../14-scenarios/networking/sc-net-006-guest-dhcp-pool-exhausted.md)) |
| VLAN missing on a trunk | Whole VLAN ([SC-NET-001](../../14-scenarios/networking/sc-net-001-staff-pc-no-ip.md)) |
| Firewall rule / NAT change | Everyone ([SC-NET-008](../../14-scenarios/networking/sc-net-008-internet-down-nat.md)) |
| ISP outage | Everyone; firewall itself cannot reach the internet; 4G failover should take over (BR-25) |
| Home router / Wi-Fi | Home user only |

## 6. Confirmed solutions

| Cause | Fix |
|---|---|
| Physical / Wi-Fi | Reseat cable, reconnect Wi-Fi, *forget* and rejoin *TechCorp* |
| No lease (one laptop) | `ipconfig /release` then `ipconfig /renew`; disable/enable the adapter |
| Port / VLAN | Correct the port per [switch-port-plan.csv](../../02-network-infrastructure/switching/switch-port-plan.csv); `shutdown` / `no shutdown` an err-disabled port after removing the cause |
| Firewall / NAT | Restore from the config history (*Diagnostics → Backup & Restore*), record the change |
| ISP | Confirm failover is active; open the ISP case; P1 communication |

## 7. Verification

`Test-NetConnection www.microsoft.com -Port 443` → `TcpTestSucceeded : True`;
the user opens a website and a Teams call works. After a firewall change: run
the verification matrix (`Test-TechCorpNetwork.ps1`) from STAFF and GUEST.

## 8. Escalation

- **Everyone affected → P1**, [major-incident steps](../ticketing-process/ticketing-process.md#7-major-incidents-p1).
- Firewall reaches nothing on the WAN → ISP (business SLA, 8 h fix); the 4G failover carries Customer Support.
- Home user with a working laptop but broken home internet → the user's ISP; offer the office or a phone hotspot.
