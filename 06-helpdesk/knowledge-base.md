# Helpdesk Knowledge Base

| Field | Value |
|---|---|
| Document ID | HD-REF-001 |
| Owner | IT Specialist |
| Status | Living document – 10 first-line articles (M11) |
| Last reviewed | 2026-12-07 |

First- and second-line procedures for the problems users report most. Every
article answers the same ten questions, so it can be followed under pressure:

what the employee reports · questions to ask · priority · what to check
first · commands · what the results mean · possible root causes · confirmed
solution · verification · when to escalate.

| ID | Article | Category | Typical priority | Practised in the lab |
|---|---|---|---|---|
| HW-001 | [Black monitor screen](hardware/kb-hw-001-black-monitor-screen.md) | Device | P3 | – |
| HW-002 | [Monitor shows "No Signal"](hardware/kb-hw-002-monitor-no-signal.md) | Device | P3 | – |
| WIN-001 | [Slow computer](windows/kb-win-001-slow-computer.md) | Device / Software | P3 | – |
| WIN-002 | [Windows Update failure](windows/kb-win-002-windows-update-failure.md) | Software | P3 (P2 past BR-16 deadline) | – |
| NET-001 | [No internet connection](networking/kb-net-001-no-internet.md) | Network | P3 → P1 by scope | ✅ EX-01, EX-06 – container lab ([report](../16-reports/network/lab-report.md)) |
| NET-002 | [DNS resolution failure](networking/kb-net-002-dns-resolution-failure.md) | Network | P3 / P2 | ✅ EX-03 – container lab |
| AD-001 | [Forgotten password / locked account](accounts/kb-ad-001-forgotten-password.md) | Account & access | P3 | – |
| M365-001 | [Outlook won't open](microsoft-365/kb-m365-001-outlook-wont-open.md) | E-mail & collaboration | P3 | – |
| PRN-001 | [Printer offline](printers/kb-prn-001-printer-offline.md) | Printing & scanning | P3 | – |
| SEC-001 | [Suspicious e-mail](security/kb-sec-001-suspicious-email.md) | Security | P3 / P2 | ✅ EX-09 – phishing triage script on sample phish-002 |

"Practised" means the diagnostic path was performed for real and the ticket
recorded in the [helpdesk exercise](../16-reports/helpdesk/exercise-report.md);
the other articles are written from the design and are practised when the
VirtualBox lab and the lab tenant exist.

## How an article is born

A ticket that is likely to come back gets an article (ticketing process
[§10](ticketing-process/ticketing-process.md#10-resolution-closure-and-knowledge)).
Start from an existing article, keep the ten sections, and link the article
from the ticket's resolution. Problems found in the lab rather than reported
by a user are written up as [scenarios](../14-scenarios/scenario-index.md)
instead.

## Backlog (next articles, from the 100 support scenarios)

| Area | Next articles |
|---|---|
| Hardware | Laptop will not charge · Dock USB devices not working · Headset not recognised in Teams |
| Windows | Mapped drive missing (GPO) · BitLocker recovery prompt ([SC-HW-001](../14-scenarios/hardware/sc-hw-001-bitlocker-recovery-after-bios-update.md)) · Profile/temporary profile |
| Network | Wi-Fi drops in a meeting room · VPN connects but no S: drive |
| Accounts | New starter cannot sign in on day 1 · Access to a department share |
| Microsoft 365 | Teams camera/mic in a meeting room · OneDrive sync stuck · Shared mailbox missing ([SC-M365-005](../14-scenarios/microsoft-365/sc-m365-005-shared-mailbox-not-in-outlook.md)) |
| Printers | Scan to e-mail not arriving ([SC-M365-002](../14-scenarios/microsoft-365/sc-m365-002-scans-not-arriving.md)) · Card release not printing |
| Security | Lost or stolen laptop ([PB-05](../08-cybersecurity/incident-response/playbooks/pb-05-lost-device.md)) · MFA prompts the user did not start |
