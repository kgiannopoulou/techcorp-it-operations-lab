# Roadmap

The repository is built milestone by milestone. A milestone is only closed when
its **exit criteria** are met – nothing is skipped because a later topic looks
more interesting.

## Foundation milestones

### ✅ Milestone 1 – Repository foundation

- [x] GitHub repository, licence, `.gitignore`
- [x] Top-level folder structure (00–16), each folder with a README stating its purpose and status
- [x] Root README with repository map and organisational rule
- [x] Documentation standards and naming conventions
- [x] Templates: procedure, scenario, ticket, lessons learned, report
- [x] Issue templates for new scenarios and documentation tasks
- [x] CI: Markdown lint + internal link check + data validation

**Exit criteria:** a new document can be created from a template, follows one
standard, and CI fails if it is malformed or links to a missing file.

### ✅ Milestone 2 – Company simulation

- [x] Company profile, mission, working model
- [x] Departments, headcount and department needs
- [x] Employee directory (20 fictional employees) as Markdown + CSV source data
- [x] Business requirements (functional, security, availability, budget, compliance)
- [x] IT responsibilities, RACI, service catalogue, support hours and SLAs

**Exit criteria:** every later technical decision can be traced back to a
business requirement (`BR-xx`).

### ✅ Milestone 3 – Office deployment

- [x] Office floor plan, room list and network drop plan
- [x] Deployment plan with phases, timeline, risks and rollback points
- [x] Equipment list with budget (production item + lab equivalent)
- [x] Hardware inventory (CSV) with asset tags, hostnames and assignments
- [x] Software baseline and licence plan
- [x] Cabling / rack / patch-panel plan
- [x] Logical network topology and IP addressing plan (VLANs, subnets, reserved ranges)
- [x] Workstation standard and build checklist
- [x] Master deployment checklist

**Exit criteria:** someone else could order the equipment, cable the office and
build a workstation using only this repository.

### 🟡 Milestone 4 – Network infrastructure (Training Phase 1) – design executed in an emulated lab, VirtualBox/Packet Tracer evidence pending

- [x] Subnetting guide, VLSM exercise and subnet calculator script with self-tests in CI
- [x] VLAN design and configuration (switch + firewall)
- [x] Switch port plan (CSV, CI-validated) and full generated TC-SW01 configuration with hardening
- [x] Inter-VLAN routing, default route, dual-WAN failover and NAT
- [x] Firewall rule base implementing the inter-VLAN policy
- [x] DHCP scopes and DNS design (resolver now, AD DNS from Phase 2)
- [x] Lab environment for Windows 11 Home: VirtualBox + pfSense + Packet Tracer configs
- [x] Network troubleshooting method; `Test-TechCorpNetwork.ps1` policy checker
- [x] 5 networking scenarios designed; lessons learned; design changes NET-CHG-001/002
- [x] **Container lab** (Linux bridge + namespaces + nftables + dnsmasq) built from the CSVs: 79 checks pass, six fault scenarios injected and solved (SC-NET-001, 003, 004, 006–008), re-run in CI ([report](16-reports/network/lab-report.md)); it found NET-CHG-003 (MGMT could open connections to staff/guest devices)
- [ ] Lab executed end-to-end on pfSense / Packet Tracer with screenshots; SC-NET-002 and 005 (switch-only faults) solved

**Exit criteria:** every network procedure can be followed step by step, and the
policy can be verified automatically from any VLAN. *Remaining:* lab execution
and evidence (needs VirtualBox and Packet Tracer installed on the lab PC).

### 🟡 Milestone 5 – Windows Server and Active Directory (Training Phases 2–3) – documentation complete, lab evidence pending

