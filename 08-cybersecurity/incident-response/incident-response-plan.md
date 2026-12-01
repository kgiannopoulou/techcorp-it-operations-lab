# Incident Response Plan

| Field | Value |
|---|---|
| Document ID | SEC-REF-003 |
| Owner | IT Specialist · approved by the Operations Manager |
| Status | Draft – approved after the first tabletop exercise |
| Last reviewed | 2026-11-30 |
| Related requirements | BR-10, BR-17, BR-19, BR-20, BR-26 |
| Based on | NIST SP 800-61 incident handling lifecycle, sized for a 20-person company |

## 1. What counts as a security incident

Any event that threatens the confidentiality, integrity or availability of
TechCorp's data or systems, for example: a user typed their password into a
phishing page; Defender found malware; a laptop was lost; files on the
server were encrypted or renamed; someone was added to Domain Admins without
a change record; client data was sent to the wrong person.

**When in doubt, treat it as an incident.** Downgrading costs nothing;
starting late costs a lot.

## 2. Roles

TechCorp has one IT person, so the roles are deliberately few and every one
has a deputy.

| Role | Person | Deputy | Does |
|---|---|---|---|
| **Incident lead** | Eren Yeager (IT Specialist) | Hange Zoe – with the external IT partner on the phone | Runs the response, keeps the timeline, decides technical actions |
| **Decision maker** | Hange Zoe (Operations Manager) | Erwin Smith | Business decisions: shut down a service, pay overtime, call the partner, notify clients |
| **Executive** | Erwin Smith (CEO) | Hange Zoe | Authorises regulator / client / police notification, talks to clients |
| **HR / people** | Historia Reiss (HR Manager) | Sasha Blouse | Staff-related incidents, insider cases, personal data of employees |
| **Finance** | Dot Pixis (Finance Manager) | Nile Dok | Payment fraud: bank recall within hours, insurance |
| **External** | IT partner (retainer, M12), Microsoft support, cyber-insurance hotline, DPO service | – | Forensics, extra hands, legal advice |

Contact details (mobile numbers, partner contract number, insurance policy
number) are on the printed **incident card** in the office safe and in the
password manager – not in this repository.

## 3. Severity

| Severity | Definition | Examples | Response | Ticket priority |
|---|---|---|---|---|
| **SEV-1 Critical** | Business stopped or confirmed data breach | Ransomware on the file server; Domain Admin compromised; client data exfiltrated | Immediately, all hands, Decision maker + Executive informed within 30 min | P1 |
| **SEV-2 High** | One account or device compromised, spread possible | Credentials typed into phishing; malware not auto-remediated; suspicious privileged change | Within 1 hour, Decision maker informed | P1 |
| **SEV-3 Medium** | Contained threat, no data loss known | Malware blocked and remediated; lost laptop with BitLocker; password spray with no success | Same working day | P2 |
| **SEV-4 Low** | Attempt with no effect | Phishing reported, nobody clicked; ASR block on a legitimate file | Within 1 working day | P3 |

Severity can go up at any time; it goes down only when the incident lead can
say why.

## 4. Lifecycle

```mermaid
flowchart LR
    A[Prepare] --> B[Detect & analyse]
    B --> C[Contain]
    C --> D[Eradicate]
    D --> E[Recover]
    E --> F[Post-incident review]
    F -.-> A
    C -.->|new evidence| B
```

| Phase | TechCorp specifics |
|---|---|
| **Prepare** | This plan, the playbooks, the incident card, break-glass accounts tested, backups with an immutable offsite copy (M10, [backup strategy](../../09-backup-disaster-recovery/backup-strategy/backup-strategy.md)), logging (security-logging.md), tabletop exercises yearly |
| **Detect & analyse** | Sources: user calls, `phishing@`, Defender alerts (e-mail to `it@`), daily event review, access review. Open an incident record **at once**: time, who reported, what is known |
| **Contain** | Short-term first (isolate the device in Defender, revoke sessions, disable the account), evidence before cleanup where it does not cost time |
| **Eradicate** | Remove the cause: malware, attacker's inbox rules / MFA methods / app consents, the vulnerability |
| **Recover** | Restore from known-good backups, rebuild rather than clean a compromised laptop, re-enable with the user present, watch for 7 days |
| **Post-incident** | Within 5 working days: report from the [report template](../../15-documentation/templates/report-template.md) in `16-reports/incidents/`, a scenario in `14-scenarios/security/`, actions with owners and dates |

