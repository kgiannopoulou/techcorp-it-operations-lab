# 08 – Cybersecurity

**Status:** 🟡 Milestone 9 – controls, procedures, playbooks and scripts done (CI-tested on synthetic samples) · lab evidence pending

Protecting TechCorp with what a 20-person company actually has: Microsoft 365
Business Premium (Defender for Business, Defender for Office 365 Plan 1,
Entra ID P1), Group Policy, a firewall – and one IT person (BR-32). This
milestone practises three things: **security controls**, **phishing
investigation** and **incident response**.

## What is here

| Folder / file | Contents |
|---|---|
| [security-controls.csv](security-controls.csv) | **Control register** – 26 controls (SEC-01 … SEC-26), each traced to a business requirement and a CIS Controls v8 control, with how it is verified. CI checks every requirement and verification link |
| [endpoint-protection/](endpoint-protection/) | Defender for Business onboarding, antivirus settings, [16 ASR rules](endpoint-protection/asr-rules.csv) rolled out audit → block |
| [hardening/](hardening/) | Windows hardening guide and the [26-check baseline](hardening/hardening-baseline.csv) that `Test-TechCorpHardening.ps1` verifies |
| [access-control/](access-control/) | Least privilege, admin tiers, the [approved privileged members](access-control/privileged-access.csv) and the quarterly access review |
| [phishing/](phishing/) | Reporting and triage procedure, **worked investigation of four sample messages**, awareness training |
| [incident-response/](incident-response/) | IR plan (roles, severities, GDPR 72 h), **5 playbooks**, tabletop exercises |
| [security-logs/](security-logs/) | Which logs, audit policy, retention (BR-18), daily review procedure, event ID reference, sample week of events |

Scripts (in [07-powershell/security](../07-powershell/security/)):

| Script | Practises | Changes anything? |
|---|---|---|
| `Get-TechCorpPhishingReport.ps1` | Phishing investigation: headers, SPF/DKIM/DMARC, lookalikes, links, attachments → verdict + IOCs | No |
| `Get-TechCorpSecurityEventReport.ps1` | Log review: 16 detection rules (spray, brute force, privileged groups, cleared logs, tiering, Defender) | No |
| `Test-TechCorpHardening.ps1` | Security controls: baseline + ASR verified on a computer | No |
| `Get-TechCorpPrivilegedAccessReport.ps1` | Security controls: privileged AD groups and Entra roles vs the approved list | No |
| `Invoke-TechCorpAccountContainment.ps1` | Incident response: compromised account contained, evidence first | Yes – `-WhatIf` |

## How the controls fit together

```mermaid
flowchart LR
    P[Prevent<br/>MFA · LAPS · tiers · ASR · hardening<br/>mail filtering · segmentation] --> D[Detect<br/>Defender alerts · reported phishing<br/>daily event review · access review]
    D --> R[Respond<br/>IR plan · playbooks PB-01..05<br/>containment script]
    R --> L[Learn<br/>post-incident review · scenario<br/>lessons learned · change record]
    L --> P
```

## What is real and what is not

- The **scripts and their rules are real** and tested: 158 new Pester tests
  (406 in total, green on Linux and on Windows PowerShell 5.1 and 7) run them on synthetic training data – four `.eml` samples and one week of
  security events, all using reserved `.example` domains and documentation IP
  ranges (RFC 5737). No real person's data, no live malware (the only
  "malware" is the EICAR test string, named but not included).
- **Nothing has been run against the lab domain or tenant yet** – that needs
  the M5/M6 lab. The six scenarios in
  [14-scenarios/security](../14-scenarios/security/) are *Designed*, and the
  tabletop exercises are planned, not held.

## Design changes in Milestone 9

| ID | Change | Why |
|---|---|---|
| SEC-CHG-001 | Entra ID sign-in and audit logs are exported weekly to `\\TC-FS01\IT$\Logs\Entra` (CSV, 13 months) | Entra ID P1 keeps sign-in logs for only 30 days – BR-18 asks for 90 |
| SEC-CHG-002 | `adm-eren.yeager@…` gets **Security Administrator** (cloud-admins.csv); Purview role group *TC-Phishing-Response* (Compliance Search + Search And Purge) | Defender incidents, user-reported messages and purging a phishing mail need it; Global Administrator stays break-glass only |
| SEC-CHG-003 | **Enterprise Admins and Schema Admins are emptied** after the forest is built; `adm-` is added for a forest-wide change only, with a change record | Standing membership of the two most powerful groups is not needed for daily work |
| SEC-CHG-004 | Phishing **simulations run in the lab with GoPhish**, not Defender Attack simulation training | Attack simulation training needs Defender for Office 365 Plan 2; Business Premium has Plan 1 |
| SEC-CHG-005 | New shared mailbox **`phishing@`** receives Report-button submissions; new GPOs **C-AllComputers-Defender** and **C-AllComputers-Audit**; SMBv1/WDigest/LSA protection/PowerShell logging added to the security baseline | Gives the triage procedure, the hardening baseline and the log review something to verify |

Scenarios: [14-scenarios/security](../14-scenarios/security/) (SC-SEC-001 … 006) ·
Lessons: [m9-cybersecurity.md](../15-documentation/lessons-learned/m9-cybersecurity.md)
