# 07 – PowerShell

**Status:** 🟡 Milestones 7–12 done (identity what-if, administrative, security, backup/restore, helpdesk and operations scripts + Pester tests, CI green) – network diagnostics (M4) · Active Directory (M5) · endpoints and Microsoft 365 (M6) · lab runs against a live domain and tenant pending

Automation scripts that replace repetitive manual work. Every script has
comment-based help (`Get-Help <script> -Full`), runs on Windows PowerShell 5.1
and PowerShell 7, has no hard-coded credentials, and is checked by
PSScriptAnalyzer **and Pester tests** in CI.

## Milestone 8 – administrative scripts

Day-to-day administration for one IT person (BR-32): joiners and leavers,
reviews nobody remembers to do, and a morning check that says in one page
whether anything is wrong. The logic lives in one shared module so it can be
unit tested; the scripts do the I/O.

| Script | Job | Runs on | Changes anything? |
|---|---|---|---|
| [user-management/New-TechCorpUser.ps1](user-management/New-TechCorpUser.ps1) | **Joiner** (BR-10): validates the HR request, unique logon name, next employee ID, spare laptop, OU + groups from the CSVs, creates the AD account (disabled until the start date), one-time password shown once; prints the `employees.csv` row to commit. `-PlanOnly` offline | DC / admin PC (RSAT) | Yes – `-WhatIf` |
| [user-management/Disable-TechCorpUser.ps1](user-management/Disable-TechCorpUser.ps1) | **Leaver** (BR-10): safety checks, group record (= rollback), revoke sessions, mailbox → shared + manager access + out-of-office, disable, reset, remove groups, move to `Disabled` – in the order that keeps the mailbox | DC / admin PC (+ Graph, EXO) | Yes – `-WhatIf`, ConfirmImpact High |
| [reporting/Get-TechCorpStaleAccountReport.ps1](reporting/Get-TechCorpStaleAccountReport.ps1) | Monthly review (BR-26): inactive, never-used, password-never-expires and past-retention users and computers → CSV + HTML | DC / admin PC | No |
| [reporting/Send-TechCorpPasswordExpiryNotice.ps1](reporting/Send-TechCorpPasswordExpiryNotice.ps1) | Reminds owners of `adm-`/`wadm-` accounts (PSO 365 days) at 14/7/3/1/0 days, from AD's own computed expiry | DC / admin PC | Sends mail only with `-SmtpServer` – `-WhatIf` |
| [reporting/Get-TechCorpInventoryReport.ps1](reporting/Get-TechCorpInventoryReport.ps1) | Asset report (BR-28): counts, warranty end, spare stock, laptops held by leavers; `-Live` collects model/serial/OS/RAM/disk over CIM | Anywhere | No |
| [maintenance/Get-TechCorpServerHealth.ps1](maintenance/Get-TechCorpServerHealth.ps1) | Uptime, disks, pending reboot, role services from `data/server-roles.csv`, stopped automatic services, System-log errors, clock offset | Admin PC → servers (WinRM) | No |
| [maintenance/Remove-TechCorpOldFile.ps1](maintenance/Remove-TechCorpOldFile.ps1) | Retention clean-up of reports/logs with safety rails (no drive roots, system or profile folders) | Servers | Yes – `-WhatIf` |
| [maintenance/Invoke-TechCorpDailyCheck.ps1](maintenance/Invoke-TechCorpDailyCheck.ps1) | The 08:30 check: health + service ports + stale accounts + password expiry → one HTML page, exit code for a scheduled task | TC-FS01 (scheduled, gMSA) | Only the e-mail with `-MailTo` |
| [network-diagnostics/Test-TechCorpServicePort.ps1](network-diagnostics/Test-TechCorpServicePort.ps1) | Every server/device answers on the TCP ports its role needs (DNS, Kerberos, LDAP, SMB, ADWS, WinRM, printer ports) | MGMT VLAN | No |
| [modules/TechCorp.Admin](modules/TechCorp.Admin/TechCorp.Admin.psm1) | 21 shared functions: logon names, random passwords, expiry/stale/warranty/disk rules, TCP test, HTML report, logging, PASS/WARN/FAIL results | – | No |

