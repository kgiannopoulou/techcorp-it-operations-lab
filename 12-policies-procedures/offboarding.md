# Offboard a Leaver

| Field | Value |
|---|---|
| Document ID | POL-PRC-002 |
| Owner | IT Specialist (HR or the manager starts it) |
| Status | Approved – `Disable-TechCorpUser.ps1` tested in CI with AD/Graph/EXO mocks; first real run with the first leaver |
| Last reviewed | 2026-12-07 |
| Related requirements | BR-10 (access ends the same day), BR-12, BR-26, BR-28 |

## Purpose

A leaver's access ends at the agreed time on their last day, the company
keeps their mail and files, and every device comes back.

## Scope

All leavers. **Hostile / immediate dismissal:** do steps 3–4 *while* the
meeting takes place, then the rest.

## Prerequisites

- [ ] [Leaver request](../06-helpdesk/ticket-templates/request-forms.md#2-leaver-from-hr-or-the-manager) with last day **and time**, mailbox and OneDrive hand-over, equipment list
- [ ] `adm-` account; Graph and Exchange Online sessions for the cloud steps

## Procedure

| When | Step | How |
|---|---|---|
| On receipt | 1. Ticket, category *Account & access*; reminder at the leaving time | Request form |
| Last week | 2. Hand-over of shared files and owned Teams/SharePoint sites to the manager | The leaver moves files; IT changes site owners |
| Leaving time | 3. Record, block, hand over, park – in this order | `Disable-TechCorpUser.ps1 -Identity <user> -Ticket <HD-…> -IncludeCloud` – records groups first, revokes sessions, mailbox → shared + manager access + auto-reply, disables and resets, removes groups (licence freed), moves to *Disabled* |
| Leaving time | 4. Devices | Laptop, dock, headset returned and checked against `hardware-inventory.csv`; MFA method removed; phone: company data wiped (app protection) |
| Same day | 5. Manual steps the script reports | OneDrive access for the manager; shared passwords the leaver knew changed (password manager shows them) |
| Next day | 6. Records | Row removed from `employees.csv` (git keeps history), laptop → *In stock* and reset ([asset lifecycle](../11-it-asset-management/README.md#2-lifecycle)) |
| +30 days | 7. Delete the account | `Get-TechCorpStaleAccountReport.ps1` lists *DisabledPastRetention* (MT-M02) |
| +90 days | 8. Remove the shared mailbox delegation if the manager agrees | Ticket reminder |

## Verification

- Sign-in as the leaver fails (AD and Entra); no active sessions.
- The leaver record CSV holds the old groups; licence count back to the free pool.
- Every asset in the request is *In stock*.

## Rollback

Wrong person or date: the leaver record lists the groups; re-enable the
account, add the groups back, move to the department OU; the shared mailbox is
converted back to a user mailbox after re-licensing.
