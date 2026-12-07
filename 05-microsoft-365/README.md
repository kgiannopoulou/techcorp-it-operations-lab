# 05 – Microsoft 365

**Status:** ✅ Milestone 6 – accounts, e-mail, Teams, SharePoint/OneDrive designed, scripted and documented · ✅ Milestone 7 – MFA, Conditional Access, SSPR and Intune designed and simulated in CI · 🧪 lab tenant pending

Microsoft 365 Business Premium for 20 people: one identity synced from AD,
group-based licensing, Exchange Online, Teams with dynamic membership,
SharePoint and OneDrive. Like `03-windows-server`, the design is **data**
(CSVs) validated in CI and applied by scripts in
[07-powershell/microsoft-365](../07-powershell/microsoft-365/).

## Build order

| # | Document | ID | Result |
|---|---|---|---|
| 1 | [tenant/tenant-setup.md](tenant/tenant-setup.md) | M365-PRC-001 | Tenant, break-glass + cloud admin, org settings, security defaults |
| 2 | [entra-connect/entra-connect-sync.md](entra-connect/entra-connect-sync.md) | M365-PRC-002 | Users, licensing group and laptops synced; hybrid join |
| 3 | [user-management/licensing-and-lifecycle.md](user-management/licensing-and-lifecycle.md) | M365-PRC-003 | Licences via group, joiner/mover/leaver in the cloud |
| 4 | [exchange-online/exchange-online.md](exchange-online/exchange-online.md) | M365-PRC-004 | DNS, DKIM/DMARC, shared + room mailboxes, mail security, scan-to-e-mail, Gmail migration |
| 5 | [teams/teams.md](teams/teams.md) | M365-PRC-005 | 7 teams with dynamic membership, channels, tenant policies |
| 6 | [sharepoint/sharepoint-and-onedrive.md](sharepoint/sharepoint-and-onedrive.md) | M365-PRC-006 | Site sharing levels, intranet, OneDrive KFM and sync restriction |
| 7 | [entra-id/README.md](entra-id/README.md) | M365-PRC-007 | Authentication methods, 8 Conditional Access policies (report-only rollout in 3 waves), SSPR + writeback, break-glass alerts |
| 8 | [intune/README.md](intune/README.md) | M365-PRC-008 | Auto-enrolment of the hybrid fleet, compliance, endpoint security profiles replacing GPOs, update rings (BR-16), Autopilot, app protection for phones |

## Source data (CI-validated by `Get-TechCorpM365Plan.ps1 -SelfTest`)

| File | Contents |
|---|---|
| [tenant/cloud-admins.csv](tenant/cloud-admins.csv) | 2 break-glass + 1 daily cloud admin, roles |
| [exchange-online/mailboxes.csv](exchange-online/mailboxes.csv) | 5 shared (`phishing@` added in M9) + 2 room mailboxes, Full Access / Send As |
| [teams/teams.csv](teams/teams.csv) | 7 teams: department rule, owners, channels, guest access |
| [sharepoint/sites.csv](sharepoint/sites.csv) | 8 sites and their external sharing level |
| [entra-id/conditional-access-policies.csv](entra-id/conditional-access-policies.csv) | CA001 … CA008: who, apps, conditions, grant, session, wave |
| [entra-id/ca-test-cases.csv](entra-id/ca-test-cases.csv) | 17 sign-ins with the expected decision (what-if, `Test-TechCorpConditionalAccess.ps1`) |
| [entra-id/named-locations.csv](entra-id/named-locations.csv) · [authentication-methods.csv](entra-id/authentication-methods.csv) · [cloud-groups.csv](entra-id/cloud-groups.csv) | Office IP and EU/EEA countries · method policy · CA exclusion/exception and device groups |
| [intune/compliance-policies.csv](intune/compliance-policies.csv) · [configuration-profiles.csv](intune/configuration-profiles.csv) · [update-rings.csv](intune/update-rings.csv) | Compliance settings and actions · 13 profiles and the GPOs they replace · rings checked against BR-16 |

Plus from M5: `EntraSync` column in [ou-structure.csv](../03-windows-server/users-and-groups/ou-structure.csv)
and `LIC_M365_BusinessPremium` in [ad-groups.csv](../03-windows-server/users-and-groups/ad-groups.csv).

## Lab constraint

`techcorp.example` can never be verified in a real tenant (RFC 2606). The lab
uses the tenant's `onmicrosoft.com` domain: every script takes `-LabTenant
-TenantDomain <tenant>.onmicrosoft.com`. DNS cut-over, DKIM and the printer
connector are documented but production-only.

## Design changes in Milestone 6

| ID | Change | Why |
|---|---|---|
| [M365-CHG-001](exchange-online/exchange-online.md#5-scan-to-e-mail-from-tc-prn01-m365-chg-001) | Scan-to-e-mail via inbound connector on port 25 (was SMTP AUTH 587) | Basic-auth SMTP AUTH is being retired and is disabled tenant-wide |
| [M365-CHG-002](entra-connect/entra-connect-sync.md#design-change-m365-chg-002--the-disabled-ou-is-synced) | `TechCorp/Disabled` is in the sync scope | Moving a leaver out of scope deletes the cloud account and orphans the mailbox |

## Design changes in Milestone 7

| ID | Change | Why |
|---|---|---|
| [M365-CHG-003](entra-id/README.md#6-change-records) | Security defaults replaced by Conditional Access; `adm-eren.yeager` + Intune Administrator | Device, location and phishing-resistant requirements (BR-09, BR-11, BR-14) |
| [M365-CHG-004](entra-id/README.md#1-authentication-methods-m365-chg-004) | SMS and voice disabled | SIM swap and interception |
| M365-CHG-005 *(planned)* | CA005: compliant device only | Hybrid join proves ownership, not health |