```powershell
# offline - any PC
./07-powershell/user-management/New-TechCorpUser.ps1 -Path ./07-powershell/user-management/new-starters.example.csv -PlanOnly
./07-powershell/reporting/Get-TechCorpInventoryReport.ps1 -Now 2029-12-01
./07-powershell/maintenance/Get-TechCorpServerHealth.ps1          # this computer
# lab domain (MGMT VLAN, adm- account)
.\Disable-TechCorpUser.ps1 -Identity connie.springer -Ticket HD-2027-0042 -WhatIf
.\Invoke-TechCorpDailyCheck.ps1 -TimeSource TC-DC01
```

### Script standards

| Rule | How it is enforced |
|---|---|
| Comment-based help with synopsis, description and at least one example | `tests/ScriptStandards.Tests.ps1` |
| `[CmdletBinding()]`; anything that changes state supports `-WhatIf` / `-Confirm` | Pester (verbs Deploy/Disable/Install/New/Remove/Send/Set) |
| No credentials in code; passwords only as `SecureString`, generated, shown once, never logged | Pester (pattern scan) + onboarding test that the password is not in the record or log |
| Plain ASCII files – Windows PowerShell 5.1 reads BOM-less UTF-8 as ANSI | Pester |
| Data from the repository CSVs, never hard-coded in a script | Review; `Import-TcData` is the only reader |
| Results as `Check / Target / Status / Detail` rows; exit code 0 PASS, 1 WARN, 2 FAIL | `Get-TcExitCode`, unit tested |
| Evidence: CSV/HTML to `output/` (git-ignored), log lines `timestamp [LEVEL] message` | `Write-TcLog`, unit tested |
| Errors, warnings: PSScriptAnalyzer clean | CI |

### Tests

[tests/](tests/) holds **776 Pester tests** (248 from M8, 158 added in M9, 108 in M10, 192 in M11 and M7 – helpdesk, identity and the `-WhatIf` member-form rule – and 70 in M12 for operations; Pester 5 and 6), run in CI on Linux (PowerShell 7)
and Windows (Windows PowerShell 5.1 and PowerShell 7):

| Suite | What it proves |
|---|---|
| `TechCorp.Admin.Tests.ps1` | Every module function: name folding (`Zoë` → `zoe`), 20-character limit and collisions, password classes and uniqueness, expiry thresholds incl. PSO, stale-account rules, warranty, disks, exit codes, log format, file age selection, TCP against a real listener, `w32tm` parsing, HTML encoding |
| `UserManagement.Tests.ps1` | Joiner plan from the example CSV; collisions with `employees.csv` **and** AD; invalid rows rejected; account created disabled for a future start; password never in record/log. Leaver: exact order of the 10 changes, record before removal, `Domain Users` kept, stop when the mailbox conversion fails, refusals (admin, Domain Admins, built-in), `-WhatIf` changes nothing |
| `Reporting.Tests.ps1` | Stale and expiry reports on fixture exports; owner mapping for `adm-` accounts; inventory report on the repository data and on a fixture with a leaver's laptop |
| `Maintenance.Tests.ps1` | Clean-up on real files (age, pattern, recursion, `-WhatIf`, refusal of drive root and repository); port test against a real listener; health check and daily check on the Windows runner |
| `TechCorp.Security.Tests.ps1` (M9) | Every security-module function: MIME/QP/RFC 2047 decoding, lookalike domains, phishing indicators and verdict thresholds, inbox rules, event XML, all 16 detection rules and thresholds, baseline operators, privileged-membership comparison |
| `Security.Tests.ps1` (M9) | The five security scripts on the samples and fixtures; containment with AD/Graph/EXO mocks (order, evidence first, `-WhatIf`, refusals, password never written); hardening live on the Windows runner |
| `TechCorp.Backup.Tests.ps1` (M10) | Every backup-module function: anomaly rules, GFS retention, RPO status, restore-point choice, recovery objectives; the engine on real files (dedup, incremental, restore, corruption, copy, repair, prune) |
| `Backup.Tests.ps1` (M10) | The four backup scripts end to end, including the six-failure restore drill |
| `TechCorp.Helpdesk.Tests.ps1` (M11) | SLA clock (business hours, DST, holidays), priority matrix, SLA results and KPIs, exercise validation, Zammad request bodies |
| `TechCorp.Identity.Tests.ps1` (M7) | Conditional Access model on the 17 committed sign-ins and on edge cases (break-glass, travel exception, AND/OR, legacy clients), design rules, Graph bodies, BR-16 ring maths, the what-if script |
| `Helpdesk.Tests.ps1` (M11) | Initialise / exercise / report scripts against a mocked Zammad API; report on the committed export and on breach fixtures |
| `TechCorp.Operations.Tests.ps1` (M12) | Patch Tuesday, maintenance dates moved off weekends and holidays, licence demand rules and compliance, monitor checks against real loopback sockets and `.invalid` names, ticket decisions |
| `Operations.Tests.ps1` (M12) | Monitor against a mocked Zammad: one ticket, no duplicate, closed on recovery, `-WhatIf`, log; calendar and licence report on the repository data |
| `ScriptStandards.Tests.ps1` | The standards table above, for every script in this folder and all six modules; no `ForEach-Object <Member>` in scripts (it is skipped under `-WhatIf`) |

