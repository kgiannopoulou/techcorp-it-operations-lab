# Request, Grant and Review Access

| Field | Value |
|---|---|
| Document ID | POL-PRC-003 |
| Owner | IT Specialist (data owners approve, the Operations Manager signs the reviews) |
| Status | Approved – first quarterly review in April 2027 (MT-Q02) |
| Last reviewed | 2026-12-07 |
| Related requirements | BR-03, BR-14, BR-26 |

## Principles

1. **Least privilege** – the department default plus what the data owner approves.
2. **Groups, never people** – access is granted through AGDLP groups (files)
   and Microsoft 365 groups (Teams/SharePoint), so a review is a list of members.
3. **The data owner decides** – the department manager for department data,
   the Operations Manager for company-wide and privileged access.
4. **Separate admin accounts** – `adm-` for administration, never the daily
   account (BR-14); privileged roles per [access-control.md](../08-cybersecurity/access-control/access-control.md).

## Data owners

| Data | Owner |
|---|---|
| Management, company-wide, privileged access | Operations Manager |
| Finance | Finance Manager |
| HR & payroll | HR Manager |
| Sales & Marketing | Sales & Marketing Manager |
| Software Development, client environments | Development Team Lead |
| Customer Support, `support@` | Customer Support Lead |

## Requesting access

[Access request form](../06-helpdesk/ticket-templates/request-forms.md#4-access-request-shares-shared-mailboxes-teams-sharepoint)
in a ticket → data owner approves **in the ticket** → IT adds the group
membership → requester confirms. Temporary access has an end date and a
reminder ticket. Movers keep the old department's access only for the
agreed hand-over period (`Deploy-TechCorpAd.ps1` reports it).

## Reviews

| Review | When | Evidence |
|---|---|---|
| Privileged groups and roles, Conditional Access exception groups, break-glass test | Quarterly (MT-Q02, MT-Q03) | `Get-TechCorpPrivilegedAccessReport.ps1` output, signed by the Operations Manager |
| Department groups and shared mailboxes – each owner confirms members | Quarterly with MT-Q02 | Ticket per owner |
| Stale and disabled accounts | Monthly (MT-M02) | Stale-account report |
| External sharing links and guests | Quarterly | SharePoint sharing report |

A finding (someone who should not be there) is removed the same day and
recorded in the review.
