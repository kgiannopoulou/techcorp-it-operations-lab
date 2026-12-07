# Scenario Index

| Field | Value |
|---|---|
| Document ID | SC-REF-001 |
| Owner | IT Specialist |
| Status | Living document |
| Last reviewed | 2026-12-07 |

Every practical problem in the lab, by area. **Status** is honest: *Designed*
means the scenario and its expected investigation are written; *Solved* means
I actually performed it in the lab and attached evidence.

| ID | Title | Difficulty | Phase | Status |
|---|---|---|---|---|
| [SC-NET-001](networking/sc-net-001-staff-pc-no-ip.md) | Nobody in the open plan can get on the network after a switch change | ⭐⭐ | 1 – Network | Solved – container lab (emulated) |
| [SC-NET-002](networking/sc-net-002-native-vlan-mismatch.md) | Switch log full of native VLAN mismatch messages | ⭐⭐ | 1 – Network | Designed |
| [SC-NET-003](networking/sc-net-003-guest-reaches-internal.md) | A visitor's laptop can open the internal file server | ⭐⭐⭐ | 1 – Network | Solved – container lab (emulated) |
| [SC-NET-004](networking/sc-net-004-internet-by-ip-not-by-name.md) | Teams call keeps working but no website opens | ⭐ | 1 – Network | Solved – container lab (emulated) |
| [SC-NET-005](networking/sc-net-005-desk-port-err-disabled.md) | Desk port dead after a user brought in a mini switch | ⭐ | 1 – Network | Designed |
| [SC-NET-006](networking/sc-net-006-guest-dhcp-pool-exhausted.md) | Visitors' phones get no Wi-Fi address | ⭐⭐ | 1 – Network | Solved – container lab (emulated) |
| [SC-NET-007](networking/sc-net-007-file-server-alias-typo.md) | Nobody can open the S: drive and scans fail | ⭐ | 1 – Network | Solved – container lab (emulated) |
| [SC-NET-008](networking/sc-net-008-internet-down-nat.md) | "The internet is down" for the whole office | ⭐⭐ | 1 – Network | Solved – container lab (emulated) |
| [SC-WIN-001](windows/sc-win-001-domain-join-fails-dns.md) | New laptop cannot join the domain | ⭐ | 2 – Windows Server | Designed |
| [SC-WIN-002](windows/sc-win-002-gpo-security-filtering.md) | Finance can write to USB sticks again | ⭐⭐⭐ | 3 – Group Policy | Designed |
| [SC-WIN-003](windows/sc-win-003-user-gpo-linked-to-computers.md) | Nobody gets the new Managers drive | ⭐⭐ | 3 – Group Policy | Designed |
| [SC-ACC-001](accounts/sc-acc-001-repeated-lockout.md) | Account locked out every morning | ⭐⭐ | 3 – Accounts | Designed |
| [SC-ACC-002](accounts/sc-acc-002-new-group-member-access-denied.md) | Added to Finance – still "Access denied" | ⭐ | 3 – Accounts | Designed |
| [SC-ACC-003](accounts/sc-acc-003-payroll-inputs-traverse.md) | Payroll officer cannot "find" the payroll inputs | ⭐⭐ | 3 – Permissions | Designed |
| [SC-ACC-004](accounts/sc-acc-004-deleted-user-recycle-bin.md) | The wrong Ackerman was deleted | ⭐⭐ | 3 – Accounts | Designed |
| [SC-WIN-004](windows/sc-win-004-not-hybrid-joined.md) | Developers get Microsoft 365 sign-in prompts all day | ⭐⭐⭐ | 4 – Endpoints | Designed |
| [SC-HW-001](hardware/sc-hw-001-bitlocker-recovery-after-bios-update.md) | Laptop asks for a 48-digit key after an update | ⭐⭐ | 4 – Endpoints | Designed |
| [SC-HW-002](hardware/sc-hw-002-dock-one-monitor.md) | Only one of the two monitors works at desk 11 | ⭐ | 4 – Endpoints | Designed |
| [SC-M365-001](microsoft-365/sc-m365-001-licence-usage-location.md) | New starter has no mailbox on day 1 | ⭐⭐ | 5 – Microsoft 365 | Designed |
| [SC-M365-002](microsoft-365/sc-m365-002-scans-not-arriving.md) | Scans from the printer never arrive | ⭐⭐ | 5 – Microsoft 365 | Designed |
| [SC-M365-003](microsoft-365/sc-m365-003-leaver-mailbox-deleted.md) | A leaver's mailbox disappeared overnight | ⭐⭐⭐ | 5 – Microsoft 365 | Designed |
| [SC-M365-004](microsoft-365/sc-m365-004-dynamic-team-membership.md) | New marketing hire is not in the Sales & Marketing team | ⭐⭐ | 5 – Microsoft 365 | Designed |
| [SC-M365-005](microsoft-365/sc-m365-005-shared-mailbox-not-in-outlook.md) | support@ does not show up in Outlook | ⭐ | 5 – Microsoft 365 | Designed |
| [SC-M365-006](microsoft-365/sc-m365-006-locked-out-by-conditional-access.md) | Nobody can open Outlook after a new Conditional Access policy | ⭐⭐⭐ | 6 – Intune, MFA, CA (M7) | Designed |
| [SC-M365-007](microsoft-365/sc-m365-007-mfa-prompt-not-started.md) | "I got an MFA request I didn't start" | ⭐⭐ | 6 – Intune, MFA, CA (M7) | Designed |
| [SC-M365-008](microsoft-365/sc-m365-008-laptop-noncompliant-after-bios-update.md) | Teams works on the phone but not on the laptop | ⭐⭐ | 6 – Intune, MFA, CA (M7) | Designed |
| [SC-M365-009](microsoft-365/sc-m365-009-blocked-on-client-trip.md) | Account executive blocked at a client in New York | ⭐ | 6 – Intune, MFA, CA (M7) | Simulated (what-if model) |
| [SC-INF-001](infrastructure/sc-inf-001-kerberos-clock-skew.md) | "The time difference between the client and server is too large" | ⭐⭐ | 2 – Windows Server | Designed |
| [SC-PS-001](automation/sc-ps-001-scheduled-task-0x1.md) | The daily-check e-mail stopped arriving after the scripts were updated | ⭐⭐ | 7 – PowerShell (M8) | Designed |
| [SC-PS-002](automation/sc-ps-002-new-starter-gets-number-2.md) | The new developer's e-mail address is "connie.springer2" | ⭐ | 7 – PowerShell (M8) | Designed |
| [SC-PS-003](automation/sc-ps-003-leaver-script-stopped.md) | The leaver script stopped half way – is she offboarded or not? | ⭐⭐ | 7 – PowerShell (M8) | Designed |
| [SC-PS-004](automation/sc-ps-004-stale-report-lists-active-staff.md) | The stale-account report says half the office hasn't logged on for seven weeks | ⭐⭐⭐ | 7 – PowerShell (M8) | Designed |
| [SC-PS-005](automation/sc-ps-005-cleanup-task-fails.md) | The weekly clean-up job "fails" every Sunday | ⭐⭐ | 7 – PowerShell (M8) | Designed |
| [SC-SEC-001](security/sc-sec-001-password-expiry-phish.md) | "I clicked the password link – and now my colleagues got an invoice from me" | ⭐⭐ | 9 – Cybersecurity (M9) | Designed |
| [SC-SEC-002](security/sc-sec-002-password-spray-from-staff-vlan.md) | The morning report says "PasswordSpray" from inside the office | ⭐⭐ | 9 – Cybersecurity (M9) | Designed |
| [SC-SEC-003](security/sc-sec-003-asr-blocks-finance-macro.md) | "Excel says my month-end workbook was blocked by the organisation" | ⭐⭐ | 9 – Cybersecurity (M9) | Designed |
| [SC-SEC-004](security/sc-sec-004-laptop-lost-on-metro.md) | A laptop was stolen on the metro – do we have to tell the authority? | ⭐⭐ | 9 – Cybersecurity (M9) | Designed |
| [SC-SEC-005](security/sc-sec-005-sales-files-locked.md) | Every file in the Sales folder ends in ".locked" | ⭐⭐⭐ | 9 – Cybersecurity (M9) | Designed |
| [SC-SEC-006](security/sc-sec-006-domain-admins-saturday.md) | Saturday 02:13 – a salesperson became Domain Admin | ⭐⭐⭐ | 9 – Cybersecurity (M9) | Designed |
| [SC-BCK-001](backup/sc-bck-001-budget-saved-over.md) | "I saved over the 2027 budget – the totals are gone" | ⭐ | 10 – Backup & recovery (M10) | Designed |
| [SC-BCK-002](backup/sc-bck-002-green-backup-empty-restore.md) | The backup has been green for six weeks – and the restore is empty | ⭐⭐ | 10 – Backup & recovery (M10) | Designed |
| [SC-BCK-003](backup/sc-bck-003-dc01-will-not-boot.md) | TC-DC01 does not boot after patch night – "just restore last night's backup?" | ⭐⭐⭐ | 10 – Backup & recovery (M10) | Designed |
| [SC-BCK-004](backup/sc-bck-004-offsite-copy-failing.md) | The offsite copy has not run for nine days and nobody noticed | ⭐⭐ | 10 – Backup & recovery (M10) | Designed |
| [SC-BCK-005](backup/sc-bck-005-backups-encrypted-too.md) | Ransomware – and the backup share is encrypted too | ⭐⭐⭐ | 10 – Backup & recovery (M10) | Designed |
| [SC-BCK-006](backup/sc-bck-006-teams-files-gone-100-days.md) | "The client mock-ups in our Team channel are gone – we last used them in August" | ⭐⭐ | 10 – Backup & recovery (M10) | Designed |
| [SC-HD-001](helpdesk/sc-hd-001-outage-fourteen-tickets.md) | Fourteen tickets for one outage | ⭐⭐ | 8 – Helpdesk (M11) | Designed |
| [SC-HD-002](helpdesk/sc-hd-002-sla-report-sixty-percent.md) | "Only 60 % within SLA – but I fixed everything the same day" | ⭐⭐ | 8 – Helpdesk (M11) | Designed |
| [SC-HD-003](helpdesk/sc-hd-003-urgent-password-reset-call.md) | "This is Dot – reset my password, I'm at the bank" | ⭐⭐ | 8 – Helpdesk (M11) | Designed |
| [SC-HD-004](helpdesk/sc-hd-004-sla-due-on-a-holiday.md) | The SLA clock ran on a public holiday | ⭐⭐ | 8 – Helpdesk (M11) | Designed |
| [SC-HD-005](helpdesk/sc-hd-005-manager-wants-p1.md) | "My ticket is a P1 – I'm a manager" | ⭐ | 8 – Helpdesk (M11) | Designed |
| [SC-OPS-001](operations/sc-ops-001-monitor-silent-when-host-died.md) | The monitor said nothing when the server died | ⭐⭐ | 9 – Operations (M12) | Designed |
| [SC-OPS-002](operations/sc-ops-002-forty-alert-tickets-overnight.md) | Forty alert tickets overnight for one printer | ⭐⭐ | 9 – Operations (M12) | Designed |
| [SC-OPS-003](operations/sc-ops-003-no-holidays-for-next-year.md) | SLA clocks ran over Epiphany | ⭐ | 9 – Operations (M12) | Simulated – script |
| [SC-OPS-004](operations/sc-ops-004-new-starter-no-licence-left.md) | New starter – "no licences available" | ⭐ | 9 – Operations (M12) | Simulated – script |
| [SC-OPS-005](operations/sc-ops-005-laptop-dies-out-of-warranty.md) | Laptop dead – is it still under warranty? | ⭐ | 9 – Operations (M12) | Designed |
| [SC-CAP-001](capstone/first-year-at-techcorp.md) | Capstone: first year at TechCorp in one scenario week | ⭐⭐⭐ | 12 – Capstone (M13) | Designed – 3 of 14 events already performed |

## Counts

| Area | Designed | Solved |
|---|---:|---:|
| Networking | 8 | 6 |
| Hardware | 2 | 0 |
| Windows | 4 | 0 |
| Accounts | 4 | 0 |
| Microsoft 365 | 9 | 0 |
| Security | 6 | 0 |
| Infrastructure | 1 | 0 |
| Automation | 5 | 0 |
| Backup & recovery | 6 | 0 |
| Helpdesk | 5 | 0 |
| Operations | 5 | 0 |
| Capstone | 1 | 0 |