## 5. Evidence

- Write the **timeline** as you go (UTC+2 local time, what was seen, what was done, by whom) – in the incident record, not from memory afterwards.
- Export before you change: Defender *Collect investigation package*, sign-in logs, inbox rules (`Invoke-TechCorpAccountContainment.ps1` does this), event logs (`wevtutil epl Security C:\IR\<host>-Security.evtx`).
- A laptop suspected of malware is **isolated, not switched off** (memory and network connections are evidence) – unless it is actively encrypting shared files: then pull the network cable.
- Evidence goes to `\\TC-FS01\IT$\Incidents\<INC-id>\` (IT only), hashes recorded with `Get-FileHash`; `.evtx` and `.pcap` files are never committed to Git (`.gitignore`).

## 6. Communication

| Audience | Who tells them | How | When |
|---|---|---|---|
| Staff | Incident lead | Teams post or in person; **phone / Signal group if e-mail or Teams may be compromised** | When they need to act (don't click, reboot, change password) |
| Management | Incident lead → Decision maker | Phone | SEV-1/2 at once, SEV-3 same day |
| Clients | Executive | Phone + written follow-up | Only when their data or service is affected – wording agreed with the DPO service |
| Regulator, police | Executive | §7 | §7 |

Never discuss an ongoing incident in a channel the attacker may be reading.

## 7. Legal and regulatory (GDPR)

TechCorp is the controller for employee and client contact data and a
processor for some client data (contracts).

| Duty | Rule | TechCorp action |
|---|---|---|
| Record every personal-data breach | GDPR Art. 33(5) | Entry in the **breach register** (`\\TC-FS01\IT$\Incidents\breach-register.xlsx`) – even when nobody is notified |
| Notify the supervisory authority | GDPR Art. 33 – without undue delay and where feasible **within 72 hours** of becoming aware, unless the breach is unlikely to result in a risk | Executive notifies the **Hellenic Data Protection Authority** (online form) after advice from the DPO service; the 72 hours start when the incident lead is reasonably certain personal data was affected |
| Inform affected people | GDPR Art. 34 – when the risk is **high**; not needed if the data was protected (e.g. encrypted with the key safe) | Letter / e-mail agreed with the DPO service |
| Processor duty | GDPR Art. 33(2) | Client data we process: tell the client (controller) without undue delay |
| Payment fraud | Bank's fraud procedure | Finance calls the bank **at once** – a recall works only in the first hours; police report for the insurance |

NIS2: with 20 employees TechCorp is below the size threshold for essential
or important entities – re-check if headcount passes 50 or a client contract
requires it.

## 8. Playbooks

| ID | Trigger | Default severity |
|---|---|---|
| [PB-01](playbooks/pb-01-phishing-reported.md) | Phishing reported or detected | SEV-4 → SEV-2 if someone clicked and typed |
| [PB-02](playbooks/pb-02-compromised-account.md) | Account compromised (credentials typed, impossible travel, attacker inbox rule) | SEV-2 |
| [PB-03](playbooks/pb-03-malware-detected.md) | Defender malware alert / user opened a malicious file | SEV-3 / SEV-2 |
| [PB-04](playbooks/pb-04-ransomware.md) | Files encrypted or renamed, ransom note | SEV-1 |
| [PB-05](playbooks/pb-05-lost-device.md) | Laptop or phone lost or stolen | SEV-3 |

Practice: [tabletop-exercises.md](tabletop-exercises.md).