AD, Graph and Exchange Online do not exist on a CI runner: the tests replace
them with stub functions and Pester mocks. That proves **what** a script would
change and in **which order** – not that a real domain accepts it; that is the
lab run (M5 lab), still pending.

```powershell
Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser -SkipPublisherCheck   # once; Windows ships Pester 3.4
./07-powershell/tests/Invoke-TechCorpTests.ps1 -Output Detailed
```

### Scheduling

| Task | When | Command |
|---|---|---|
| Daily check | Mon–Fri 08:00 | `Invoke-TechCorpDailyCheck.ps1 -TimeSource TC-DC01 -MailTo it@techcorp.example -SmtpServer <relay>` |
| Password reminders | Daily 07:30 | `Send-TechCorpPasswordExpiryNotice.ps1 -SmtpServer <relay>` |
| Stale-account review | 1st working day of the month | `Get-TechCorpStaleAccountReport.ps1` → reviewed and signed off by the Operations Manager |
| Inventory report | Monthly + before budget planning | `Get-TechCorpInventoryReport.ps1 -Live -ComputerName (laptops)` |
| Report clean-up | Sunday 03:00 | `Remove-TechCorpOldFile.ps1 -Path D:\Shares\IT\Reports -OlderThanDays 90 -Recurse -Force -Confirm:$false` |

Tasks run on TC-FS01 as a gMSA (no stored password – Phase 10), from a
`git clone` of this repository, so the scripts are never marked as downloaded
(SC-PS-001). The registration command is in the help of
`Invoke-TechCorpDailyCheck.ps1`.

### Design changes in Milestone 8

| ID | Change | Why |
|---|---|---|
| PS-CHG-001 | Joiner accounts are created by `New-TechCorpUser.ps1`, **disabled until the start date**; `employees.csv` gets the row afterwards (printed by the script). `Deploy-TechCorpAd.ps1` stays for the initial bulk build and for keeping attributes in line | An enabled account with a known one-time password, sitting unused for weeks before day 1, is an easy target; one person creating one account should not need a full domain deploy |
| PS-CHG-002 | Password-expiry reminders only matter for `adm-`/`wadm-` accounts and are sent to the **owner's** mailbox, using AD's computed expiry (`msDS-UserPasswordExpiryTimeComputed`) | Staff passwords never expire (user-accounts.md §3); admin accounts have no mailbox; computing from the domain policy would ignore `PSO-AdminAccounts` |

Data the scripts need and no earlier CSV had – which services and ports each
server role must offer – is in [data/server-roles.csv](data/server-roles.csv)
(Pester checks every host exists in the hardware inventory).

Scenarios: [14-scenarios/automation](../14-scenarios/automation/) (SC-PS-001 … 005) · Lessons: [m8-powershell-administration.md](../15-documentation/lessons-learned/m8-powershell-administration.md).

## Milestone 9 – security scripts

Practise security controls, phishing investigation and incident response
([08-cybersecurity](../08-cybersecurity/)). The rules live in a second module,
[TechCorp.Security](modules/TechCorp.Security/TechCorp.Security.psm1) (19
functions, no I/O), so every detection rule and phishing indicator is unit
tested; the scripts collect and report.

