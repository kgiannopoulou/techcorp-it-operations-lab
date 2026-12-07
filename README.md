# TechCorp IT Operations Lab

> A complete IT department simulation: I am the first and only IT Specialist at
> **TechCorp Solutions**, a fictional 20-employee company, and this repository is
> the IT operations manual I am building as I set up and run its environment.

[![Docs CI](https://github.com/kgiannopoulou/techcorp-it-operations-lab/actions/workflows/docs-ci.yml/badge.svg)](https://github.com/kgiannopoulou/techcorp-it-operations-lab/actions/workflows/docs-ci.yml)
![Status](https://img.shields.io/badge/status-13%20milestones%20complete%20%C2%B7%20lab%20evidence%20in%20progress-blue)
![Pester](https://img.shields.io/badge/Pester%20tests-776-brightgreen)
![License](https://img.shields.io/badge/license-MIT-green)

| 20 | 33 | 56 | 776 | 37 |
|:--:|:--:|:--:|:--:|:--:|
| simulated employees | business requirements, [traced to evidence](16-reports/final/requirements-traceability.md) | support scenarios (incl. capstone week) | Pester tests in CI | PowerShell scripts + 6 modules |

## What has actually been run

Designs are only claims until something executes them. So far:

| Evidence | What ran |
|---|---|
| [Network lab report](16-reports/network/lab-report.md) | The VLAN/firewall/DHCP/DNS design built as Linux namespaces + nftables + dnsmasq; 79 checks and 6 injected faults – re-run in CI |
| [Helpdesk exercise](16-reports/helpdesk/exercise-report.md) | Zammad in Docker configured by PowerShell; 10 tickets worked, SLA measured by two independent clocks |
| [Monitoring demo](16-reports/monitoring/monitoring-demo.md) | Outage → one ticket → no duplicate → closed on recovery, against the live helpdesk |
| [Restore drill](16-reports/backup/restore-drill-2026-12-01.md) | Backup engine on real files, six failure simulations, every restored file hash-verified |
| [Conditional Access what-if](16-reports/identity/conditional-access-what-if.md) | 17 sign-ins replayed against a model of the CA design (simulated – no tenant yet) |
| [Requirements traceability](16-reports/final/requirements-traceability.md) | All 33 requirements: 6 performed, 9 simulated, 18 designed |

Active Directory, Intune and Microsoft 365 are designed and CI-checked but
not yet deployed to a lab domain or tenant – every scenario's status says so.

## The company at a glance

| Item | Value |
|---|---|
| Company | TechCorp Solutions (fictional) – software development & IT consulting |
| Size | 20 employees in 6 departments + IT, one office, hybrid work |
| Office | ~260 m² open-plan floor, Athens, Greece (fictional address) |
| Identity | On-prem Active Directory `corp.techcorp.example` + Microsoft 365 / Entra ID (hybrid) |
| Network | Firewall, 48-port PoE+ managed switch, 3 Wi-Fi APs, 5 VLANs |
| Servers | 1 Hyper-V host running 2 domain controllers + 1 file server; NAS for backups |
| Endpoints | 20 Windows 11 Pro laptops with docks, 2 spares, 2 printers |

Full details: [00-company-overview](00-company-overview/).

## Repository map

| Folder | What lives there | Status |
|---|---|---|
| [00-company-overview](00-company-overview/) | Company profile, departments, employees, requirements, IT responsibilities | ✅ Milestone 2 |
| [01-office-deployment](01-office-deployment/) | Office plan, equipment inventory, cabling, workstation standard, deployment checklist | ✅ Milestone 3 |
| [02-network-infrastructure](02-network-infrastructure/) | Topology, IP plan, VLANs, switching, routing, firewall, DHCP, DNS – and an emulated container lab built from the CSVs (79 checks, 6 faults solved) | 🟡 Milestone 4 – emulated lab done, Packet Tracer / pfSense pending |
| [03-windows-server](03-windows-server/) | Server builds, AD DS, DNS, OUs, AGDLP groups, users, 18 GPOs, file server, NTFS permissions (CSV-driven, CI-tested) | 🟡 Milestone 5 – lab domain pending |
| [04-endpoint-management](04-endpoint-management/) | Laptop build, hybrid join, BitLocker, app catalogue, drivers, printing, desks and meeting rooms | 🟡 Milestone 6 – lab pending |
| [05-microsoft-365](05-microsoft-365/) | Tenant, Entra Connect, licensing, Exchange Online, Teams, SharePoint, OneDrive, Intune, MFA and Conditional Access (simulated in CI) | 🟡 Milestones 6–7 – lab tenant pending |
| [06-helpdesk](06-helpdesk/) | Ticketing process, SLAs, Zammad configured from CSVs, 10 KB articles, request forms | ✅ Milestone 11 – exercise performed |
| [07-powershell](07-powershell/) | 37 scripts and 6 modules: joiner/leaver, reports, health checks, security triage and containment, backup/restore drill, helpdesk, Conditional Access what-if, monitoring, calendar, licences – 776 Pester tests | ✅ Milestones 7–12 – lab-domain runs pending |
| [08-cybersecurity](08-cybersecurity/) | Control register, Defender + ASR, hardening baseline, access control, phishing investigation, IR plan + playbooks, security logging | 🟡 Milestone 9 – lab evidence pending |
| [09-backup-disaster-recovery](09-backup-disaster-recovery/) | 3-2-1-1-0 strategy, job register, DR plan, 6 runbooks, 12 failure simulations, restore drill (6/6) | 🟡 Milestone 10 – VM/AD restores pending |
| [10-monitoring-maintenance](10-monitoring-maintenance/) | Monitoring plan, 10 checks, monitor that opens/closes helpdesk tickets (demonstrated live) | ✅ Milestone 12 |
| [11-it-asset-management](11-it-asset-management/) | Asset lifecycle, refresh plan, RMA, disposal, licence register and report | ✅ Milestone 12 |
| [12-policies-procedures](12-policies-procedures/) | Acceptable Use Policy, onboarding, offboarding, access management, change management | ✅ Milestone 13 |
| [13-maintenance-calendar](13-maintenance-calendar/) | 24 daily … yearly tasks as data, generated 2027 calendar | ✅ Milestone 12 |
| [14-scenarios](14-scenarios/) | 55 support scenarios + the capstone week – 6 solved (emulated), 3 simulated, the rest designed | 🟡 Grows with lab sessions |
| [15-documentation](15-documentation/) | Standards, templates, glossary, lessons learned per milestone, [skills matrix](15-documentation/skills-matrix.md) | ✅ Milestones 1 and 13 |
| [16-reports](16-reports/) | Generated evidence: network lab, helpdesk exercise, Conditional Access what-if, restore drill, monitoring demo, licence report, [requirements traceability](16-reports/final/requirements-traceability.md) | 🟡 Grows with lab sessions |

### Organisational rule

To stop the repository turning into one big pile of notes, each kind of content
has exactly one home:

| Content | Home | Example |
|---|---|---|
| *How to configure* a technology | `02`–`05`, `07`–`10` | "Configure a DHCP scope with reservations" |
| *How to support a user* | `06-helpdesk` | "User cannot print – first-line checklist" |
| *A problem I was given and solved* | `14-scenarios` | "SC-NET-004: Finance VLAN has no internet" |
| *Evidence and diagrams* | `15-documentation` | Topology diagram, screenshots, lessons learned |

## Roadmap

The project is built in milestones. The foundation (Milestones 1–3) comes first;
after that each of the 12 training phases is delivered as its own milestone
(Phases 2–3 – Windows Server and Active Directory – together as M5, Phases 4–5 –
workstations and Microsoft 365 – together as M6; some phases were done earlier on request).
See [ROADMAP.md](ROADMAP.md) for the full plan and exit criteria.

| Milestone | Scope | Status |
|---|---|---|
| M1 | Repository foundation – structure, README, licence, documentation standards, templates, CI | ✅ Done |
| M2 | Company simulation – company, departments, employees, requirements, IT responsibilities | ✅ Done |
| M3 | Office deployment – inventory, equipment, topology, IP plan, workstation standard, deployment plan | ✅ Done |
| M4 | Network infrastructure – IP addressing, VLANs, DHCP, DNS, switching, routing, firewall rules, emulated lab, scenarios | 🟡 Emulated lab done, vendor lab pending |
| M5 | Windows Server & Active Directory – domain, users, groups, OUs, Group Policy, file permissions, scripts, scenarios | 🟡 Docs done, lab evidence pending |
| M6 | Workstations & Microsoft 365 – laptop build, software, printers, Entra Connect, licensing, Exchange, Teams, SharePoint/OneDrive | 🟡 Docs done, lab evidence pending |
| M7 | Intune, MFA & Conditional Access – 8 CA policies, compliance, 13 profiles, update rings, what-if model in CI | 🟡 Simulated, lab tenant pending |
| M8 | PowerShell administration – joiner/leaver, stale accounts, password expiry, inventory, server health, clean-up, daily check, Pester tests in CI | 🟡 Scripts + tests done, lab runs pending |
| M9 | Cybersecurity – security controls, Defender/ASR, hardening, phishing investigation, incident response, log review | 🟡 Docs + scripts done, lab evidence pending |
| M10 | Backup & recovery – 3-2-1-1-0 strategy, backup/restore scripts, 12 failure simulations, restore drill, DR plan + runbooks | 🟡 Drill done, VM/AD restores pending |
| M11 | Helpdesk – ticketing process, SLAs, Zammad from CSVs, KB, 10-ticket exercise | ✅ Done (performed) |
| M12 | Monitoring, maintenance calendar, asset and licence management | ✅ Done (monitor demonstrated live) |
| M13 | Policies & procedures, capstone scenario week, requirements traceability, skills matrix | ✅ Done |

## How the lab is built

TechCorp is simulated, but the work is real. Every piece of production
equipment in the inventory has a **lab equivalent** (a VirtualBox VM,
pfSense, a Microsoft 365 developer/trial tenant, Packet Tracer for switching),
so each procedure can be performed and evidenced on a single Windows 11 Home PC
(no Hyper-V there, so the lab runs on VirtualBox – see
[lab-environment.md](02-network-infrastructure/topology/lab-environment.md)).
Screenshots and outputs are only added once a task has actually been carried
out in the lab – nothing in `15-documentation/screenshots/` is mocked up.

## Conventions used throughout

- Names, IPs, hostnames and asset tags follow
  [15-documentation/standards/naming-conventions.md](15-documentation/standards/naming-conventions.md).
- Every document follows
  [15-documentation/standards/documentation-standards.md](15-documentation/standards/documentation-standards.md)
  and starts from a template in [15-documentation/templates](15-documentation/templates/).
- The domain `techcorp.example` is fictional, and employees are named after *Attack on Titan* characters (names only, no affiliation)
  (`.example` is reserved by RFC 2606 for documentation).
- No real credentials, licence keys or personal data are ever committed.

## License

[MIT](LICENSE)
