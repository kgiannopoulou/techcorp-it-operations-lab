# Security Log Review

| Field | Value |
|---|---|
| Document ID | SEC-PRC-007 |
| Owner | IT Specialist |
| Status | Draft – rules tested on the sample week; lab run pending |
| Last reviewed | 2026-11-30 |
| Related requirements | BR-18 |
| Sample data | [samples/security-events-2027-w10.csv](samples/security-events-2027-w10.csv) |

## 1. Rhythm

| When | What | Time |
|---|---|---|
| Daily 08:30 (with the M8 daily check) | `Get-TechCorpSecurityEventReport.ps1 -ComputerName TC-DC01, TC-DC02, TC-FS01 -Hours 24` (Monday: `-Hours 72`); Defender portal *Incidents*; `phishing@` | 10 min |
| Weekly (Monday) | Entra sign-ins: failures, *risky* sign-ins, sign-ins from outside Greece; export (SEC-CHG-001); `dmarc@` reports | 20 min |
| Monthly | Archive DC logs; Defender *Reports → Device health* (signatures, tamper protection); ASR detections; hardening check on servers | 45 min |
| Quarterly | Access review (access-control.md §2) | 45 min |

Every FAIL finding gets a ticket the same morning; every WARN is explained in
one line on the daily-check page ("4720 floch.forster = joiner HD-2027-0040").

## 2. Detection rules

Implemented in `Get-TcSecurityFinding` (TechCorp.Security), each with unit tests:

| Rule | Events | Status | Threshold / condition |
|---|---|---|---|
| PasswordSpray | 4625, 4771, 4776 | FAIL | one source, ≥ 5 different accounts failing within 30 min |
| BruteForce | 4625, 4771, 4776 | WARN | one account, one source, ≥ 10 failures within 30 min (= lockout threshold) |
| UsernameEnumeration | 4625 `0xC0000064`, 4771 `0x6` | WARN | one source, ≥ 3 accounts that do not exist |
| AccountLockout | 4740 | WARN | every lockout, with the caller computer |
| PrivilegedGroupAdd / Remove | 4728/4732/4756, 4729/4733/4757 | FAIL / WARN | group is in privileged-access.csv |
| AuditLogCleared | 1102, 104 | FAIL | always |
| AccountCreated | 4720 | WARN | always – match to a joiner ticket |
| ServiceInstalled | 7045, 4697 | WARN | always – PsExec, remote tools and malware all install services |
| AdminOutsideHours | 4624 | WARN | `adm-`/`wadm-`/Administrator outside Mon–Fri 07:00–20:00 |
| BreakGlassUsed | 4624 | WARN | built-in Administrator signed in |
| TieringViolation | 4624 | FAIL | `adm-` account signed in to a laptop (`TC-LT-*`) |
| TieringBlocked | 4625 `0xC000015B` | WARN | the deny-logon GPO stopped it – why was it tried? |
| MalwareDetected | 1116, 1117 | FAIL | Defender detection |
| ProtectionDisabled | 5001 | FAIL | real-time protection off |
| AsrBlock | 1121 | WARN | ASR rule blocked something |

## 3. Practice: the sample week

[security-events-2027-w10.csv](samples/security-events-2027-w10.csv) is a
**synthetic** week (8–13 March 2027, 54 events) with routine activity and 14
planted findings. Run:

```powershell
./07-powershell/security/Get-TechCorpSecurityEventReport.ps1 -InputCsv ./08-cybersecurity/security-logs/samples/security-events-2027-w10.csv -Now 2027-03-13
```

```text
FAIL  PasswordSpray         20 accounts            failed sign-ins for 20 different accounts within 30 min
FAIL  MalwareDetected       TC-LT-011              Virus:DOS/EICAR_Test_File
FAIL  MalwareDetected       TC-LT-011              Virus:DOS/EICAR_Test_File
FAIL  PrivilegedGroupAdd    Domain Admins          added CN=Bertolt Hoover,OU=Sales,... - needs an approved change record
FAIL  AuditLogCleared       TC-DC02                event log cleared - treat as an incident until explained
WARN  AccountCreated        floch.forster          new account - match it to a joiner ticket
WARN  BruteForce            hitch.dreyse           11 failed attempts within 30 min
WARN  AccountLockout        hitch.dreyse           locked out on TC-DC01, caller computer 'TC-LT-005'
WARN  UsernameEnumeration   admin, administrator1, backup, scanner, test, test1  sign-in attempts for accounts that do not exist
WARN  TieringBlocked        adm-eren.yeager        logon type not granted - the deny-logon GPO worked; find out why it was tried
WARN  AsrBlock              TC-LT-004              ASR block: 92e97fa1-... MonthEnd-Close.xlsm
WARN  AdminOutsideHours     Administrator          logon type 10 at Sat 02:09
WARN  BreakGlassUsed        Administrator          built-in Administrator used - report to the Operations Manager
WARN  ServiceInstalled      TC-FS01                service installed: PSEXESVC %SystemRoot%\PSEXESVC.exe
54 event(s), 14 finding(s)
```

