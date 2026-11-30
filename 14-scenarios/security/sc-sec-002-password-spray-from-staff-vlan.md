# SC-SEC-002: The morning report says "PasswordSpray" from inside the office

| Field | Value |
|---|---|
| Scenario ID | SC-SEC-002 |
| Category | Security – detection |
| Difficulty | ⭐⭐ |
| Priority (if real) | P1 until explained – an internal source spraying passwords may be a compromised laptop |
| Status | Designed – expected investigation written; **not yet performed in the lab** (evidence pending) |
| Lab | TC-DC01, a lab laptop on VLAN 20, pfSense DHCP |

## 1. The report

> *Daily event review, Thursday 08:30: `FAIL PasswordSpray 20 accounts 10.10.20.83 – failed sign-ins for 20 different accounts within 30 min` and `WARN UsernameEnumeration admin, administrator1, backup, scanner, test, test1`.* – Eren Yeager (own note)

## 2. Environment / context

Wednesday 22:41–22:49, 20 Kerberos pre-authentication failures (4771) on
TC-DC01, 14 with `0x18` (wrong password, real accounts) and 6 with `0x6`
(no such account). No lockouts – one attempt per account stays far below
the lockout threshold of 10. That is exactly why sprays work.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

On the lab laptop, a developer test container runs an LDAP/Kerberos login
test (e.g. a `kinit` loop over a user list) whose configuration points at
the **corporate** KDC instead of the test directory, with one wrong
password for every name in a test list.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Is it real? | `Get-TechCorpSecurityEventReport.ps1 -Hours 24` → CSV | 20 accounts, one source, 8 minutes, one attempt each | Pattern = spray, not a typo |
| 2 | Any success from that source? | 4624 / 4768 from 10.10.20.83 in the window | None | No account was guessed |
| 3 | Which device had 10.10.20.83? | pfSense *Status → DHCP Leases* (time 22:41) | MAC → TC-LT-017 (QA Engineer) | Internal device |
| 4 | Malware or a person? | Defender portal → TC-LT-017 timeline 22:30–23:00 | `docker.exe` → container network; no alert, no unknown binary | A tool, not malware |
| 5 | Ask | Porco Galliard | "Load test for the client's login service; the config file had our domain" | Test misconfiguration |

## 5. Root cause

A developer test aimed at the production directory by a configuration
mistake – indistinguishable from an attack until the source was traced.

## 6. Resolution

1. Test configuration corrected; test user lists and the corporate DNS name removed from the repository's sample config.
2. Incident closed as SEV-4 (no compromise), with the trace as evidence.

## 7. Verification

Next daily reviews: no failures from 10.10.20.83; the client-test container
resolves only the client's test domain.

## 8. Prevention

- Developer tests that need a directory use a lab domain (BR-08); firewall rule from the client-VPN containers to the DCs reviewed (M4 rule base).
- Kept the rule threshold at 5 accounts: it found this in the first run.

## 9. Skills practised

- Spray vs brute force (many accounts × one password vs one account × many passwords)
- Kerberos failure codes (`0x18`, `0x6`), DHCP lease → device → user
- "Explain before you escalate, but contain if you cannot explain"

## 10. Related

- [log-review.md §3](../../08-cybersecurity/security-logs/log-review.md#3-practice-the-sample-week) · SC-ACC-001 (lockouts) · [Get-TechCorpSecurityEventReport.ps1](../../07-powershell/security/Get-TechCorpSecurityEventReport.ps1)
