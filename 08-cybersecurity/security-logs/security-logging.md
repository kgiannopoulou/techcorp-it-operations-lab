# Security Logging: Sources, Audit Policy and Retention

| Field | Value |
|---|---|
| Document ID | SEC-REF-004 |
| Owner | IT Specialist |
| Status | Draft – becomes Approved after the lab audit policy is verified with `auditpol` |
| Last reviewed | 2026-11-30 |
| Related requirements | BR-18 (admin and sign-in activity logged, retained ≥ 90 days), BR-26 |

## 1. Log sources

| Source | What it answers | Where | Kept | Meets BR-18? |
|---|---|---|---|---|
| DC Security logs (TC-DC01/02) | Who signed in, failed, was locked out, changed a group, created an account | Event Viewer → Security; `Get-TechCorpSecurityEventReport.ps1` | 1 GB each ≈ 60–90 days at 20 users (measure in the lab) | Yes, with the monthly archive (§4) |
| Member Security logs (TC-FS01, laptops) | Local logons, process creation (4688 with command line), service installs | Security log, 512 MB | ≈ 30 days on a laptop | Locally no – Defender keeps device timelines 180 days |
| PowerShell Operational | Script block logging (4104) | `Microsoft-Windows-PowerShell/Operational`, 256 MB | ≈ 30 days | Collected on incident |
| System logs | New services (7045), log cleared (104) | System | Default size | Read by the daily review |
| Defender for Business | Alerts, incidents, device timeline | security.microsoft.com | 180 days | Yes |
| Entra ID sign-in + audit logs | Cloud sign-ins (IP, app, MFA result), role and user changes | Entra admin center | **30 days** (Entra ID P1) | **No → SEC-CHG-001** |
| Microsoft 365 unified audit log | Mailbox and SharePoint activity, admin actions | Purview → Audit | 180 days (Audit Standard) | Yes |
| Firewall (pfSense) | Blocked/allowed connections, VPN logons | Status → System Logs; remote syslog to TC-FS01 | 30 days on TC-FS01 (M12) | Partly – VPN logons also reach the DC as Kerberos events |

## 2. Audit policy on member computers

GPO **`C-AllComputers-Audit`** (M9, linked to `TechCorp/Computers`) –
*Advanced Audit Policy Configuration*. Domain controllers keep
`C-DomainControllers-Audit` (gpo-procedures.md §4).

| Category | Subcategory | Audit | Gives |
|---|---|---|---|
| Logon/Logoff | Logon | Success, Failure | 4624, 4625 |
| Logon/Logoff | Account Lockout | Failure | 4625 (`0xC0000234`) |
| Logon/Logoff | Special Logon | Success | 4672 (admin logons) |
| Account Management | Security Group Management | Success | 4732 (local Administrators changed) |
| Account Management | User Account Management | Success, Failure | 4720, 4724 (local accounts) |
| Detailed Tracking | Process Creation | Success | 4688 (+ command line, HB-10) |
| Object Access | Other Object Access Events | Success | 4698 scheduled task created |
| Policy Change | Audit Policy Change | Success | 4719 |
| System | Security System Extension | Success | 4697 service installed |

Plus *Event Log*: Security 512 MB (524288 KB), *Retain: overwrite as needed*;
*PowerShell Operational* 256 MB via `wevtutil sl Microsoft-Windows-PowerShell/Operational /ms:268435456`
in the laptop build. Check on a computer: `auditpol /get /category:*`.

## 3. What is deliberately not logged

File access auditing (4663) on the department shares: at 20 users it would
fill the log with noise and nobody would read it. File activity questions
are answered by shadow-copy comparison, FSRM and (for OneDrive/SharePoint)
the unified audit log. Revisit if a client contract demands it.

## 4. Retention (SEC-CHG-001)

| Log | Action | When |
|---|---|---|
| Entra sign-in + audit logs | Export with Graph (`Get-MgAuditLogSignIn`, `Get-MgAuditLogDirectoryAudit`, last 8 days) to `\\TC-FS01\IT$\Logs\Entra\<yyyy-MM-dd>.csv` | Weekly, Monday (overlap avoids gaps) – script planned for M12 monitoring |
| DC Security logs | `wevtutil epl Security \\TC-FS01\IT$\Logs\DC\<dc>-<yyyy-MM>.evtx` | Monthly, first working day |
| All archives | Kept 13 months, then deleted by `Remove-TechCorpOldFile.ps1 -OlderThanDays 400` | – |

The `IT$` share is readable by IT only; archives are evidence and are never
edited. Log files (`*.evtx`) are never committed to this repository.

## 5. Review

The daily, weekly and monthly reviews are in [log-review.md](log-review.md).
