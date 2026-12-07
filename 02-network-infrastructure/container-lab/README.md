# Network Container Lab (Emulated TechCorp Network)

| Field | Value |
|---|---|
| Document ID | NET-PRC-008 |
| Owner | IT Specialist |
| Status | Approved – executed 2026-11-27, 79/79 checks passed, runs in CI on every push |
| Last reviewed | 2026-11-27 |
| Related requirements | BR-05, BR-09, BR-15, BR-19 |
| Evidence | [16-reports/network/lab-report.md](../../16-reports/network/lab-report.md) · [lab-results.csv](../../16-reports/network/lab-results.csv) |

## Purpose

Execute the Milestone 4 design – not just describe it – on any machine with
Docker, and in CI. The documented vendor lab (pfSense + Packet Tracer,
[lab-environment.md](../topology/lab-environment.md)) needs VirtualBox,
installers and a Cisco NetAcad account; this lab needs only one container and
starts in about 20 seconds.

**What it proves:** the IP plan, VLAN/trunk plan, DHCP scopes and options,
DNS (host overrides + recursion), inter-VLAN routing, outbound NAT and the
full firewall policy work together, and the documented faults behave as the
scenario write-ups say.
**What it does not prove:** pfSense GUI steps or Cisco IOS syntax – those
still need the vendor lab.

## How the design maps to Linux

```mermaid
flowchart TB
    subgraph ISP["isp namespace"]
        WEB["1.1.1.1<br/>public DNS + web"]
        MX["198.51.100.25<br/>EXO MX :25"]
    end
    subgraph FW["fw namespace = TC-FW01"]
        R["eth0.10/.20/.30/.40/.50<br/>router-on-a-stick"]
        NFT["nftables<br/>firewall-rules.md + NAT"]
        DM["dnsmasq<br/>DHCP + DNS resolver"]
    end
    SW["Linux bridge, VLAN filtering = TC-SW01<br/>ports configured from switch-port-plan.csv"]
    ISP ---|"WAN 203.0.113.9/29 ↔ .10"| FW
    FW ---|"Gi1/0/41 trunk 10,20,30,40,50 native 999"| SW
    SW ---|"Gi1/0/01 VLAN 20"| ST["staff = TC-LT-001 (DHCP)"]
    SW ---|"Gi1/0/26, /28 VLAN 50"| GU["guest, guest2 (DHCP)"]
    SW ---|"Wi-Fi guest SSID"| PH["phone (DHCP)"]
    SW ---|"Gi1/0/48 VLAN 10"| AD["admin = IT service port (DHCP)"]
    SW ---|"VLAN 10 SVI"| SM["swmgmt 10.10.10.2 :22"]
    SW ---|"VLAN 40"| PR["prn01 10.10.40.10"]
    SW ---|"Gi1/0/42 trunk 10,30"| HV["hv01 + VLAN 30 vSwitch"]
    HV --- DC["dc01 10.10.30.11 AD ports"]
    HV --- FS["fs01 10.10.30.20 :445"]
```

| Design element | Source in the repo | Linux implementation |
|---|---|---|
| Switch ports, access/trunk/native VLANs | [switch-port-plan.csv](../switching/switch-port-plan.csv) | `bridge vlan` on a VLAN-filtering bridge |
| Gateways, subnets, DHCP pools | [vlan-subnets.csv](../ip-addressing/vlan-subnets.csv) | VLAN sub-interfaces + dnsmasq `dhcp-range` |
| DHCP options and lease times | [dhcp-configuration.md](../dhcp/dhcp-configuration.md) | dnsmasq `dhcp-option` per tag |
| Host overrides, recursion | [dns-design.md](../dns/dns-design.md) | dnsmasq `host-record`, upstream 1.1.1.1 in the ISP namespace |
| Rule base, aliases, NAT | [firewall-rules.md](../firewall/firewall-rules.md) | stateful nftables, rule numbers in comments |

## Run it

From the repository root, with Docker Desktop running:

```powershell
# Full run: verification matrix + all fault scenarios, evidence to 16-reports/network
docker run --rm --privileged -v "${PWD}:/lab:ro" -v "${PWD}/16-reports/network:/out" `
    alpine:3.20 sh /lab/02-network-infrastructure/container-lab/run-lab.sh /out

# Hands-on exercise: healthy network + one fault, then you troubleshoot in a shell
docker run --rm -it --privileged -v "${PWD}:/lab:ro" `
    alpine:3.20 sh /lab/02-network-infrastructure/container-lab/run-lab.sh --exercise SC-NET-007
```

`--privileged` is needed for network namespaces, bridges and nftables – the
container has no access to your real network (the lab is fully isolated).
CI runs the same full run on every push (`network-lab` job) and keeps the
report as a build artifact.

## What is tested (79 checks)

| Group | Checks |
|---|---|
| DHCP | Lease in the right pool, router, DNS server, domain option (none for guests) – MGMT, STAFF, GUEST |
| Routing / DNS / NAT | Gateways, host override `tc-sw01`, public recursion, source address seen on the internet = 203.0.113.10 |
| Policy | Every row of the verification matrix plus the policy summary, from STAFF, GUEST, PRINTERS, MGMT and SERVERS – including flows **towards** clients |
| Switching | Uplink trunk, desk port, meeting-room table port and IT service port match the port plan |
| Faults | SC-NET-001, 003, 004, 006, 007, 008: inject → observe the documented symptom → diagnose → fix → verify |

## Exercises

| Exercise | Ticket as the user reports it | Write-up |
|---|---|---|
| SC-NET-001 | Staff laptops get no IP after a switch change | [sc-net-001](../../14-scenarios/networking/sc-net-001-staff-pc-no-ip.md) |
| SC-NET-003 | A visitor's laptop can open the file server | [sc-net-003](../../14-scenarios/networking/sc-net-003-guest-reaches-internal.md) |
| SC-NET-004 | Calls work, websites don't | [sc-net-004](../../14-scenarios/networking/sc-net-004-internet-by-ip-not-by-name.md) |
| SC-NET-006 | Visitors' phones get no Wi-Fi address | [sc-net-006](../../14-scenarios/networking/sc-net-006-guest-dhcp-pool-exhausted.md) |
| SC-NET-007 | Nobody can open S: and scans fail | [sc-net-007](../../14-scenarios/networking/sc-net-007-file-server-alias-typo.md) |
| SC-NET-008 | "The internet is down" for everyone | [sc-net-008](../../14-scenarios/networking/sc-net-008-internet-down-nat.md) |

SC-NET-002 (native VLAN mismatch) and SC-NET-005 (BPDU guard) are Cisco
behaviours with no Linux-bridge equivalent – they stay Packet Tracer exercises.

## Findings from the first run

| Finding | Change |
|---|---|
| MGMT could open connections to staff and visitor laptops although the policy matrix denies it – the rule base had only "MGMT → any" | **NET-CHG-003** – new MGMT rule 2 ([firewall-rules.md](../firewall/firewall-rules.md#change-net-chg-003)) |
| The matrix said STAFF → MGMT "IT laptop only", but no rule implements an exception | Matrix wording corrected: IT uses the MGMT service port |
| My own test expected guests to ping their gateway; the rule base (GUEST 2) blocks it – the test was wrong, not the design | Test expectation fixed |