- [x] Server builds for TC-DC01 / TC-DC02 / TC-FS01 in VirtualBox (Server Core where possible)
- [x] Forest `corp.techcorp.example`, second DC, site and subnets, PDC time source, Recycle Bin, FSMO plan
- [x] AD-integrated DNS, forwarder to the firewall, scavenging, client switch-over (DHCP option 6)
- [x] OU design (23 OUs) and delegation (helpdesk reset/unlock, workstation join)
- [x] 28 AGDLP groups, 20 users from `employees.csv`, tiered admin accounts (`adm-` / `wadm-`), password policy + PSO
- [x] 13 GPOs designed; registry-based settings as data; manual settings click-by-click; drive maps with item-level targeting
- [x] File server: folders, NTFS (no Deny, protected department roots), shares with ABE, DFS namespace, quotas, file screen, shadow copies
- [x] Offline AD plan + self-test in CI (naming, AGDLP, GPO targets, 65 effective-access tests); deploy and verify scripts
- [x] 8 scenarios designed (Windows, accounts, infrastructure); lessons learned; design changes WIN-CHG-001/002/003
- [ ] Lab executed end-to-end (`Test-TechCorpAd.ps1` all PASS) with screenshots / CSV evidence; scenarios moved to *Solved*

**Exit criteria:** the whole domain can be rebuilt from the CSVs and scripts,
and every expected access decision is tested automatically. *Remaining:* lab
execution and evidence.

### 🟡 Milestone 6 – Workstations and Microsoft 365 (Training Phases 4–5) – documentation complete, lab evidence pending

- [x] Deployment strategy (clean install + domain join + hybrid Entra join; Autopilot later) and step-by-step laptop build incl. VirtualBox vTPM/Secure Boot lab VM
- [x] BitLocker with recovery keys escrowed to AD and Entra ID; drivers/firmware with BitLocker suspension
- [x] App catalogue (22 apps, by department and tier) + Office Deployment Tool config; `Install-TechCorpBaseline.ps1` with CI self-test; `Test-TechCorpEndpoint.ps1`
- [x] Print server on TC-FS01, GPP printers, Point-and-Print hardening (END-CHG-001); desks, headsets, Teams Rooms
- [x] Tenant, two break-glass accounts, least-privilege cloud admin, security defaults until M7
- [x] Entra Connect Sync on TC-SYNC01: PHS, OU filtering from `ou-structure.csv`, hybrid join (M365-CHG-002: Disabled OU synced)
- [x] Group-based licensing (no nesting, usage location), joiner/mover/leaver cloud steps
- [x] Exchange Online: 4 shared + 2 room mailboxes, DKIM/DMARC, preset security, scan-to-e-mail connector (M365-CHG-001), Gmail migration
- [x] 7 Teams on dynamic groups, tenant policies; SharePoint sharing levels per site, intranet, OneDrive KFM GPO + sync restriction
- [x] Offline M365 plan + self-test in CI; deploy and verify scripts; 8 scenarios designed; lessons learned
- [ ] Lab tenant and lab laptop built; `Test-TechCorpEndpoint` and `Test-TechCorpM365` all PASS with evidence; scenarios moved to *Solved*

**Exit criteria:** a new starter can be given a working laptop, mailbox,
teams and files on day 1 from `employees.csv` and the scripts, and the
tenant's security-relevant settings are tested automatically. *Remaining:*
lab execution and evidence.

### 🟡 Milestone 7 – Intune, MFA and Conditional Access (Training Phase 6) – designed and simulated in CI, lab tenant pending

- [x] Authentication methods: Authenticator with number matching, passkeys (required for admins), Windows Hello, TAP; SMS/voice off (M365-CHG-004)
- [x] Eight Conditional Access policies as data (legacy auth, MFA for all with no location exemption, phishing-resistant admins, EU/EEA only with a travel exception, managed device, app protection on phones, device-code flow, security-info registration), break-glass excluded and alerted; three report-only rollout waves (M365-CHG-003)
- [x] `TechCorp.Identity` model of Conditional Access: design rules + what-if of 17 sign-ins on every push ([report](16-reports/identity/conditional-access-what-if.md)); Graph bodies exported in report-only state
- [x] SSPR with password writeback (Entra Connect step added)
- [x] Intune: auto-enrolment GPO for the hybrid fleet, compliance policy (BitLocker, Defender, risk, OS pin), 13 profiles each naming the GPO it replaces, update rings checked against BR-16, Autopilot for refreshes, app protection for personal phones
- [x] 46 new Pester tests; 4 scenarios (SC-M365-006 … 009, one simulated); lessons learned
- [ ] Lab tenant: registration campaign, policies created report-only → on, What If replay of the 17 cases, a laptop enrolled and made non-compliant (SC-M365-008); evidence in `16-reports/identity/`

