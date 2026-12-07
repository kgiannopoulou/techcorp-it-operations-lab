# Request Forms and Ticket Templates

| Field | Value |
|---|---|
| Document ID | HD-REF-002 |
| Owner | IT Specialist |
| Status | Approved |
| Last reviewed | 2026-12-07 |

Standard requests need the same information every time. Asking for it up front
saves a round trip (and a day on the SLA). In Zammad these are the text of the
web-form ticket and the `::moreinfo` canned response; offline the generic
[ticket template](../../15-documentation/templates/ticket-template.md) is used.

## 1. New starter (from HR, ≥ 5 working days before the start date – BR-10)

| Field | Example | Used by |
|---|---|---|
| Full name (as in the contract) | Marco Bott (new hire) | `New-TechCorpUser.ps1` – logon name, e-mail |
| Department, job title, manager | Customer Support, Customer Support Specialist, petra.ral | OU, groups, Teams (dynamic) |
| Start date | 2027-03-01 | Account created **disabled until the start date** (PS-CHG-001) |
| Work model, device tier | Hybrid, Standard | Laptop from the spares, app set |
| Extra access (shared mailboxes, shares) beyond the department default | support@ | Needs the data owner's approval in the ticket |

**Type** Service request · **Category** Account & access · **Priority** P4 (P3 when the start is < 5 days away).

## 2. Leaver (from HR or the manager)

| Field | Example |
|---|---|
| Name, last working day and **time** | Reiner Braun, 2027-04-30 17:30 |
| Mailbox: convert to shared / forward to / delegate to | Shared, delegate jean.kirstein, 90 days |
| OneDrive files: hand over to | jean.kirstein |
| Equipment to return | TC-LT-010, dock, headset |

Run `Disable-TechCorpUser.ps1` at the stated time (BR-10: access ends the same day).

## 3. Software request

| Field | Example |
|---|---|
| Software and version, why it is needed | draw.io desktop – network diagrams for clients |
| Is it in the [app catalogue](../../04-endpoint-management/software-installation/app-catalogue.csv)? | No → licence and security review |
| Licence: free / per user / company | Free (Apache 2.0) |
| Manager approval | jean.kirstein – approved in the ticket |

Not in the catalogue → reply `::outofscope` until approved; then add it to the
catalogue (and the licence register, BR-27) **before** installing.

## 4. Access request (shares, shared mailboxes, Teams, SharePoint)

| Field | Example |
|---|---|
| Resource | `\\corp.techcorp.example\dfs\Departments\Finance\Budgets` |
| Level | Read / Modify |
| Reason and end date (if temporary) | Audit support until 2027-03-31 |
| Approval | **Data owner** (department manager), not the requester's own manager if different |

Access is granted through the AGDLP group, never to the user directly
([groups-agdlp.md](../../03-windows-server/users-and-groups/groups-agdlp.md)); temporary access gets a reminder ticket for the end date.

## 5. Equipment (monitor, headset, dock, replacement)

| Field | Example |
|---|---|
| Item, reason | Replacement headset – microphone crackles |
| Asset tag of the faulty item (replacement) | TC-HS-002 |
| Delivery: office desk / home | Office |

Issued items are recorded against the user in
[hardware-inventory.csv](../../01-office-deployment/equipment-inventory/hardware-inventory.csv) the same day (BR-28).

## 6. Incident – what IT needs in the first message

> Which device (asset tag sticker) · what you were doing · the exact error
> (screenshot) · since when · can you work · is anyone else affected.

This is the canned response `::moreinfo`.
