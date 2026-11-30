# SC-SEC-006: Saturday 02:13 – a salesperson became Domain Admin

| Field | Value |
|---|---|
| Scenario ID | SC-SEC-006 |
| Category | Security – privileged access / incident response |
| Difficulty | ⭐⭐⭐ |
| Priority (if real) | P1 – SEV-1 (Tier 0 compromised) |
| Status | Designed – expected investigation written; **not yet performed in the lab** (evidence pending) |
| Lab | TC-DC01/02, TC-FS01, pfSense VPN, a lab "attacker" VM |

## 1. The report

> *Monday 08:30 daily event review: `FAIL PrivilegedGroupAdd Domain Admins – added CN=Bertolt Hoover`, `FAIL AuditLogCleared TC-DC02`, `WARN BreakGlassUsed Administrator`, `WARN AdminOutsideHours Administrator Sat 02:09`, `WARN ServiceInstalled TC-FS01 PSEXESVC`.* – Eren Yeager (own note)

## 2. Environment / context

Same week as the [sample log](../../08-cybersecurity/security-logs/samples/security-events-2027-w10.csv).
Nobody at TechCorp worked on Saturday night. The built-in Administrator is the
on-prem break-glass account; its password is in a sealed envelope in the safe.
`bertolt.hoover` has VPN access (BR-09).

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

From the lab attacker VM connected to the VPN with a lab user's credentials:
sign in to TC-DC02 over RDP with the built-in Administrator (the password was
left in a "notes.txt" on a lab file share), add the lab user to Domain Admins,
clear the Security log, and run PsExec against TC-FS01.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Read the findings **together, in time order** | Report CSV sorted by `First` | 02:09 RDP as Administrator from 10.10.60.23 (VPN pool) → 02:13 group change → 02:20 log cleared → 02:31 PsExec on TC-FS01 | One attack chain, SEV-1 |
| 2 | Who had 10.10.60.23? | pfSense *Status → OpenVPN* / VPN log | `bertolt.hoover`, connected 01:58 from an unknown public IP | VPN account used – compromised or misused |
| 3 | How did they get the Administrator password? | `\\TC-FS01` search for the password text; envelope in the safe | A copy in a text file on a share | Break-glass secret leaked |
| 4 | What else changed? | `Get-TechCorpPrivilegedAccessReport.ps1`; 4720/4738, GPO changes, scheduled tasks and services on DCs | Bertolt in Domain Admins; nothing else found **yet** | Scope still unknown – act as if worse |

## 5. Root cause

The on-prem break-glass password stored in a file share, reachable by a VPN
account whose password was compromised (VPN without MFA).

## 6. Resolution

PB-02 §5 (admin compromise), from a clean device:

1. VPN: disconnect and disable `bertolt.hoover`; block the source IP on pfSense.
2. Remove Bertolt from Domain Admins; reset the built-in Administrator password (new sealed envelope); **reset `krbtgt` twice**, 10+ hours apart.
3. Delete the leaked file; check every share for other secrets.
4. TC-FS01: find what PsExec ran (System 7045 time → Security 4688 with command lines from HB-10); if anything persistent or unknown → rebuild.
5. Call the external IT partner; executive informed; GDPR assessment (TC-FS01 holds HR and Finance data).

## 7. Verification

Privileged access report: all PASS; no 4624 for Administrator or bertolt.hoover
afterwards; DCs and TC-FS01 pass the hardening check; the next daily reviews
show no new privileged changes.

## 8. Prevention

- **MFA on the VPN** (Entra ID RADIUS/NPS extension or the firewall's TOTP) – BR-11 covers "all cloud sign-ins", the VPN was a gap.
- Break-glass secrets only on paper in the safe; alert on **any** Administrator logon (already a finding – make it an immediate e-mail in M12).
- Forward DC security events off the DCs so clearing a log does not erase the evidence (M12 log collection).

## 9. Skills practised

- Correlating separate findings into a timeline
- Tier 0 compromise response, krbtgt reset
- Why the report sorts by severity but a person reads by time

## 10. Related

- [PB-02 §5](../../08-cybersecurity/incident-response/playbooks/pb-02-compromised-account.md#5-admin-account-compromised-sev-1) · [log-review.md §3](../../08-cybersecurity/security-logs/log-review.md#3-practice-the-sample-week) · [tabletop TT-02](../../08-cybersecurity/incident-response/tabletop-exercises.md#tt-02-saturday-night-in-domain-admins)
