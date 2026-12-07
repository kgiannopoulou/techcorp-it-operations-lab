# Onboard a New Starter

| Field | Value |
|---|---|
| Document ID | POL-PRC-001 |
| Owner | IT Specialist (HR starts it, the manager approves extra access) |
| Status | Approved – scripted parts tested in CI; first real run with the first 2027 hire |
| Last reviewed | 2026-12-07 |
| Related requirements | BR-10 (productive on day 1), BR-11, BR-17, BR-27, BR-29 |

## Purpose

A new starter signs in, has e-mail, files, Teams and a working laptop **on
day 1**, has signed the AUP and knows how to get help.

## Scope

Employees, contractors and interns. Not guests (guest Wi-Fi only) and not
external accounts in Teams (owner-managed, see SharePoint sharing).

## Prerequisites

- [ ] HR's [new-starter request](../06-helpdesk/ticket-templates/request-forms.md#1-new-starter-from-hr--5-working-days-before-the-start-date--br-10) at least **5 working days** before the start date
- [ ] A free licence of every per-user product – `Get-TechCorpLicenceReport.ps1` (SC-OPS-004)
- [ ] A spare laptop of the right tier in stock – `Get-TechCorpInventoryReport.ps1`

## Procedure

| When | Step | How | Done when |
|---|---|---|---|
| D-5 | 1. Ticket from HR, category *Account & access*, P4 | Request form | Ticket has all fields |
| D-5 | 2. Check licences and laptop | Licence report, inventory report | No FAIL; spare named |
| D-5 | 3. Plan and create the account – **disabled** until the start date (PS-CHG-001) | `New-TechCorpUser.ps1 -Path request.csv -PlanOnly`, then without `-PlanOnly` | Account in the department OU and groups; one-time password shown once, kept in the password manager's *Onboarding* folder |
| D-5 | 4. Record the person and the laptop | Add the printed row to `employees.csv`, `AssignedTo` in `hardware-inventory.csv`; push – CI validates | CI green |
| D-4 | 5. Microsoft 365 (after the next sync) | Licence via `LIC_M365_BusinessPremium`; dynamic Teams pick up the department ([licensing §2](../05-microsoft-365/user-management/licensing-and-lifecycle.md#2-joiner)) | Mailbox exists |
| D-3 | 6. Extra access approved by the data owner | Access request in the same ticket ([access management](access-management.md)) | Groups added |
| D-2 | 7. Prepare the laptop | Autopilot / build ([laptop build](../04-endpoint-management/README.md)); label, dock and headset | Compliant in Intune |
| Day 1 09:30 | 8. Enable the account; hand over in person | `Enable-ADAccount`; the user sets their password, registers MFA (Authenticator) and the password manager | User signed in with MFA |
| Day 1 | 9. AUP and security basics (20 min) | [POL-001](acceptable-use-policy.md) signed; how to report phishing; where to get help (Teams *IT Help*, `support@`) | Signature recorded in the ticket |
| Day 1 | 10. Check-out | Print, S: drive, Teams call, VPN if hybrid | User confirms in the ticket |
| Week 1 | 11. Phishing awareness module (BR-17) | [awareness-training.md](../08-cybersecurity/phishing/awareness-training.md) | Completion recorded |

## Verification

- `Get-ADUser <user> -Properties Enabled,MemberOf` – enabled, department groups.
- Entra: MFA method registered; Intune: laptop compliant, primary user set.
- The ticket shows AUP signed and the user's confirmation – then close it.

## Rollback

Start date cancelled: `Disable-TechCorpUser.ps1` (record kept), return the
laptop to stock, remove the row from `employees.csv`, release the licences.
