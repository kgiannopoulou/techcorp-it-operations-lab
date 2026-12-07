# Requirements Traceability – End of the Training Programme

| Field | Value |
|---|---|
| Report ID | RPT-FINAL-001 |
| Report type | Project status – requirement coverage |
| Date | 2026-12-07 |
| Author | IT Specialist |
| Audience | Operations Manager, CEO |

## Executive summary

All 33 business requirements have a design, a procedure and an owner.
**Six have been performed** – in the emulated network, the live lab
helpdesk or the restore drill – and **nine more are simulated**: their logic
runs in CI on the real design data on every push. The other 18 are designed
and become *Performed* when the VirtualBox domain and the Microsoft 365
lab tenant are built – and finally at the office move on 15 February 2027.

| Status | Meaning | Requirements |
|---|---|---:|
| **Performed** | Executed in a lab or a live system, with evidence in `16-reports/` | 6 |
| **Simulated** | Logic executed by scripts in CI on the real design data (no real infrastructure) | 9 |
| **Designed** | Design, procedure and checks written; nothing executed yet | 18 |

## Requirements

| ID | Requirement (short) | Where | Evidence | Status |
|---|---|---|---|---|
| BR-01 | One identity for everything | [03](../../03-windows-server/), [05](../../05-microsoft-365/) | AD plan self-test (CI) | Simulated |
| BR-02 | Company e-mail and shared mailboxes | [Exchange Online](../../05-microsoft-365/exchange-online/exchange-online.md) | M365 plan self-test (CI) | Simulated |
| BR-03 | Private department areas, company area | [file server](../../03-windows-server/file-services/file-server.md), AGDLP | Effective-access self-test (CI) | Simulated |
| BR-04 | Hot-desking with dock and two monitors | [workstation standard](../../01-office-deployment/workstation-deployment/workstation-standard.md) | – | Designed |
| BR-05 | Staff and guest Wi-Fi | [VLAN design](../../02-network-infrastructure/README.md) | [Container lab](../network/lab-report.md): guest isolation, guest DHCP | Performed (emulated) |
| BR-06 | Printing, scan-to-e-mail, Finance printer | [printing](../../04-endpoint-management/printers/printing.md) | – | Designed |
| BR-07 | Teams meeting rooms | [meeting rooms](../../04-endpoint-management/peripherals/desks-and-meeting-rooms.md) | – | Designed |
| BR-08 | Docker/WSL2 and client VPN for developers | [software deployment](../../04-endpoint-management/software-installation/software-deployment.md) | – | Designed |
| BR-09 | Secure remote access | [firewall rules](../../02-network-infrastructure/firewall/firewall-rules.md), Conditional Access | [CA what-if](../identity/conditional-access-what-if.md) (home PC, trip cases) | Simulated |
| BR-10 | Day-1 joiners, same-day leavers | [onboarding](../../12-policies-procedures/onboarding.md), [offboarding](../../12-policies-procedures/offboarding.md) | Joiner/leaver scripts tested with mocks (CI) | Simulated |
| BR-11 | MFA for all cloud sign-ins | [Conditional Access](../../05-microsoft-365/entra-id/README.md) | 17 what-if sign-ins, design rules (CI) | Simulated |
| BR-12 | Encrypted laptops | [BitLocker / Intune](../../05-microsoft-365/intune/README.md) | – | Designed |
| BR-13 | Endpoint protection centrally reported | [endpoint protection](../../08-cybersecurity/endpoint-protection/endpoint-protection.md) | – | Designed |
| BR-14 | No local admins; separate admin accounts | [access control](../../08-cybersecurity/access-control/access-control.md) | Privileged-access report tested (CI) | Designed |
| BR-15 | Guests / IoT cannot reach staff or servers | [firewall rules](../../02-network-infrastructure/firewall/firewall-rules.md) | [Container lab](../network/lab-report.md): 79 checks incl. denied paths | Performed (emulated) |
| BR-16 | Updates within 14 days | [update rings](../../05-microsoft-365/intune/README.md) | Ring arithmetic checked (CI) | Simulated |
| BR-17 | Phishing awareness | [awareness training](../../08-cybersecurity/phishing/awareness-training.md) | – | Designed |
| BR-18 | Logs retained ≥ 90 days | [security logging](../../08-cybersecurity/security-logs/security-logging.md) | Event-review rules tested on samples (CI) | Designed |
| BR-19 | 99.5 % business-hours availability | [monitoring](../../10-monitoring-maintenance/README.md), [helpdesk](../../06-helpdesk/) | [Monitoring demo](../monitoring/monitoring-demo.md) and [helpdesk exercise](../helpdesk/exercise-report.md) – live Zammad | Performed (lab) |
| BR-20 | 3-2-1 backups | [backup strategy](../../09-backup-disaster-recovery/README.md) | [Restore drill](../backup/restore-drill-2026-12-01.md) – engine on real files | Performed (synthetic share) |
| BR-21 | RPO ≤ 24 h | backup job register | Drill measures RPO per simulation | Performed (synthetic share) |
| BR-22 | RTO ≤ 4 h / 1 day | [DR plan](../../09-backup-disaster-recovery/disaster-recovery-plan.md) | – (VM/AD restores pending) | Designed |
| BR-23 | Survive a short power cut | UPS design, MT-Q05 | – | Designed |
| BR-24 | Restore tests performed and documented | restore-test log, MT-Q01 | [Restore drill](../backup/restore-drill-2026-12-01.md), re-run in CI | Performed (synthetic share) |
| BR-25 | Internet outage does not stop Support | 4G/5G failover design | – | Designed |
| BR-26 | GDPR access restricted and auditable | [access management](../../12-policies-procedures/access-management.md) | Effective-access self-test (CI) | Designed |
| BR-27 | Licences tracked | [licence register](../../11-it-asset-management/README.md#6-licence-management-br-27) | [Licence report](../assets/licence-report.md) (CI) | Simulated |
| BR-28 | Assets inventoried | [hardware inventory](../../01-office-deployment/equipment-inventory/hardware-inventory.csv) | Inventory checks (CI) | Simulated |
| BR-29 | AUP signed by everyone | [POL-001](../../12-policies-procedures/acceptable-use-policy.md) | – (signatures at move-in) | Designed |
| BR-30 | Capex ≤ €72,000 | [equipment list](../../01-office-deployment/equipment-inventory/equipment-list.md) | €71,520 estimate | Designed |
| BR-31 | Opex ≤ €18,000 / year | equipment list, licence report | €12,374 estimate; licences €7,684 | Designed |
| BR-32 | Simple for one IT person | [maintenance calendar](../../13-maintenance-calendar/README.md) | Busiest 2027 week 10.2 h planned | Designed |
| BR-33 | Deployed before 15 Feb 2027 | [deployment plan](../../01-office-deployment/planning/deployment-plan.md) | – | Designed |

## What happens next

1. **VirtualBox domain** (TC-DC01/02, TC-FS01, a Windows 11 client): run the
   M5/M8 scripts for real; BR-01, 03, 10, 14, 26 move to *Performed*.
2. **Microsoft 365 lab tenant**: Conditional Access in report-only, What If,
   one enrolled laptop; BR-02, 09, 11, 12, 13, 16 move to *Performed*.
3. **VM / AD restores and the DR tabletop**: BR-22.
4. **Office move** (Feb 2027): the physical requirements BR-04 … 08, 23, 25,
   29, 33 – recorded in a deployment report in `16-reports/deployment/`.