| Script | Job | Runs on | Changes anything? |
|---|---|---|---|
| [security/Get-TechCorpPhishingReport.ps1](security/Get-TechCorpPhishingReport.ps1) | Phishing triage of reported `.eml` files: headers, SPF/DKIM/DMARC from the topmost `Authentication-Results`, lookalike domains, display-name impersonation, link text vs link, risky attachments → score, verdict, defanged HTML + IOC CSV | Admin PC | No |
| [security/Get-TechCorpSecurityEventReport.ps1](security/Get-TechCorpSecurityEventReport.ps1) | Daily security log review: 16 detection rules (password spray, brute force, enumeration, lockouts, privileged group changes, cleared logs, new services, admin out of hours, tiering, Defender) on DC/server events or an export | Admin PC → DCs (Event Log Readers) | No |
| [security/Test-TechCorpHardening.ps1](security/Test-TechCorpHardening.ps1) | Hardening baseline (26 checks) + 16 ASR rules verified on a computer; `-ExportState` / `-StateCsv` to assess elsewhere | Any Windows computer | No |
| [security/Get-TechCorpPrivilegedAccessReport.ps1](security/Get-TechCorpPrivilegedAccessReport.ps1) | Quarterly review: privileged AD groups (recursive) and Entra roles vs `privileged-access.csv`; admin-account owners and password age; sign-off table | Admin PC (RSAT, Graph) | No |
| [security/Invoke-TechCorpAccountContainment.ps1](security/Invoke-TechCorpAccountContainment.ps1) | PB-02 for a compromised staff account: evidence JSON first, revoke sessions, disable, random password, delta sync, remove suspicious inbox rules and external forwarding; refuses admin accounts | Admin PC (RSAT, Graph, EXO) | Yes – `-WhatIf`, ConfirmImpact High |

```powershell
# offline - any PC, on the synthetic samples
./07-powershell/security/Get-TechCorpPhishingReport.ps1 -Path ./08-cybersecurity/phishing/samples
./07-powershell/security/Get-TechCorpSecurityEventReport.ps1 -InputCsv ./08-cybersecurity/security-logs/samples/security-events-2027-w10.csv
.\Test-TechCorpHardening.ps1                                           # this computer, elevated
# lab domain
.\Get-TechCorpSecurityEventReport.ps1 -ComputerName TC-DC01, TC-DC02, TC-FS01 -Hours 24
.\Invoke-TechCorpAccountContainment.ps1 -Identity sasha.blouse -Ticket INC-2027-0003 -IncludeCloud -SyncServer TC-SYNC01 -WhatIf
```

Tests: `TechCorp.Security.Tests.ps1` (every module function: MIME/QP/RFC 2047
decoding, lookalike domains, indicator weights and verdict thresholds,
suspicious inbox rules, Windows event XML, every detection rule and
threshold, baseline operators, privileged-membership comparison) and
`Security.Tests.ps1` (each script on the samples and fixtures; containment
with AD/Graph/EXO mocks: order, evidence before change, `-WhatIf`, refusals,
password never written; hardening live on the Windows runner).

## Milestone 10 – backup and restore scripts

Create backups, simulate failures and test restoration
([09-backup-disaster-recovery](../09-backup-disaster-recovery/)). The engine is
a third module, [TechCorp.Backup](modules/TechCorp.Backup/TechCorp.Backup.psm1)
(18 functions): a content-addressed repository where every stored file is
named by its SHA-256, so backups, copies and restores can all be **proven**.

| Script | Job | Runs on | Changes anything? |
|---|---|---|---|
| [backup/Backup-TechCorpData.ps1](backup/Backup-TechCorpData.ps1) | Backup job (BJ-04 from `backup-jobs.csv`, or ad hoc): incremental snapshot, offsite copy verified on arrival, GFS retention; FAIL when the new snapshot looks like ransomware | TC-FS01 (lab: any PC) | Yes – `-WhatIf` |
| [backup/Restore-TechCorpData.ps1](backup/Restore-TechCorpData.ps1) | Restore by snapshot ID or "last clean point before"; into a new folder only (or `-Force -ReplaceOriginal`); damaged objects read from the offsite copy; every file hash-verified; restore record for the ticket | TC-FS01 / admin PC | Yes – `-WhatIf` |
| [backup/Test-TechCorpBackup.ps1](backup/Test-TechCorpBackup.ps1) | Daily/weekly check: every snapshot restorable (`-Full` re-hashes), RPO per job, offsite copy age, suspicious snapshots, NAS-suite / M365 job history export | Admin PC | No |
| [backup/Invoke-TechCorpRestoreDrill.ps1](backup/Invoke-TechCorpRestoreDrill.ps1) | Restore drill FS-01 … FS-06 on a synthetic copy of the shares: deletion, overwrite, ransomware, bit rot, site loss → restore, verify, measure RPO/RTO; Markdown report for `16-reports` | Any PC, CI | Only its own sandbox |

