# Windows Hardening Baseline

| Field | Value |
|---|---|
| Document ID | SEC-PRC-002 |
| Owner | IT Specialist |
| Status | Draft – becomes Approved after the first lab verification |
| Last reviewed | 2026-11-30 |
| Related requirements | BR-13, BR-14, BR-15, BR-18 |
| Source data | [hardening-baseline.csv](hardening-baseline.csv) |

## Purpose

One baseline for every Windows computer at TechCorp, written as data,
applied by Group Policy and **verified on the computer** – so "is this laptop
hardened?" has a yes/no answer instead of an opinion.

## 1. Where each setting comes from

| Source | Settings | Checks |
|---|---|---|
| GPO `C-AllComputers-SecurityBaseline` (M5 + M9) | LLMNR off, NTLMv2 only, SMB signing, **SMBv1 off, WDigest off, LSA protection, script block logging, command line in 4688**, firewall on, 10-min lock | HB-01 … HB-14 |
| GPO `C-AllComputers-Defender` (M9) | Cloud protection, samples, block level, PUA, network protection, ASR | HB-22 … HB-26, ASR-* |
| Windows / laptop build defaults | UAC on, RDP off on laptops, Remote Registry disabled | HB-15, HB-16, HB-18 |
| Defender for Business | Real-time protection, tamper protection, signature age | HB-19 … HB-21 |
| This procedure (§3) | Print Spooler disabled on domain controllers | HB-17 |

[`Test-RepoData.ps1`](../../.github/scripts/Test-RepoData.ps1) fails CI if a
baseline row says "GPO X" but the GPO data sets a different value – the
baseline and the GPOs cannot drift apart silently.

## 2. Why these settings (M9 additions)

| Setting | Attack it stops |
|---|---|
| SMBv1 client + server off | EternalBlue-style worms (WannaCry, NotPetya) |
| WDigest `UseLogonCredential = 0` | Clear-text passwords readable from LSASS memory |
| LSA protection (`RunAsPPL`) | Credential dumping tools opening LSASS; also covered by the ASR rule |
| Script block logging (4104) | PowerShell attacks are invisible without it – the log keeps the de-obfuscated script |
| Command line in 4688 | "Something ran `cmd.exe`" becomes "`cmd /c vssadmin delete shadows`" |
| Print Spooler off on DCs | PrintNightmare and printer-bug coercion of DC authentication; DCs never print |

**Not in the baseline, on purpose:** Credential Guard – it needs Windows
Enterprise or Education; TechCorp's laptops run Windows 11 **Pro**
(equipment list). LSA protection is the Pro-edition substitute.

## 3. Domain controller extras (by hand, once per DC)

```powershell
Stop-Service Spooler; Set-Service Spooler -StartupType Disabled      # HB-17
Get-SmbServerConfiguration | Select EnableSMB1Protocol, RequireSecuritySignature
```

## 4. Verify a computer

```powershell
.\Test-TechCorpHardening.ps1                                   # role detected; run elevated
.\Test-TechCorpHardening.ps1 -ExportState .\TC-LT-004.csv      # take the state away
./Test-TechCorpHardening.ps1 -StateCsv ./TC-LT-004.csv -Role Workstation -ComputerLabel TC-LT-004
```

Output: one PASS/WARN/FAIL row per check (26 baseline + 16 ASR on a laptop),
CSV + HTML, exit code 0/1/2. A **High** miss is FAIL, a **Medium** miss WARN.

Run on a new laptop at the end of the build (laptop-build.md, last step), on
every server monthly, and after any GPO change.

## 5. What the first run taught (author's PC, not domain-joined)

The script was first run on the stand-alone Windows 11 PC this repository is
written on. Expected: most GPO-based checks FAIL (no domain). Unexpected:
`RunAsPPL` was **2**, not 1 – Windows 11 22H2+ enables LSA protection by
default *without* the UEFI lock and records it as 2. The check was changed
to `ge 1` (HB-07): both values mean "protected".

## Rollback

Each setting is one registry value in one GPO: remove the row from
`gpo-registry-settings.csv`, re-run `Deploy-TechCorpGpo.ps1`, and record why
in a change record. LSA protection: a driver or plug-in that LSASS refuses to
load shows events 3033/3063 in *CodeIntegrity/Operational* – audit first on one
laptop if a security product or smart-card middleware is added.
