# Skills Matrix

| Field | Value |
|---|---|
| Document ID | DOC-REF-004 |
| Owner | IT Specialist |
| Status | Living document – updated at the end of every milestone and lab session |
| Last reviewed | 2026-12-07 |

What this project has really given me, skill by skill – marked only where
the evidence exists. The stages:

| Stage | Means |
|---|---|
| **Studied** | Read the documentation and designed TechCorp's use of it |
| **Practiced** | Did it hands-on in a lab or live system |
| **Troubleshot** | Diagnosed and fixed a real fault in it (injected or my own) |
| **Documented** | Wrote the procedure, the scenario or the report others can follow |

"Emulated" = done in the Linux container lab (bridges, namespaces, nftables,
dnsmasq) built from the design CSVs – real packets, not Cisco or pfSense.

| Area | Skill | Studied | Practiced | Troubleshot | Documented | Evidence |
|---|---|:-:|:-:|:-:|:-:|---|
| Networking | IP addressing, subnetting, VLSM | ✅ | ✅ | ✅ | ✅ | [IP plan](../02-network-infrastructure/ip-addressing/ip-addressing-plan.md), `Get-SubnetInfo.ps1`, [lab report](../16-reports/network/lab-report.md) |
| | VLANs, trunks, inter-VLAN routing | ✅ | ✅ emulated | ✅ emulated | ✅ | SC-NET-001, SC-NET-003 |
| | DHCP, DNS | ✅ | ✅ emulated | ✅ emulated | ✅ | SC-NET-004, SC-NET-006, SC-NET-007 |
| | Firewall rules, NAT | ✅ | ✅ emulated | ✅ emulated | ✅ | SC-NET-008, 79-check matrix |
| | Cisco IOS / pfSense configuration | ✅ | ☐ | ☐ | ✅ | Configs written, not yet applied (Packet Tracer / VirtualBox pending) |
| Windows Server | AD DS, OUs, users, AGDLP groups | ✅ | ☐ | ☐ | ✅ | [03-windows-server](../03-windows-server/), AD plan self-test in CI |
| | Group Policy | ✅ | ☐ | ☐ | ✅ | GPO design, 18 GPOs as data |
| | File server, NTFS, DFS | ✅ | ☐ | ☐ | ✅ | Effective-access self-test |
| Endpoints | Windows 11 build, apps, printers | ✅ | ☐ | ☐ | ✅ | [04-endpoint-management](../04-endpoint-management/) |
| Microsoft 365 | Entra Connect, licensing, Exchange, Teams, SharePoint | ✅ | ☐ | ☐ | ✅ | M365 plan self-test |
| | Intune, MFA, Conditional Access | ✅ | ☐ simulated | ☐ | ✅ | [CA what-if](../16-reports/identity/conditional-access-what-if.md) |
| Automation | PowerShell scripting (5.1 and 7), modules | ✅ | ✅ | ✅ | ✅ | 6 modules, 30+ scripts; PS 5.1 and `-WhatIf` bugs found and fixed ([lessons](lessons-learned/)) |
| | Pester testing, PSScriptAnalyzer, GitHub Actions CI | ✅ | ✅ | ✅ | ✅ | 776 tests on Linux and Windows |
| | REST APIs from PowerShell | ✅ | ✅ | ✅ | ✅ | Zammad configured and driven by API |
| | Docker | ✅ | ✅ | ✅ | ✅ | Zammad stack, container network lab |
| Helpdesk | Ticketing process, priorities, SLAs | ✅ | ✅ | ✅ | ✅ | [Helpdesk exercise](../16-reports/helpdesk/exercise-report.md) – 10 tickets, two SLA clocks |
| | First-line support (KB articles) | ✅ | ☐ | ☐ | ✅ | 10 KB articles |
| Security | Phishing analysis | ✅ | ✅ | ☐ | ✅ | Triage script on real-format samples |
| | Hardening, Defender, ASR, incident response | ✅ | ☐ | ☐ | ✅ | Playbooks, tabletop scripts |
| Backup & DR | Backup, restore, restore testing | ✅ | ✅ | ✅ | ✅ | [Restore drill](../16-reports/backup/restore-drill-2026-12-01.md) – 6 failure simulations recovered |
| | VM / AD / Microsoft 365 restores | ✅ | ☐ | ☐ | ✅ | Runbooks RP-01 … RP-06 |
| Operations | Monitoring and alerting | ✅ | ✅ | ☐ | ✅ | [Monitoring demo](../16-reports/monitoring/monitoring-demo.md) |
| | Maintenance planning, asset and licence management | ✅ | ✅ scripts | ☐ | ✅ | Calendar 2027, licence report |
| | Policies, change management | ✅ | ☐ | ☐ | ✅ | [12-policies-procedures](../12-policies-procedures/) |

## Next to move from ☐ to ✅

1. VirtualBox domain: AD DS, GPO, file server, domain join – the M5/M8 scripts for real.
2. Microsoft 365 lab tenant: Conditional Access report-only → What If → enforce; one Intune laptop.
3. Packet Tracer / pfSense: the same network design on vendor syntax.
