# Access Control: Least Privilege, Admin Tiers and Access Reviews

| Field | Value |
|---|---|
| Document ID | SEC-PRC-003 |
| Owner | IT Specialist |
| Status | Draft – becomes Approved after the first quarterly review |
| Last reviewed | 2026-11-30 |
| Related requirements | BR-11, BR-14, BR-26 |
| Source data | [privileged-access.csv](privileged-access.csv), [admin-accounts.csv](../../03-windows-server/users-and-groups/admin-accounts.csv), [cloud-admins.csv](../../05-microsoft-365/tenant/cloud-admins.csv) |

## 1. Principles

1. **Users are not administrators** (BR-14). Nobody, including the CEO and the
   IT Specialist's own daily account, is a local or domain admin.
2. **Admin rights live in separate accounts**, one per tier, and an account
   never crosses tiers:

   | Tier | Account | May sign in to | Never |
   |---|---|---|---|
   | 0 – identity | `adm-eren.yeager` (Domain Admins, Protected Users) | DCs, TC-SYNC01 | Laptops (GPO denies it – a 4625 `0xC000015B` proves it works) |
   | 1 – servers | `adm-eren.yeager` via `GG_IT_ServerAdmins` | Member servers | Laptops |
   | 2 – laptops / helpdesk | `wadm-eren.yeager` | Laptops, helpdesk tools | Servers, DCs |
   | Cloud | `adm-eren.yeager@…onmicrosoft.com` (cloud-only, specific roles) | Admin portals | Daily mail and Teams |
   | Break-glass | `Administrator`, `bg-admin01/02` | Only when everything else fails | Anything routine – every use is reported |

3. **Access follows the role, through groups** (AGDLP, M5) – never granted to a
   person directly, so a leaver or a mover is one group change.
4. **Every privileged membership is written down and approved** in
   [privileged-access.csv](privileged-access.csv), with an owner who signs the
   review. Empty is a valid approved state (Enterprise Admins, Schema Admins,
   the operator groups – SEC-CHG-003).

CI checks that the approved list agrees with the AD plan (`ad-groups.csv`),
the admin accounts and the cloud roles – a new role in `cloud-admins.csv`
without approval fails the build.

## 2. Quarterly access review (BR-26)

First working week of January, April, July, October. 45 minutes.

| Step | What | Tool |
|---|---|---|
| 1 | Privileged groups and admin roles vs approved list | `Get-TechCorpPrivilegedAccessReport.ps1 -IncludeEntra` |
| 2 | Stale and never-used accounts | `Get-TechCorpStaleAccountReport.ps1` (M8) |
| 3 | Department data: members of `GG_Finance_Users`, `GG_HR_Users`, `GG_Finance_Payroll` vs HR's list of roles | `Get-ADGroupMember` → printed for the department head |
| 4 | Guests and site sharing levels | Entra admin center → *Users* filtered on *User type = Guest*; `Get-SPOSite -Limit All \| Select Url, SharingCapability` vs [sites.csv](../../05-microsoft-365/sharepoint/sites.csv) |
| 5 | Break-glass: last sign-in, FIDO2 keys present, envelope sealed | Entra sign-in logs, office safe |
| 6 | Sign-off | HTML report signed by the owner of each group (Operations Manager for IT groups, CEO for Global Administrator) and stored in `\\TC-FS01\IT$\Reviews\<year>-Q<n>\` |

A FAIL (unapproved member) is removed the same day **unless** it is covered by
an open change record, in which case the change record gets a removal date.

## 3. Granting temporary privilege

Example: Enterprise Admins for a forest-wide change.

1. Change record with reason, start and end time, rollback.
2. `Add-ADGroupMember 'Enterprise Admins' adm-eren.yeager` – logged as 4728/4756 and
   flagged by the daily event review (*PrivilegedGroupAdd*); the change record
   explains it.
3. Do the work; remove the membership; the next event review shows *PrivilegedGroupRemove*.
4. Sign out everywhere – a Kerberos ticket keeps the old membership for up to 10 hours (SC-ACC-002).

## 4. Developers and elevation

Developers sometimes need admin rights (drivers, Docker networking). Rule:
`wadm-` performs the installation over Quick Assist; repeated needs are added
to the app catalogue (`Install-TechCorpBaseline.ps1`, M6). A developer never
gets a standing local admin account – LAPS is the escape hatch for IT, not
for users.