**Exit criteria:** no sign-in to company data without MFA, from an unknown
country, or from an unmanaged laptop – and the design proves it on every
push before any change reaches the tenant. *Remaining:* the lab tenant.

### 🟡 Milestone 8 – PowerShell administration (Training Phase 7) – scripts and tests complete, lab runs pending

- [x] Shared module `TechCorp.Admin` (21 functions, pure where possible, `-Now` injectable) used by every new script
- [x] Joiner script: validation, unique logon names, employee ID, spare laptop, OU/groups from the CSVs, disabled-until-start account, one-time password shown once (PS-CHG-001)
- [x] Leaver script: safety checks, rollback record, cloud steps, disable/reset/strip groups/move, in the order that keeps the mailbox
- [x] Reports: stale accounts (users + computers), password expiry reminders for `adm-`/`wadm-` (PS-CHG-002), hardware inventory with warranty and live CIM collection
- [x] Maintenance: server health (uptime, disks, reboot, role services, event log, clock), retention clean-up with safety rails, service-port test from `data/server-roles.csv`, daily check → one HTML page and exit code
- [x] 248 Pester tests (unit + script tests with AD/Graph/EXO mocks + script standards), run in CI on Linux (PS 7) and Windows (PS 5.1 + 7)
- [x] 5 scenarios designed (SC-PS-001 … 005); lessons learned; design changes PS-CHG-001/002
- [ ] Scripts run against the lab domain and tenant, evidence in `16-reports/`; scenarios moved to *Solved*

**Exit criteria:** joiners, leavers and the recurring reviews are one command
each, every rule they apply is covered by an automated test, and nothing
changes without `-WhatIf` support and a record. *Remaining:* lab runs against
a live domain (needs the M5 lab).

### 🟡 Milestone 9 – Cybersecurity (Training Phase 9) – controls, procedures and scripts complete, lab evidence pending

Done before helpdesk (Phase 8, now M11) on request.

- [x] Control register: 26 controls traced to BR-xx and CIS Controls v8, each with a verification (CI-checked)
- [x] Endpoint protection: Defender for Business onboarding, antivirus policy, 16 ASR rules (14 Block, 2 Audit) as data → GPO `C-AllComputers-Defender`
- [x] Hardening baseline (26 checks, GPO-backed, CI cross-checked with the GPO data) and `Test-TechCorpHardening.ps1`
- [x] Access control: admin tiers, approved privileged members (AD + Entra, CI-checked), quarterly review, `Get-TechCorpPrivilegedAccessReport.ps1`
- [x] Phishing: `phishing@` reporting mailbox, triage procedure, `Get-TechCorpPhishingReport.ps1`, worked investigation of four samples, awareness programme
- [x] Incident response: plan (roles, severities, evidence, GDPR 72 h), 5 playbooks, containment script, 3 tabletop exercises
- [x] Security logging: sources vs BR-18, member audit policy GPO, retention, daily review with 16 detection rules on a synthetic week of events
- [x] 158 new Pester tests for the security module and scripts (406 in total, CI green on Linux and Windows); 6 scenarios designed (SC-SEC-001 … 006); lessons learned; design changes SEC-CHG-001 … 005
- [ ] Defender onboarded and GPOs applied in the lab; scripts run against the lab domain/tenant; GoPhish campaign and TT-01 held; scenarios moved to *Solved*

**Exit criteria:** every control can be shown working by a script or a
procedure, a reported phishing message gets a decision within an hour, and
the first 15 minutes of each incident type are written down and rehearsed.
*Remaining:* lab execution, simulation and tabletop evidence.

