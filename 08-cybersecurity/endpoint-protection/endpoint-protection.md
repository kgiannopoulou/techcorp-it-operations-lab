# Endpoint Protection: Defender for Business and Attack Surface Reduction

| Field | Value |
|---|---|
| Document ID | SEC-PRC-001 |
| Owner | IT Specialist |
| Status | Draft – becomes Approved after the lab rollout |
| Last reviewed | 2026-11-30 |
| Related requirements | BR-13, BR-14, BR-32 |
| Source data | [asr-rules.csv](asr-rules.csv), [gpo-registry-settings.csv](../../03-windows-server/group-policy/gpo-registry-settings.csv) (`C-AllComputers-Defender`) |

## Purpose

Every laptop and server runs Microsoft Defender Antivirus, reports to one
portal, and blocks the techniques commodity malware actually uses (Office
macros, script droppers, credential theft, USB) – without breaking the
developers' builds or Finance's spreadsheets.

## 1. What TechCorp has

| Component | Licence | What it gives |
|---|---|---|
| Microsoft Defender Antivirus | Windows | Real-time and cloud protection, ASR rules, network protection, controlled folder access |
| **Defender for Business** | Microsoft 365 Business Premium | EDR, alerts and incidents in *security.microsoft.com*, device isolation, live response, automated investigation, tamper protection managed centrally |
| Defender for Office 365 Plan 1 | Business Premium | Safe Links, Safe Attachments, anti-phishing (see [exchange-online.md §3](../../05-microsoft-365/exchange-online/exchange-online.md#3-mail-security)) |

Servers: TC-DC01/02 and TC-FS01 run Defender Antivirus with the same policy.
EDR for servers needs the *Defender for Business servers* add-on – priced
in the M12 budget review; until then servers are covered by antivirus, the
hardening baseline and the event review.

## 2. Onboarding (lab steps)

1. *security.microsoft.com → Settings → Endpoints → Onboarding* → OS *Windows 10 and 11*,
   method *Group Policy* (replaced by the Intune connector in M7 – [EP-Defender-Onboarding](../../05-microsoft-365/intune/README.md#3-endpoint-security-and-configuration-profiles)) → download the package.
2. Copy `WindowsDefenderATPOnboardingScript.cmd` to `\\corp.techcorp.example\NETLOGON\Defender\`
   and run it once per laptop from a scheduled task in a GPO (or by hand in the lab).
3. *Settings → Endpoints → Advanced features*: **Tamper protection** on,
   **Automated investigation** on, **Allow or block file** on.
4. Check: `Get-MpComputerStatus | Select AMRunningMode, IsTamperProtected, RealTimeProtectionEnabled`
   → `Normal`, `True`, `True`; the laptop appears in *Assets → Devices* within 30 minutes.

## 3. Antivirus settings (`C-AllComputers-Defender`)

| Setting | Value | Why |
|---|---|---|
| Cloud-delivered protection | Advanced MAPS | New malware is blocked by the cloud verdict in seconds |
| Sample submission | Send safe samples | Documents (possible personal data) are never uploaded automatically |
| Cloud block level | High | More aggressive blocking of unknown files; Developers' build output is covered by the prevalence rule being *Audit* (below) |
| Potentially unwanted apps | Block | Bundled adware, crypto miners, "driver updaters" |
| Network protection | Block | SmartScreen-style blocking of malicious domains for every browser and app |

All five are checked on each computer by `Test-TechCorpHardening.ps1` (HB-22 … HB-26).

## 4. Attack surface reduction rules

The 16 rules and their modes are data in [asr-rules.csv](asr-rules.csv); CI
checks that the GPO sets exactly those values.

| Phase | Duration | What happens |
|---|---|---|
| 1. Audit | 4 weeks | Every rule in *Audit* (2). Weekly: *Reports → Attack surface reduction rules → Detections* or events **1122** |
| 2. Review | 1 day | For each detection: legitimate business process? Fix the process (SC-SEC-003) before excluding it |
| 3. Block | – | 14 rules to *Block* (1); two stay in *Audit* by design (below) |
| 4. Run | ongoing | Event **1121** = blocked; users see a toast; a block on a business file is a ticket, not a reason to switch the rule off |

**Two rules stay in Audit:**

- *Block process creations originating from PSExec and WMI commands* – remote
  administration and Defender's own remediation can use WMI. Re-evaluate after
  the M7 Intune move.
- *Block executable files unless they meet a prevalence, age, or trusted list
  criterion* – every new build a developer compiles is "new and rare" (BR-08).

**Exclusions** – only per rule, only for one file or folder, only with a
change record and a quarterly review date in the *Exceptions* column of
`asr-rules.csv`. Never a global antivirus exclusion of a user-writable folder.

## 5. Verification

```powershell
.\Test-TechCorpHardening.ps1 -Role Workstation        # HB-19..26 + 16 ASR checks
Get-MpPreference | Select-Object -ExpandProperty AttackSurfaceReductionRules_Ids
```

Test file: download the **EICAR** test string from eicar.org on a lab laptop –
Defender must detect `Virus:DOS/EICAR_Test_File` (events 1116/1117), and an
alert must appear in the portal. That is the only "malware" used in this lab.

## Rollback

Set a rule back to *Audit* in `asr-rules.csv` and the GPO, `gpupdate /force`.
Never turn real-time protection off to "test" something – use a lab VM.

## Troubleshooting

| Symptom | Check | Scenario |
|---|---|---|
| Office file "blocked by your organisation" | Event 1121 → rule GUID → `asr-rules.csv` | SC-SEC-003 |
| Laptop missing in the portal | `sc query sense`, onboarding script ran as SYSTEM, proxy/firewall to `*.endpoint.security.microsoft.com` | – |
| `IsTamperProtected` False | Device not onboarded yet, or tamper protection off in the portal | – |