```powershell
# offline - any PC
./07-powershell/backup/Invoke-TechCorpRestoreDrill.ps1
./07-powershell/backup/Backup-TechCorpData.ps1 -Source ./some-folder -Job LAB-Share -Repository ./output/nas -CopyTo ./output/offsite
./07-powershell/backup/Restore-TechCorpData.ps1 -Repository ./output/nas -Job LAB-Share -Include 'Company' -Destination ./output/restore
# lab / production
.\Backup-TechCorpData.ps1 -JobId BJ-04 -Repository \\TC-NAS01\backup\files -CopyTo <offsite> -ApplyRetention
.\Test-TechCorpBackup.ps1 -Repository \\TC-NAS01\backup\files -CopyRepository <offsite> -JobHistoryCsv <suite export>
```

Tests: `TechCorp.Backup.Tests.ps1` (anomaly rules, GFS retention incl. ISO
weeks and lock period, job status vs RPO, restore-point choice, recovery
objectives; the engine on real files: dedup, incremental, exclusions,
restore with timestamps, include, `-Force`, corrupt/missing objects, copy,
fallback restore, repair, prune) and `Backup.Tests.ps1` (the four scripts end
to end, including the full drill, which also runs as its own CI step).

## Milestone 7 – identity and device management

The Conditional Access and Intune design of [05-microsoft-365](../05-microsoft-365/)
is data; a fifth module, [TechCorp.Identity](modules/TechCorp.Identity/TechCorp.Identity.psm1)
(7 functions, no network), models how Entra ID evaluates it.

| Script | Job | Runs on | Changes anything? |
|---|---|---|---|
| [microsoft-365/Test-TechCorpConditionalAccess.ps1](microsoft-365/Test-TechCorpConditionalAccess.ps1) | Design rules (break-glass excluded, MFA everywhere, legacy auth blocked, phishing-resistant admins, SMS off); what-if of the 17 sign-ins in `ca-test-cases.csv`; every policy covered; update rings vs BR-16. `-ExportPath` writes the Graph bodies (report-only) for the lab tenant | Anywhere (CI) | Only its output files |

```powershell
./07-powershell/microsoft-365/Test-TechCorpConditionalAccess.ps1 | Where-Object Status -ne 'PASS'
./07-powershell/microsoft-365/Test-TechCorpConditionalAccess.ps1 -ExportPath ./output/ca -MarkdownPath ./16-reports/identity/conditional-access-what-if.md
```