### 🟡 Milestone 10 – Backup and recovery (Training Phase 10) – backups, failure simulations and restore drill complete, lab restores pending

Done before helpdesk (Phase 8, now M11) on request: *create backups, simulate failures and test restoration*.

- [x] Backup strategy 3-2-1-1-0: what is (and is not) backed up, where, retention (GFS), protection of the backups from ransomware, monitoring, cost vs BR-31
- [x] Job register `backup-jobs.csv` – 11 jobs (VM images, file shares, AD system state, GPOs, Microsoft 365, firewall/switch configs) with RPO/RTO, retention, runbook and lab method (CI-checked, incl. AD backups ≤ tombstone lifetime)
- [x] Backup engine `TechCorp.Backup` (18 functions): content-addressed, SHA-256-verified, incremental snapshots, offsite copy, GFS retention, ransomware anomaly check, repair from the copy
- [x] Scripts: `Backup-TechCorpData.ps1`, `Restore-TechCorpData.ps1` (last clean point, restore beside, hash proof), `Test-TechCorpBackup.ps1` (daily/weekly check), `Invoke-TechCorpRestoreDrill.ps1`
- [x] 12 failure simulations (FS-01 … FS-12); the six file-level ones **performed** by the automated drill – 6/6 recovered within RPO/RTO, every file verified by hash ([report](16-reports/backup/restore-drill-2026-12-01.md)), drill runs in CI on every push
- [x] Disaster recovery plan (declaration, recovery order, objectives per service, cloud restore times) and six runbooks RP-01 … RP-06
- [x] Restore-test plan (quarterly, BR-24) and log (CI-checked evidence links); 108 new Pester tests (514 in total, CI green on Linux and Windows); 6 scenarios designed (SC-BCK-001 … 006); lessons learned; design changes BCK-CHG-001 … 005
- [ ] Lab restores FS-07 … FS-12 (DC rebuild, AD objects, VM image, host loss, Microsoft 365, firewall) performed and logged; DR-TT-01 tabletop held; scenarios moved to *Solved*

**Exit criteria:** every job has an RPO, an RTO and a runbook; a damaged,
deleted or encrypted file comes back proven identical within its targets;
backups cannot be deleted with a domain credential; and restore tests are
performed and recorded, not just planned. *Remaining:* lab restores of VMs,
AD, Microsoft 365 and the network, and the DR tabletop.

### ✅ Milestone 11 – Helpdesk (Training Phase 8) – process, helpdesk and exercise complete (e-mail channel with the lab tenant)

- [x] Ticketing process (HD-PRC-001): channels, impact × urgency priority matrix, SLAs in business hours (Europe/Athens, Greek public holidays), escalation, major incidents, closure and knowledge
- [x] Zammad in Docker, configured entirely from CSVs by `Initialize-TechCorpHelpdesk.ps1` (idempotent, `-WhatIf`); build procedure proven by two clean rebuilds
- [x] Knowledge base: the 10 starter articles (HW-001/002, WIN-001/002, NET-001/002, AD-001, M365-001, PRN-001, SEC-001), request forms, canned responses
- [x] Exercise: 10 tickets, each recording work really done elsewhere in the lab, worked through the process – 10/10 within SLA, Zammad's clock and the unit-tested module agree ([report](16-reports/helpdesk/exercise-report.md)); re-checked in CI from the export
- [x] `TechCorp.Helpdesk` module (SLA clock, priority matrix, Zammad bodies) and 81 Pester tests; 5 scenarios (SC-HD-001 … 005); lessons learned
- [ ] E-mail channel (`support@`) connected in the lab tenant; role-plays SC-HD-003/005 performed

**Exit criteria:** every request has a priority, an owner and an SLA that is
measured, not estimated; recurring problems have a knowledge-base article.
*Remaining:* the e-mail channel and the role-plays.

### ✅ Milestone 12 – Monitoring, maintenance and asset management (Training Phase 11) – monitoring demonstrated against the lab helpdesk

