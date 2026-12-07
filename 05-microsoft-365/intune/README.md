# Intune: Enrolment, Compliance, Endpoint Security and Updates

| Field | Value |
|---|---|
| Document ID | M365-PRC-008 |
| Owner | IT Specialist (`adm-eren.yeager`, Intune Administrator) |
| Status | Designed and **CI-checked** (Milestone 7) – lab tenant pending |
| Last reviewed | 2026-12-07 |
| Requirements | BR-09, BR-10, BR-12, BR-13, BR-14, BR-16 |
| Source data | [compliance-policies.csv](compliance-policies.csv), [configuration-profiles.csv](configuration-profiles.csv), [update-rings.csv](update-rings.csv), [cloud-groups.csv](../entra-id/cloud-groups.csv) |
| Checked by | `Test-RepoData.ps1` (profiles ↔ GPOs, rings ↔ devices) and `Test-TechCorpConditionalAccess.ps1` (BR-16 update-ring maths) |

## Purpose

Microsoft Intune (in Business Premium) tells Conditional Access whether a
laptop is healthy, onboards it to Defender for Business, patches it on a
schedule that meets BR-16, and lets a refresh laptop be set up by the user at
home with Windows Autopilot. It protects company data on personal phones
without enrolling them.

## 1. Two kinds of laptop

| | Existing fleet (M6) | Refresh laptops (from 2027) |
|---|---|---|
| Join | Hybrid: AD + Entra ([SC-WIN-004](../../14-scenarios/windows/sc-win-004-not-hybrid-joined.md)) | **Entra-joined**, Autopilot user-driven |
| Gets into Intune | GPO `C-Workstations-IntuneEnrolment` → automatic MDM enrolment with the user's Entra credentials | Autopilot during OOBE |
| Configuration | Group Policy stays authoritative (M5/M6 GPOs) | Intune only (settings catalog mirrors the GPOs) |
| Endpoint security | Intune policies **replace** the matching GPOs (table §3) | Intune |
| Updates | Windows Update for Business rings (§4) | Same |
| Local admin password | Windows LAPS → AD (`C-Workstations-LAPS`) | Windows LAPS → Entra ID (`EP-LAPS`) |

**One setting, one source.** When an Intune policy takes over a setting, the
GPO that set it is unlinked in the same change – a setting managed by both
flips depending on which refreshed last, and *MDM wins over GP* only covers
some policy areas. The `ReplacesGpo` column of
[configuration-profiles.csv](configuration-profiles.csv) records each
hand-over and CI checks the GPO exists.

## 2. Compliance (what CA005 asks about)

[compliance-policies.csv](compliance-policies.csv) – `WIN-Compliance-Baseline`:

| Setting | Requirement | BR |
|---|---|---|
| BitLocker, Secure Boot, code integrity, TPM | Required (Device Health Attestation at boot) | BR-12 |
| Minimum OS | 10.0.26200 (Windows 11 25H2 – the feature-update pin) | BR-16 |
| Firewall, Defender Antimalware, real-time protection, current signatures | Required | BR-13 |
| Defender for Business device risk | Low or below – an open medium/high alert makes the laptop non-compliant | BR-13 |

Actions: e-mail the user at once, **non-compliant after 1 day**, IT ticket
after 3 days. Tenant-wide: a device with no compliance policy is *not
compliant*; a device that has not checked in for 7 days is not compliant.

What the user sees: Outlook and Teams stop with *"Your device needs to meet
your organization's requirements"*; Company Portal → *Check status* says
which setting fails ([SC-M365-008](../../14-scenarios/microsoft-365/sc-m365-008-laptop-noncompliant-after-bios-update.md)).

## 3. Endpoint security and configuration profiles

[configuration-profiles.csv](configuration-profiles.csv) (13 profiles):