It proves the design is consistent, not that a tenant enforces it – the lab
tenant's What If tool and sign-in logs are the next step
([entra-id §7](../05-microsoft-365/entra-id/README.md#7-lab-procedure-when-the-lab-tenant-exists)).

## Milestone 11 – helpdesk scripts

Build, exercise and measure the helpdesk ([06-helpdesk](../06-helpdesk/)).
The SLA clock (business hours, Europe/Athens incl. daylight saving, Greek
public holidays), the impact × urgency matrix and the Zammad request bodies
live in a fourth module,
[TechCorp.Helpdesk](modules/TechCorp.Helpdesk/TechCorp.Helpdesk.psm1) (21
functions); only `Invoke-TcZammadRequest` touches the network.

| Script | Job | Runs on | Changes anything? |
|---|---|---|---|
| [helpdesk/Initialize-TechCorpHelpdesk.ps1](helpdesk/Initialize-TechCorpHelpdesk.ps1) | Makes Zammad match the repository: groups, P1–P4 priorities, business calendar with holidays, SLAs, *Category* field, canned responses, organisation, 20 customers, agent group access. Idempotent – a second run changes nothing | Admin PC → Zammad API | Yes – `-WhatIf` |
| [helpdesk/Invoke-TechCorpHelpdeskExercise.ps1](helpdesk/Invoke-TechCorpHelpdeskExercise.ps1) | Works the exercise tickets: report → acknowledgement on the user's channel → work log (internal notes) → resolution → closed; validates every row first | Admin PC → Zammad API | Yes – `-WhatIf` |
| [helpdesk/Get-TechCorpHelpdeskReport.ps1](helpdesk/Get-TechCorpHelpdeskReport.ps1) | Exports the tickets, measures each against its SLA independently of Zammad and compares both clocks; KPI vs the 90 % target → `16-reports/helpdesk`. `-InputCsv` re-checks an export offline (CI) | Anywhere | Only its report files |

```powershell
$env:TC_ZAMMAD_TOKEN = '<token>'           # from bootstrap-admin.rb, see 06-helpdesk/ticketing-system/zammad.md
./07-powershell/helpdesk/Initialize-TechCorpHelpdesk.ps1 -WhatIf
./07-powershell/helpdesk/Invoke-TechCorpHelpdeskExercise.ps1
./07-powershell/helpdesk/Get-TechCorpHelpdeskReport.ps1
# offline - any PC
./07-powershell/helpdesk/Get-TechCorpHelpdeskReport.ps1 -InputCsv ./16-reports/helpdesk/tickets.csv -MarkdownPath ./output/helpdesk.md
```

Tests: `TechCorp.Helpdesk.Tests.ps1` (time zones and DST, business minutes
and due times over weekends and holidays – the two functions are tested as
inverses, the priority matrix, SLA met/breached/running and the P1 24×7
option, KPIs, exercise validation, every Zammad body) and `Helpdesk.Tests.ps1`
(the three scripts against an in-memory mock of the Zammad API: what is
created, in which order, `-WhatIf` sends nothing, invalid rows create nothing;
the report on the committed export and on breach / disagreement / open-ticket fixtures).

## Milestone 12 – operations scripts

Monitoring, the maintenance calendar and licences ([10](../10-monitoring-maintenance/),
[11](../11-it-asset-management/), [13](../13-maintenance-calendar/)). A sixth module,
[TechCorp.Operations](modules/TechCorp.Operations/TechCorp.Operations.psm1), holds the
date rules, licence demand and the monitoring checks.

| Script | Job | Runs on | Changes anything? |
|---|---|---|---|
| [maintenance/Invoke-TechCorpMonitor.ps1](maintenance/Invoke-TechCorpMonitor.ps1) | Ping / TCP / HTTP / DNS checks with retries; opens one helpdesk ticket per outage, closes it on recovery; appends a run log. `-NoTickets` only reports | Monitoring host, every 5 min | Yes (tickets) – `-WhatIf` |
| [maintenance/Get-TechCorpMaintenanceCalendar.ps1](maintenance/Get-TechCorpMaintenanceCalendar.ps1) | Expands `maintenance-tasks.csv` into dates for a year; checks the holiday list and weekly workload | Anywhere (CI) | Only its output files |
| [reporting/Get-TechCorpLicenceReport.ps1](reporting/Get-TechCorpLicenceReport.ps1) | Purchased vs needed per licence, renewals, yearly cost vs BR-31 | Anywhere (CI) | Only its output files |

```powershell
./07-powershell/maintenance/Invoke-TechCorpMonitor.ps1 -NoTickets
./07-powershell/maintenance/Get-TechCorpMaintenanceCalendar.ps1 -Year 2027 -Summary
./07-powershell/reporting/Get-TechCorpLicenceReport.ps1 -Now 2027-11-20 | Where-Object Status -ne 'PASS'
```

## Earlier milestones' scripts

| Script | Purpose | Changes anything? |
|---|---|---|
| [network-diagnostics/Get-SubnetInfo.ps1](network-diagnostics/Get-SubnetInfo.ps1) | IPv4 subnet calculator (network, mask, wildcard, hosts). `-SelfTest` runs 12 test cases in CI | No |
| [network-diagnostics/Test-TechCorpNetwork.ps1](network-diagnostics/Test-TechCorpNetwork.ps1) | Client-side check of IP config, gateway, DNS and the inter-VLAN firewall policy; PASS/FAIL/SKIP table + CSV evidence | No (read-only probes) |

```powershell
./07-powershell/network-diagnostics/Get-SubnetInfo.ps1 10.10.50.200/26
./07-powershell/network-diagnostics/Test-TechCorpNetwork.ps1 -OutputPath .\output\staff.csv
```

### Active Directory (Milestone 5)

All five scripts read the same plan, built from the CSVs in
[03-windows-server](../03-windows-server/) – change the CSV, not the script.

| Script | Purpose | Runs on | Changes anything? |
|---|---|---|---|
| [active-directory/Get-TechCorpAdPlan.ps1](active-directory/Get-TechCorpAdPlan.ps1) | Builds the plan offline; `-SelfTest` validates naming, AGDLP, GPO targets and 65 effective-access tests (CI); `-Summary` prints the access matrix | Anywhere | No |
| [active-directory/Deploy-TechCorpAd.ps1](active-directory/Deploy-TechCorpAd.ps1) | OUs, groups, users, `adm-`/`wadm-` accounts, memberships, delegation, PSO, machine quota | TC-DC01 | Yes – idempotent, `-WhatIf` |
| [active-directory/Deploy-TechCorpGpo.ps1](active-directory/Deploy-TechCorpGpo.ps1) | GPOs, links, security filtering, registry settings, LAPS preparation | TC-DC01 | Yes – idempotent, `-WhatIf` |
| [active-directory/Deploy-TechCorpFileShare.ps1](active-directory/Deploy-TechCorpFileShare.ps1) | Folders, NTFS ACLs, SMB shares with ABE, DFS namespace | TC-FS01 | Yes – idempotent, `-WhatIf` |
| [active-directory/Test-TechCorpAd.ps1](active-directory/Test-TechCorpAd.ps1) | Compares the live domain and file server with the plan; PASS/FAIL/SKIP + CSV evidence | TC-DC01 | No |

```powershell
./07-powershell/active-directory/Get-TechCorpAdPlan.ps1 -SelfTest
./07-powershell/active-directory/Get-TechCorpAdPlan.ps1 -Summary
.\Deploy-TechCorpAd.ps1 -WhatIf
.\Test-TechCorpAd.ps1 -FileServer TC-FS01 -OutputPath .\output\ad.csv
```

Not yet run against a live domain: the deploy and test scripts are checked by
PSScriptAnalyzer in CI; their first real run is part of the M5 lab.

### Endpoints and Microsoft 365 (Milestone 6)

| Script | Purpose | Runs on | Changes anything? |
|---|---|---|---|
| [endpoint/Install-TechCorpBaseline.ps1](endpoint/Install-TechCorpBaseline.ps1) | Installs the apps for the laptop's owner from `app-catalogue.csv` (winget, ODT, RSAT, WSL); `-ListOnly`; `-SelfTest` validates the catalogue (CI) | Laptop | Yes – idempotent, `-WhatIf` |
| [endpoint/Test-TechCorpEndpoint.ps1](endpoint/Test-TechCorpEndpoint.ps1) | Build check: asset/hostname, edition, domain + hybrid join, PRT, TPM, Secure Boot, BitLocker, Defender, firewall, local admins, LAPS, GPOs, clock, apps | Laptop | No |
| [microsoft-365/Get-TechCorpM365Plan.ps1](microsoft-365/Get-TechCorpM365Plan.ps1) | M365 plan offline; `-SelfTest` validates admins, mailboxes, teams, sharing (CI); `-Summary` shows team membership | Anywhere | No |
| [microsoft-365/Deploy-TechCorpM365.ps1](microsoft-365/Deploy-TechCorpM365.ps1) | Usage location, group licensing, shared/room mailboxes, dynamic groups → Teams + channels, SharePoint sharing | Admin PC (Graph, EXO, Teams, SPO modules) | Yes – idempotent, `-WhatIf` |
| [microsoft-365/Test-TechCorpM365.ps1](microsoft-365/Test-TechCorpM365.ps1) | Compares the tenant with the plan; PASS/FAIL/SKIP + CSV | Admin PC | No |

Every M365 script takes `-LabTenant -TenantDomain <tenant>.onmicrosoft.com`
for the lab (the fictional domain cannot be verified).

## Still to come

| Script | Milestone |
|---|---|
| Licence report from the tenant (assigned licences via Graph, compared with the register) – needs the lab tenant | M7 lab |
| BitLocker / Defender / patch-level status report from Intune (Graph) – needs the lab tenant | M7 lab |
| Entra sign-in / audit log weekly export (SEC-CHG-001, task MT-W04 is manual until then); DC event forwarding | Lab tenant |
| First run of every M8 script against the lab domain, with the CSV/HTML evidence in `16-reports/` | M5 lab |