How each finding would be worked (the story is part of the exercise):

| Finding | Reading | Next step |
|---|---|---|
| PasswordSpray + UsernameEnumeration from 10.10.20.83, Wed 22:41 | One staff-VLAN address tried one password against 20 names in 8 minutes, including names that only exist in tool word lists | DHCP lease → laptop → [SC-SEC-002](../../14-scenarios/security/sc-sec-002-password-spray-from-staff-vlan.md) |
| BruteForce + lockout hitch.dreyse, caller TC-LT-005 | 11 Kerberos failures from Hitch's own laptop at 08:12 | Stale credential (mapped drive, phone) – the SC-ACC-001 pattern, not an attack |
| AccountCreated floch.forster | Monday 10:00 by adm-eren.yeager | Joiner – matches the onboarding ticket; explained |
| TieringBlocked adm-eren.yeager on TC-LT-020 | The IT Specialist tried the Tier 0 account on the IT laptop | GPO worked; habit to fix (use `wadm-`) |
| AsrBlock on TC-LT-004 | Finance macro blocked by the Win32 API rule | [SC-SEC-003](../../14-scenarios/security/sc-sec-003-asr-blocks-finance-macro.md) |
| MalwareDetected EICAR on TC-LT-011 | The awareness session demo file | Explained – but it proves detection and alerting work |
| Administrator 02:09 Sat over VPN → Domain Admins + log cleared + PsExec | A chain, not four separate WARNs: break-glass account used at night, privilege granted, tracks covered, lateral movement | **SEV-1 → PB-02 §5** – [SC-SEC-006](../../14-scenarios/security/sc-sec-006-domain-admins-saturday.md) |

The last row is the point of the exercise: the report sorts by severity, but
**a person must read the findings together, in time order.**

## 4. Event ID reference

| ID | Log | Meaning | Useful fields |
|---|---|---|---|
| 4624 | Security | Successful logon | LogonType (2 interactive, 3 network, 10 RDP, 11 cached), IpAddress |
| 4625 | Security | Failed logon | Status/SubStatus: `0xC000006A` bad password, `0xC0000064` no such user, `0xC0000234` locked, `0xC0000072` disabled, `0xC000015B` logon type not granted |
| 4648 | Security | Logon with explicit credentials (runas, PsExec) | TargetUserName, TargetServerName |
| 4672 | Security | Special privileges assigned (admin logon) | SubjectUserName |
| 4688 | Security | Process created | NewProcessName, CommandLine (HB-10) |
| 4697 / 7045 | Security / System | Service installed | ServiceName, ImagePath |
| 4698 | Security | Scheduled task created | TaskName, TaskContent |
| 4720 / 4722 / 4725 / 4726 | Security | Account created / enabled / disabled / deleted | TargetUserName, SubjectUserName |
| 4723 / 4724 | Security | Password change / reset | TargetUserName, SubjectUserName |
| 4728 / 4732 / 4756 | Security | Member added to global / local / universal group | TargetUserName (= group), MemberName |
| 4740 | Security (PDC) | Account locked out | TargetUserName, TargetDomainName (= caller computer) |
| 4767 | Security | Account unlocked | TargetUserName |
| 4768 / 4769 | Security (DC) | Kerberos TGT / service ticket | IpAddress, TicketEncryptionType (`0x17` RC4 = old or Kerberoasting) |
| 4771 | Security (DC) | Kerberos pre-authentication failed | Status `0x18` bad password, `0x6` unknown user, `0x12` disabled/locked |
| 4776 | Security (DC) | NTLM credential validation | Status, Workstation |
| 1102 / 104 | Security / System | Log cleared | SubjectUserName |
| 4104 | PowerShell/Operational | Script block logged | ScriptBlockText |
| 1116 / 1117 | Defender/Operational | Malware detected / action taken | Threat Name, Path, Detection User |
| 1121 / 1122 | Defender/Operational | ASR rule blocked / audited | ID (rule GUID), Path, Process Name |
| 5001 | Defender/Operational | Real-time protection disabled | – |