| Profile | What | Replaces |
|---|---|---|
| EP-Defender-Onboarding | Defender for Business onboarding through the Intune connector | M9 onboarding script run from NETLOGON (retired) |
| EP-Defender-Antivirus / EP-Defender-ASR | AV settings and the 16 ASR rules of [asr-rules.csv](../../08-cybersecurity/endpoint-protection/asr-rules.csv); tamper protection | GPO `C-AllComputers-Defender` |
| EP-Firewall | All profiles on, inbound default block | – |
| EP-BitLocker | XTS-AES 256, silent, key escrowed to Entra ID **before** encryption | GPO `C-Workstations-BitLocker` |
| EP-LAPS | Windows LAPS to Entra ID (Entra-joined only) | – |
| DC-WindowsHello | Windows Hello for Business, cloud Kerberos trust | – |
| DC-OneDrive-KFM | Known Folder Move (Entra-joined; hybrid keeps the GPO) | – |
| DC-DeliveryOptimization | Peer download on the LAN | – |
| APP-iOS-Android-Office | App protection for Outlook/Teams/OneDrive/Office/Edge on personal phones: PIN, no copy-out, offline wipe after 90 days | – |
| AP-UserDriven-EntraJoin / ESP-Default | Autopilot profile and Enrolment Status Page | – |
| ENR-WindowsAutoEnrol | Points at the auto-enrolment GPO | – |

## 4. Windows Update for Business (BR-16)

[update-rings.csv](update-rings.csv):

| Ring | Who | Deferral | Deadline | Grace | Worst case for a security update |
|---|---|---|---|---|---|
| UR-1-Pilot | `GG_UR_Pilot`: TC-LT-020 (IT), TC-LT-013 (Dev lead), TC-LT-002 (Ops Manager) | 0 | 2 | 1 | 3 days |
| UR-2-Broad | Everyone else | 4 | 5 | 2 | **11 days** ≤ 14 ✅ |
| EXP-Critical | All – expedited quality update when a critical/exploited fix ships | 0 | 1 | 1 | **2 days** ≤ 72 h ✅ |
| FU-Win11 | All – feature update pinned to Windows 11 25H2 | – | – | – | Moved by IT after the pilot |

Worst case = deferral + deadline + grace: a user can postpone the restart
until the grace period ends, so the sum – not the deadline – is what BR-16
is measured against. `Test-TcUpdateRing` fails any ring above 14 days (or an
expedite policy above 3) in CI. If the pilot finds a bad update, *pause* the
broad ring (up to 35 days) and record it as a change; BR-16's clock then
needs a documented exception.

Servers are not in Intune: TC-DC01/02, TC-FS01 and TC-HV01 are patched by
hand in the monthly maintenance window ([13-maintenance-calendar](../../13-maintenance-calendar/README.md)).

## 5. Autopilot for refresh laptops

1. The supplier registers the hardware hash to the tenant (or IT uploads
   `Get-WindowsAutopilotInfo -OutputFile` CSV); the device joins
   `GG_Autopilot_Devices`.
2. The user unboxes at home, connects to Wi-Fi, signs in with their work
   account + MFA (or a TAP on day 1, BR-10).
3. ESP installs Company Portal, Microsoft 365 Apps, Teams, Defender onboarding;
   the user is a **standard user** (BR-14).
4. Device name `TC-LT-<serial>` → renamed in Intune to the asset tag at
   hand-over (Autopilot cannot count; asset tags are sequential).
5. The asset register records the new laptop (M12).

## 6. Lab procedure (when the lab tenant exists)

1. Intune MDM authority + automatic enrolment scope = *All* (Entra ID → Mobility).
2. Link `C-Workstations-IntuneEnrolment`; on a lab laptop `gpupdate`, then
   *Settings → Accounts → Access work or school* shows *Connected to … MDM*;
   `dsregcmd /status` → `AzureAdJoined : YES`, `DomainJoined : YES`.
3. Create the compliance policy, profiles and rings from the CSVs; unlink the
   replaced GPOs in the same change.
4. Device shows *Compliant* in Intune; break it (suspend BitLocker) and watch
   CA005 block Outlook – SC-M365-008.
5. Evidence (screenshots, `dsregcmd`, compliance report export) into `16-reports/identity/`.

## Related

- [Entra ID: MFA and Conditional Access](../entra-id/README.md)
- [Windows 11 deployment strategy](../../04-endpoint-management/windows-11/deployment-strategy.md) – why Autopilot, why Entra join for refreshes
- [Endpoint protection (M9)](../../08-cybersecurity/endpoint-protection/)
- [Microsoft Intune documentation](https://learn.microsoft.com/mem/intune/) · [Windows Update for Business](https://learn.microsoft.com/windows/deployment/update/waas-manage-updates-wufb)