- [x] Monitoring plan (MON-PRC-001): availability / health / security layers; 10 office checks with priority, helpdesk group and KB, cross-checked against inventory and IP plan in CI
- [x] `Invoke-TechCorpMonitor.ps1`: one ticket per outage, no duplicates, closed with a note on recovery, run log for BR-19 – **demonstrated live** against Zammad ([MON-RPT-001](16-reports/monitoring/monitoring-demo.md))
- [x] Maintenance calendar: 24 daily … yearly tasks as data, 2027 calendar generated with Patch Tuesday and Greek holidays ([calendar-2027.md](13-maintenance-calendar/calendar-2027.md))
- [x] Asset management: lifecycle, refresh plan, RMA, disposal (BR-12); licence register with demand computed from people and hardware, [licence report](16-reports/assets/licence-report.md) (BR-27, BR-31)
- [x] `TechCorp.Operations` module and Pester tests (real loopback sockets, mocked Zammad); 5 scenarios (SC-OPS-001 … 005); lessons learned
- [ ] Office checks MON-01 … MON-10 running on TC-SYNC01; external uptime check

**Exit criteria:** an outage reaches the helpdesk before the users do, every
recurring task has a date and an owner, and every asset and licence is
accounted for. *Remaining:* the office deployment itself.

### ✅ Milestone 13 – Policies, procedures and capstone (Training Phase 12)

- [x] Acceptable Use Policy (POL-001, BR-29), onboarding (POL-PRC-001), offboarding (POL-PRC-002), access management (POL-PRC-003), change management (POL-PRC-004) – linked to the scripts that carry them out
- [x] Capstone scenario week SC-CAP-001: the first year replayed through the helpdesk
- [x] [Requirements traceability](16-reports/final/requirements-traceability.md): every BR with its evidence and an honest status
- [x] [Skills matrix](15-documentation/skills-matrix.md), [CV entry](15-documentation/cv-entry.md), glossary updated
- [ ] Run the capstone week once the lab domain and tenant exist; AUP signatures at move-in

**Exit criteria:** every rule a manager must approve is written and
approved; the project can be explained honestly – what was performed, what
was simulated, what is designed.

## Training phases (Milestone 4 onwards)

Each phase = one milestone (except Phases 2–3 → M5 and Phases 4–5 → M6; Phases 7, 9 and 10 were done before 6 and 8) = one or more lab sessions, a set of procedures, at
least five solved scenarios, and evidence.

| Phase | Milestone | Topic | Main folders |
|---|---|---|---|
| 1 | M4 | Network infrastructure: IP addressing, VLANs, DHCP, DNS, switching, routing (pfSense + Packet Tracer) | `02`, `07`, `14` |
| 2 | M5 | Windows Server install, AD DS, DNS, second DC | `03` |
| 3 | M5 | Users, groups, OU design, Group Policy, file shares & NTFS permissions | `03`, `07`, `14` |
| 4 | M6 | Windows 11 deployment, domain join, software, drivers, printers | `04`, `07`, `14` |
| 5 | M6 | Microsoft 365: Entra Connect, licences, Exchange Online, Teams, SharePoint, OneDrive | `05` |
| 6 | M7 | Intune / device compliance, MFA, Conditional Access | `05`, `08` |
| 7 | M8 | PowerShell administration: onboarding/offboarding, reports, health checks, Pester tests | `07`, `14` |
| 8 | M11 | Helpdesk: ticketing process, SLAs, first-line procedures | `06`, `14` |
| 9 | M9 | Cybersecurity: security controls, Defender, hardening, phishing investigation, incident response, logs | `08`, `07`, `14` |
| 10 | M10 | Backup & recovery: create backups, simulate failures, test restoration, DR runbooks | `09`, `07`, `14` |
| 11 | M12 | Monitoring, maintenance & asset management | `10`, `11`, `13` |
| 12 | M13 | Policies, procedures & capstone "first year at TechCorp" scenario week | `12`, `14`, `16` |
