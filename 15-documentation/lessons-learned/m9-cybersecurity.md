# Lessons Learned: Milestone 9 – Cybersecurity

| Field | Value |
|---|---|
| Document ID | DOC-LL-005 |
| Related phase / scenario | Phase 9 (M9), SC-SEC-001 … SC-SEC-006 |
| Date | 2026-11-30 |

## What happened

Practised the three parts of the brief – **security controls**, **phishing
investigation** and **incident response** – for a company whose whole
security budget is Microsoft 365 Business Premium and one IT person.

- Controls: a register of 26 controls traced to business requirements and
  CIS Controls v8; a hardening baseline and ASR rules as data, applied by two
  new/extended GPOs and verified per computer; an approved list of privileged
  members with a quarterly review.
- Phishing: reporting mailbox, triage procedure, a script that parses `.eml`
  files and scores indicators, and a worked investigation of four samples.
- Incident response: plan with roles and GDPR duties, five playbooks, a
  containment script for compromised accounts, a week of synthetic security
  events with 16 detection rules, three tabletop exercises, six scenarios.

Cybersecurity was done as M9 on request; helpdesk moves to M10 – later M11 (the same
kind of swap as M8/M7).

## What went well

- Writing the samples **before** the detection code gave every rule a known
  answer: 3 phishing + 1 clean message, 14 findings in 54 events. The tests
  assert exactly those numbers, so a rule change that breaks one shows up.
- Keeping the baseline and ASR rules as CSV let CI compare them with the GPO
  data – the same "single source of truth" idea as M4–M6, now for security
  settings.
- The privileged-access list is cross-checked against `ad-groups.csv`,
  `admin-accounts.csv` and `cloud-admins.csv`: adding a cloud role without
  approval now fails the build.

## What went wrong / was harder than expected

| Problem | Found when | Change |
|---|---|---|
| The first phishing sample was going to fail DMARC – but a real attacker's lookalike domain **passes** SPF, DKIM and DMARC | Writing phish-001 | The sample passes all three; the walkthrough explains why authentication ≠ trust; the scorer gives no credit for passing |
| A forged `Authentication-Results` header lower in the message said `pass` | Writing phish-003 | Parser trusts only the **topmost** header (added by EOP); test proves it |
| `RunAsPPL` was **2** on a stock Windows 11 PC – the baseline expected 1 | First live run of `Test-TechCorpHardening.ps1` on the author's PC | HB-07 is now `ge 1` |
| Credential Guard planned for the baseline – needs Enterprise/Education; laptops are Windows 11 Pro | Checking the baseline against the equipment list | Dropped; LSA protection + ASR LSASS rule instead |
| Entra ID P1 keeps sign-in logs for 30 days; BR-18 asks for 90 | Mapping log sources to BR-18 | **SEC-CHG-001** weekly export |
| Attack simulation training needs Defender for Office 365 Plan 2 | Planning the awareness programme | **SEC-CHG-004** GoPhish in the lab with written approval |
| The Finance macro would have needed an ASR exclusion | Designing SC-SEC-003 | Fix the macro (`Environ`, `Application.Wait`) – no exclusion |
| `return , $list.ToArray()` from a module function + `@()` at the call site gave an array **inside** an array (empty list → one element with no properties) | First local run of the phishing report | Public functions return plain arrays; callers wrap in `@()` |
| A hashtable literal value `'a {0}' -f $x, $y` does not parse – the comma ends the value | Same run | Parentheses around `-f` expressions inside `@{}` |
| `{0:ddd}` printed the Greek day name on the author's PC | Event report output | `[string]::Format([CultureInfo]::InvariantCulture, …)` |
| `$Event` as a parameter name is an automatic variable (PSScriptAnalyzer) | Review before CI | Renamed to `-SecurityEvent` |
| Under `-WhatIf`, `Set-Content` also skipped writing the **evidence** file | Writing the containment tests | Evidence is written with `-WhatIf:$false` – reading changes nothing |

## What I learned (technical)

- Revoke sessions **before** resetting the password: a stolen refresh token survives a reset.
- For a synced user, Entra Connect owns `accountEnabled` – block the cloud sign-in by disabling in AD and running a delta sync.
- `4740` carries the caller computer in `TargetDomainName`; `4728` carries the group in `TargetUserName` – field names in Security events do not always mean what they say.
- Spray and brute force need different counting: distinct accounts per source vs attempts per account.
- Purview purge removes at most 10 items per mailbox per action; Defender for Office 365 P1 has *Real-time detections*, not *Explorer*.
- GDPR: an encrypted, locked, lost laptop is still recorded in the breach register (Art. 33(5)) even when nobody is notified.

## What I will do differently

| Action | Where it is documented | Done |
|---|---|---|
| Keep synthetic samples with known answers for every detection script | 08-cybersecurity README | ☑ |
| Phishing-resistant MFA and Conditional Access (fixes SC-SEC-001 root cause) | M7 | ☐ |
| MFA on the VPN (SC-SEC-006) | M7 / M12 | ☐ |
| Forward DC security events off the DCs; Entra log export script | M12 monitoring | ☐ |
| Offline / immutable backup copy, quarterly restore test | M10 | ☑ |
| Run the scripts against the lab domain and tenant; hold TT-01 | 16-reports, lab | ☐ |
