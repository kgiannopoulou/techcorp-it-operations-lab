# CV Entry – How to Describe This Project

| Field | Value |
|---|---|
| Document ID | DOC-REF-005 |
| Owner | IT Specialist |
| Last reviewed | 2026-12-07 |

Wording for a CV, LinkedIn or a cover letter that matches what the
repository can prove. Keep *designed*, *emulated* and *simulated* where they
apply – an interviewer who opens the repository will check.

## Short version (CV project line)

**TechCorp IT Operations Lab** – self-directed IT operations project
(github.com/kgiannopoulou/techcorp-it-operations-lab)

- Designed the complete IT environment and operations manual for a
  fictional 20-person company: network (7 VLANs), Active Directory,
  Microsoft 365 / Intune / Conditional Access, security, backup, helpdesk,
  monitoring and policies – 33 business requirements traced to evidence.
- Built the network design as an emulated lab (Linux bridges, nftables,
  dnsmasq) and solved 6 injected faults (DHCP, DNS, VLAN, NAT); 79 checks
  re-run in CI.
- Ran a Zammad helpdesk in Docker, configured entirely by PowerShell from
  CSVs; worked 10 tickets through an SLA process (10/10 within SLA) and
  connected an availability monitor that opens and closes tickets.
- Wrote 30+ PowerShell scripts and 6 modules (joiner/leaver, reports,
  security triage, backup/restore drill, monitoring) with 776 Pester tests
  in GitHub Actions on Windows PowerShell 5.1 and PowerShell 7.

## Interview talking points

| Question | Answer from the project |
|---|---|
| "Tell me about a problem you solved." | SC-NET-008 – internet down: NAT rule lost; found with a layered test (gateway → IP → DNS → NAT), then the monitor and major-incident process so it is a ticket before users call |
| "How do you make sure backups work?" | Restore drill with six failure simulations and hash-verified restores; a "green" backup is not evidence |
| "How would you handle a leaver?" | Same-day script in a safe order: record groups first, revoke sessions, mailbox to shared, disable, remove groups, move – `-WhatIf` first |
| "What did you get wrong?" | `ForEach-Object Name` silently returns nothing under `-WhatIf` – found by testing, fixed everywhere and enforced by a test |

## What not to claim

- Production experience with Active Directory, Intune or Microsoft 365
  administration – the designs are not yet deployed to a lab domain or tenant.
- Cisco or pfSense configuration experience – the configs are written, the
  lab ran on Linux equivalents.
