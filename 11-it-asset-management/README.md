# 11 – IT Asset Management

**Status:** ✅ Milestone 12 – lifecycle, licence register and reports complete (CI-checked); assets themselves arrive with the office (Feb 2027)

| Field | Value |
|---|---|
| Document ID | AST-PRC-001 |
| Owner | IT Specialist (approvals: Operations Manager; purchases above €1,000: CEO) |
| Last reviewed | 2026-12-07 |
| Requirements | BR-12 (data on disposed disks), BR-27 (licences tracked), BR-28 (assets with owner, location, warranty), BR-30/31 (budget) |

What TechCorp owns, who has it, whether it is under warranty, and whether
every piece of software on it is licensed – kept as data, checked in CI and
reported monthly.

## 1. Sources of truth

| Register | File | Checked by |
|---|---|---|
| Hardware (114 assets: owner, location, VLAN/IP, warranty years, status) | [hardware-inventory.csv](../01-office-deployment/equipment-inventory/hardware-inventory.csv) | `Test-RepoData.ps1` (unique tags, people, switch ports, IPs) · [Get-TechCorpInventoryReport.ps1](../07-powershell/reporting/Get-TechCorpInventoryReport.ps1) (warranty, spares, assignment; `-Live` adds serial numbers and OS build from the laptops) |
| Software licences (9 products) | [software-licenses/software-licenses.csv](software-licenses/software-licenses.csv) | [Get-TechCorpLicenceReport.ps1](../07-powershell/reporting/Get-TechCorpLicenceReport.ps1) – demand computed from the people and hardware data |
| Who uses what | [employees.csv](../00-company-overview/data/employees.csv) (`AssetTag`, `DeviceTier`) | Inventory report: every employee has exactly one laptop, no asset is assigned to a leaver |

## 2. Lifecycle

```mermaid
flowchart LR
    P[Planned] --> O[Ordered] --> S[In stock] --> D[Deployed]
    D --> R[In repair] --> D
    D --> S
    D --> X[Retired] --> W[Wiped and disposed]
```

| Stage | Entry criterion | Record |
|---|---|---|
| Planned → Ordered | Approved purchase (ticket, budget line) | PO number in the ticket |
| Ordered → In stock | Delivered, asset tag label stuck on, serial recorded | `hardware-inventory.csv` row; for laptops the Autopilot hash uploaded ([Intune §5](../05-microsoft-365/intune/README.md#5-autopilot-for-refresh-laptops)) |
| In stock → Deployed | Hand-over to the user (signed, AUP acknowledged – BR-29) | `AssignedTo`, `employees.csv AssetTag` |
| Deployed → In repair | Fault confirmed (KB, diagnostics) – warranty claim (§4) | Ticket; loan laptop from stock |
| Deployed → In stock | Leaver returns the laptop ([offboarding](../12-policies-procedures/offboarding.md)) | Reset (Autopilot reset / re-image), `AssignedTo = Stock` |
| → Retired | End of life (§3), beyond economic repair, lost/stolen ([PB-05](../08-cybersecurity/incident-response/playbooks/pb-05-lost-device.md)) | `Status = Retired`, reason |
| Retired → Disposed | Data destroyed (§5), certificate received | Certificate filed with the asset record |

## 3. Refresh plan

| Asset | Life | Warranty bought | Refresh |
|---|---|---|---|
| Laptops | 4 years | 3 years NBD on-site (+1 year extension in year 3 if refresh is deferred) | 2031; refreshes are Entra-joined via Autopilot |
| Server TC-HV01 | 5 years | 3 years NBD, extended to 5 | 2032 |
| Switch / firewall / APs | 5–7 years | Per inventory (`WarrantyYears`) | When firmware support ends |
| NAS disks | 5 years or first SMART warning | 3 years | Replace failing disk from the spare on the shelf |
| Monitors, docks | Until broken | 3 years | Spares from the 2-per-desk stock |

The yearly task MT-Y05 (September) runs the inventory report with next
year's date to put refreshes and warranty extensions into the budget (BR-31).

## 4. Warranty claims (RMA)

1. Confirm the fault with the KB article (e.g. [HW-002](../06-helpdesk/hardware/kb-hw-002-monitor-no-signal.md)) and vendor diagnostics; note the error code.
2. Check `WarrantyYears` + in-service date (`Get-TechCorpInventoryReport.ps1` lists the end date).
3. Open the vendor case with serial number and diagnostics; record the case number in the ticket.
4. **Laptop going to the vendor:** BitLocker stays on; remove nothing; the user gets a loan laptop from stock. If the vendor replaces the disk, the old disk is kept or destroyed under §5 (vendor "keep your drive" option).
5. Returned device: verify, back to the user, ticket closed with the RMA number.

## 5. Disposal and data destruction (BR-12)

- Laptops: BitLocker-encrypted throughout life; at disposal **Autopilot reset
  / Windows reset with "clean the drive"** and the device removed from
  Intune, Entra ID and AD. Then to a certified recycler.
- Server and NAS disks: physically destroyed (shredder service) – they held
  every department's data. The recycler's **certificate of destruction**
  lists serial numbers; it is attached to the asset record.
- Phones are personal (BYOD): only the company data is wiped (app protection, M7).

## 6. Licence management (BR-27)

[software-licenses.csv](software-licenses/software-licenses.csv) lists every
paid or licence-bound product with metric, quantity, demand rule, cost,
renewal date and where the proof of licence is kept:

| Rule | Meaning |
|---|---|
| `employees` | One per person (Microsoft 365, Windows Server User CALs, password manager, M365 backup) |
| `laptops` | One per laptop (Windows 11 Pro OEM) |
| `virtual-servers/2` | Windows Server Standard licences all 16 host cores and covers **two** Windows VMs per licence – a fifth VM needs a third licence |
| `tier:Creative` | People with that device tier (Adobe Creative Cloud) |
| `inventory:Firewall` | One per device of that category |

The monthly licence report ([latest](../16-reports/assets/licence-report.md))
FAILs an under-licensed product, WARNs about unused subscriptions and
renewals in the next 90 days, and compares the subscription total with the
BR-31 opex budget. Software installed outside the approved catalogue
([app-catalogue.csv](../04-endpoint-management/software-installation/app-catalogue.csv))
is found by Intune's *Discovered apps* report and handled as a ticket.

## Related

- [Monitoring](../10-monitoring-maintenance/README.md) · [Maintenance calendar](../13-maintenance-calendar/README.md)
- Scenarios: [SC-OPS-004](../14-scenarios/operations/sc-ops-004-new-starter-no-licence-left.md), [SC-OPS-005](../14-scenarios/operations/sc-ops-005-laptop-dies-out-of-warranty.md)
