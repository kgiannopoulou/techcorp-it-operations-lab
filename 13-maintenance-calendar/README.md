# 13 – Maintenance Calendar

**Status:** ✅ Milestone 12 – 24 recurring tasks scheduled for 2027, generated and CI-checked

| Field | Value |
|---|---|
| Document ID | OPS-PRC-001 |
| Owner | IT Specialist (quarterly access review and yearly policy tasks: Operations Manager) |
| Last reviewed | 2026-12-07 |
| Source data | [maintenance-tasks.csv](maintenance-tasks.csv) |
| Generated | [calendar-2027.md](calendar-2027.md) by [Get-TechCorpMaintenanceCalendar.ps1](../07-powershell/maintenance/Get-TechCorpMaintenanceCalendar.ps1) |

Recurring IT work, written down so that nothing depends on one person's
memory – and so a stand-in can run the IT department for two weeks.

## 1. How the calendar is built

Each task has a **When** rule; the script turns the rules into dates and
moves anything on a weekend or a Greek public holiday (the same
[holiday list](../06-helpdesk/ticketing-system/config/public-holidays.csv)
the helpdesk SLA calendar uses) to the next business day:

| Rule | Meaning | Example |
|---|---|---|
| *(empty)*, Daily | Every business day | MT-D01 daily check |
| `Mon` … `Fri`, Weekly | That weekday | MT-W02 Monday backup review |
| `PatchTuesday+2` | Thursday after Microsoft's second-Tuesday release – the pilot ring has had two days | MT-M01 server patching |
| `FirstBusinessDay` / `5` | First business day / the 5th of the month | MT-M02 stale accounts, MT-M05 monthly report |
| `M1-15` | Quarterly: month 1, 2 or 3 of each quarter, day | MT-Q01 restore test (15 Jan, Apr, Jul, Oct) |
| `MM-DD` | Yearly date | MT-Y01 next year's holidays (15 Nov) |

The script also checks the plan: every task occurs as often as its
frequency says, the holiday list covers the year (an empty year FAILs –
[SC-OPS-003](../14-scenarios/operations/sc-ops-003-no-holidays-for-next-year.md)),
and no week has more than 16 hours of planned maintenance (40 % of one
person; 2027's busiest week has 10.2 h).

```powershell
./07-powershell/maintenance/Get-TechCorpMaintenanceCalendar.ps1 -Year 2027 -MarkdownPath ./13-maintenance-calendar/calendar-2027.md -Summary
```

## 2. The tasks

### Daily (≈ 45 min, before 09:30)

| Id | Task | How |
|---|---|---|
| MT-D01 | Servers and last night's backups | `Invoke-TechCorpDailyCheck.ps1` + `Test-TechCorpBackup.ps1` – any FAIL becomes a ticket |
| MT-D02 | Helpdesk queue: unassigned, about to breach | Zammad overviews |
| MT-D03 | Security: Defender incidents, security event report | Defender portal + `Get-TechCorpSecurityEventReport.ps1` |
| MT-D04 | Non-compliant devices (CA005 will block them) | Intune compliance report |

### Weekly

| Id | Day | Task |
|---|---|---|
| MT-W01 | Mon | Monitoring tickets of the week – flapping checks, duplicates |
| MT-W02 | Mon | Sunday's full backup check (`Test-TechCorpBackup.ps1 -Full`): offsite copy, restore points |
| MT-W03 | Wed | Windows update ring progress, failed updates |
| MT-W04 | Fri | Export Entra sign-in and audit logs (kept 1 year, BR-18) |

### Monthly

| Id | When | Task |
|---|---|---|
| MT-M01 | Patch Tuesday + 2, evening | Patch servers: TC-DC01, then TC-DC02 (never both), then the others; change record |
| MT-M02 | First business day | Stale accounts and computers (BR-10) |
| MT-M03 | First business day | [Licence report](../16-reports/assets/licence-report.md) – purchased vs needed, renewals (BR-27) |
| MT-M04 | First business day | Inventory: warranties ending, spare laptops (BR-28) |
| MT-M05 | 5th | Monthly IT operations report to the Operations Manager (BR-32) |

### Quarterly

| Id | When | Task |
|---|---|---|
| MT-Q01 | 15th, month 1 | Restore test by rotation: file / VM / Microsoft 365 (BR-24) |
| MT-Q02 | 20th, month 1 | Privileged access review incl. Conditional Access exception groups (Operations Manager signs) |
| MT-Q03 | 20th, month 1 | Break-glass sign-in test – the alert must arrive |
| MT-Q04 | 10th, month 2 | Firmware: firewall, switch, APs, NAS, UPS, laptop BIOS (suspend BitLocker for one reboot only) |
| MT-Q05 | 10th, month 2 | UPS self-test and VM shutdown test (BR-23) |

### Yearly

| Id | When | Task |
|---|---|---|
| MT-Y03 | 15 Jan | Policy review, Acceptable Use Policy re-acknowledgement (BR-29) |
| MT-Y06 | 20 Jan | Licence true-up before the Microsoft 365 renewal |
| MT-Y04 | 10 Mar | Phishing awareness training and simulation (BR-17) |
| MT-Y05 | 15 Sep | Refresh and warranty plan for next year's budget (BR-31) |
| MT-Y02 | 15 Oct | Disaster recovery tabletop (BR-22) |
| MT-Y01 | 15 Nov | Next year's public holidays into the SLA calendar |

## 3. Change windows

| Change | Window | Who is told |
|---|---|---|
| Server patching, firmware | Thursday after Patch Tuesday, 18:00–21:00 | All staff, the day before (Teams *General*) |
| Network / firewall | Saturday 09:00–13:00 | All staff, 3 days before |
| Laptops | Update rings – users restart within the deadline | Nobody (automatic) |
| Emergency (exploited vulnerability, P1 fix) | Any time, Operations Manager approves by phone | All staff, as soon as possible |

## 4. Evidence

Every task names its evidence in the CSV (report folder, change record,
signed review). The monthly report (MT-M05) lists which tasks ran – a task
without evidence did not happen.
