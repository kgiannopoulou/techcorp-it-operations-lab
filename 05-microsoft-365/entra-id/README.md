# Entra ID: MFA, Conditional Access and Self-Service Password Reset

| Field | Value |
|---|---|
| Document ID | M365-PRC-007 |
| Owner | IT Specialist (approval: Operations Manager; break-glass changes: CEO) |
| Status | Designed and **simulated** (Milestone 7) – lab tenant pending |
| Last reviewed | 2026-12-07 |
| Requirements | BR-09, BR-11, BR-14, BR-26 |
| Source data | [conditional-access-policies.csv](conditional-access-policies.csv), [named-locations.csv](named-locations.csv), [authentication-methods.csv](authentication-methods.csv), [cloud-groups.csv](cloud-groups.csv), [ca-test-cases.csv](ca-test-cases.csv) |
| Checked by | [Test-TechCorpConditionalAccess.ps1](../../07-powershell/microsoft-365/Test-TechCorpConditionalAccess.ps1) in CI → [what-if report](../../16-reports/identity/conditional-access-what-if.md) |

## Purpose

Security defaults (M6) gave every account MFA registration and admins MFA,
but they cannot express *company laptops only*, *only from the EU*, or
*phishing-resistant for admins*. This document replaces them with eight
Conditional Access policies, a modern authentication-method policy and
self-service password reset with writeback to AD. Business Premium includes
Entra ID P1, which is all of this needs.

## 1. Authentication methods (M365-CHG-004)

| Method | State | Who | Why |
|---|---|---|---|
| Microsoft Authenticator – push with number matching | ✅ | Everyone | Default MFA method; number matching defeats "just press approve" fatigue attacks |
| Passkey (FIDO2) | ✅ | Admins required, staff optional | Phishing-resistant: bound to the real sign-in page, cannot be relayed by an AiTM proxy |
| Windows Hello for Business (cloud Kerberos trust) | ✅ | Everyone, via Intune | Phishing-resistant sign-in on the laptop itself; S: drive works on Entra-joined laptops |
| Temporary Access Pass | ✅ | Issued by IT | Day-1 onboarding and lost phones – one-time, 1–8 h, issued in person after an identity check |
| SMS / voice | ❌ | – | SIM swap and interception. Disabled once everyone has Authenticator (**M365-CHG-004**) |
| E-mail one-time passcode | Guests only | B2B guests | Guests without an account of their own |

Every row is in [authentication-methods.csv](authentication-methods.csv); the
self-test fails if SMS or voice is ever enabled again.

**Registration campaign:** before security defaults are switched off, the
sign-in log must show every one of the 20 staff with Authenticator
registered (*Entra admin center → Protection → Authentication methods →
User registration details*). Stragglers get a TAP and ten minutes with IT.

## 2. Conditional Access design

Naming: `CA0nn-Who-What-Control` (enforced by the self-test).

| Id | Policy | Who | Condition | Control | Wave |
|---|---|---|---|---|---|
| CA001 | BlockLegacyAuth | All users | Exchange ActiveSync and other legacy clients | **Block** | 1 |
| CA002 | RequireMFA | All users and guests | Every app, every location, every platform – *no* trusted-location exemption | MFA | 2 |
| CA003 | Admins-PhishingResistantMFA | Every admin role | Every app | Phishing-resistant MFA, sign-in every 4 h, no persistent browser | 1 |
| CA004 | BlockOutsideAllowedCountries | All users | Not the office and not EU/EEA | **Block** (exception group for approved trips) | 2 |
| CA005 | RequireManagedDevice | Staff | Microsoft 365 apps, every platform except iOS/Android | Compliant **or** hybrid-joined device | 3 |
| CA006 | MobileOffice365-RequireAppProtection | Staff | Microsoft 365 on iOS/Android | App protection policy (MAM) | 3 |
| CA007 | BlockDeviceCodeFlow | All users | Device code authentication flow | **Block** | 1 |
| CA008 | RegisterSecurityInfo-OfficeOrMFA | All users except guests | Registering MFA methods outside the office | MFA (a TAP counts) | 1 |

Decisions worth defending:

- **No trusted-location MFA exemption.** The office IP is used only to *relax*
  security-info registration (CA008) and as an allowed location (CA004), never
  to skip MFA – a compromised password is as dangerous inside the office as
  outside it, and the office line is shared by the guest Wi-Fi.
- **Phones are not enrolled.** Staff use their own phones (BYOD). Enrolling a
  personal phone gives IT more control than a 20-person company needs or
  employees accept; app protection (CA006 + `APP-iOS-Android-Office` in
  [Intune](../intune/README.md)) protects the company data inside the apps
  and can wipe just that data.
- **Device OR hybrid join (CA005)** is a transition state: the existing fleet
  is hybrid-joined (M6); refresh laptops are Entra-joined and Intune-compliant.
  Hybrid join proves the device is ours but not that it is healthy, so once
  every laptop reports compliance in Intune the policy drops
  `HybridJoinedDevice` (planned change M365-CHG-005, see the
  [lessons](../../15-documentation/lessons-learned/m7-intune-mfa-conditional-access.md)).
- **Break-glass accounts are excluded from every policy** through the group
  `CA-Exclude-BreakGlass` – a mistaken policy (or an outage of the MFA
  service) can never lock the tenant. In exchange every break-glass sign-in
  raises an alert (§5) and the self-test fails if the group's members differ
  from the two break-glass accounts.

### Rollout (report-only first)

| Wave | Policies | Steps |
|---|---|---|
| 1 | CA001, CA003, CA007, CA008 | Create in **report-only**; after 7 days check *Sign-in logs → Report-only* for "would have failed"; switch on |
| 2 | CA002, CA004 | Same; switching CA002 on is the moment **security defaults are turned off** (they cannot coexist) – same change window, **M365-CHG-003** |
| 3 | CA005, CA006 | Only after every laptop is hybrid-joined or compliant and the app protection policy is assigned; report-only for 14 days because blocked devices stop work |

`Test-TechCorpConditionalAccess.ps1 -ExportPath` writes the Microsoft Graph
body of every policy in state `enabledForReportingButNotEnforced`; group and
named-location ids are `{{group:…}}` / `{{location:…}}` placeholders filled in
at deployment, admin roles are role template ids.

### Verification without a tenant

The design is checked on every push:

1. **Design rules** – break-glass excluded everywhere, MFA for everyone with
   no location exemption (BR-11), legacy authentication blocked, phishing-
   resistant MFA for admins (BR-14), Block never mixed with other controls,
   all named locations/groups exist, SMS and voice disabled.
2. **What-if** – the 17 sign-ins in [ca-test-cases.csv](ca-test-cases.csv)
   (office laptop, home PC, IMAP client, trip to New York, Outlook on a
   personal iPhone, built-in iOS Mail, admin abroad, break-glass during an
   outage, guest, MFA registration from home, device-code phish, Linux
   browser …) are evaluated by the model in
   [TechCorp.Identity](../../07-powershell/modules/TechCorp.Identity/TechCorp.Identity.psm1)
   and must give the expected requirement and outcome.
3. **Coverage** – every policy must apply to at least one test sign-in.

What this does **not** prove: that Entra evaluates exactly like the model
(sign-in risk, token protection and authentication contexts are not modelled),
that the tenant holds these policies, or that a user can actually complete
the prompts. In the lab tenant the same 17 cases are replayed with the
**What If** tool (*Protection → Conditional Access → What If*) and real
sign-ins, and the sign-in log entries are the evidence.

## 3. Self-service password reset and writeback

| Setting | Value | Why |
|---|---|---|
| SSPR enabled for | All users (`GG_All_Staff` synced) | KB [AD-001](../../06-helpdesk/accounts/kb-ad-001-forgotten-password.md): users fix a forgotten password themselves in two minutes |
| Methods required | 1 – Authenticator notification or code (combined registration with MFA) | Same methods as MFA; no security questions (guessable), no SMS (M365-CHG-004) |
| Password writeback | **On** in Entra Connect (*Optional features → Password writeback*) | The new password must reach AD, or the laptop and the S: drive still want the old one |
| Unlock without reset | On | A lockout (SC-ACC-001) does not need a new password |
| Notify user / admins on reset | Users yes, admins yes | A reset the user did not do is an incident (PB-01) |
| Admin accounts | Always on for admin roles (Microsoft policy); `adm-` uses its FIDO2 key | |

Writeback needs the Entra Connect AD account (`MSOL_…`) to have *Reset
password*, *Change password* and write `lockoutTime`/`pwdLastSet` on the
`TechCorp/Users` OU (`Set-ADSyncPasswordWritebackPermissions`, step added to
[entra-connect-sync.md](../entra-connect/entra-connect-sync.md)). AD's password
policy (14 characters, history 24) still applies to the new password.

## 4. Admin protection (BR-14)

- Cloud-only admin accounts on the onmicrosoft domain, no licences ([tenant-setup.md](../tenant/tenant-setup.md)).
- `adm-eren.yeager` gains **Intune Administrator** for this milestone (M365-CHG-003; [privileged-access.csv](../../08-cybersecurity/access-control/privileged-access.csv) approves it). Conditional Access itself is managed with the existing *Security Administrator* role – no new role needed.
- CA003: FIDO2 key, sign-in every 4 hours, no "stay signed in".
- Quarterly access review of every role assignment (SEC procedure in [08-cybersecurity/access-control](../../08-cybersecurity/access-control/)).

## 5. Break-glass monitoring

| Alert | How | Who is told |
|---|---|---|
| Any sign-in by `bg-admin01`/`bg-admin02` | Entra diagnostic setting → Log Analytics workspace (pay-as-you-go; a few sign-ins a day cost cents) → alert rule on `SigninLogs` | IT Specialist, Operations Manager (SMS + e-mail) |
| Change of `CA-Exclude-BreakGlass` membership | Audit log alert | Same |
| Any Conditional Access policy changed or switched off | Audit log alert | Same |

Quarterly: sign in once with each break-glass account from the IT laptop,
confirm the alert arrived, record it in the access review.

## 6. Change records

| ID | Change | Why |
|---|---|---|
| M365-CHG-003 | Security defaults off, Conditional Access CA001–CA008 on (waves 1–3); `adm-eren.yeager` + Intune Administrator | Security defaults cannot express device, location or phishing-resistant requirements (BR-09, BR-11, BR-14) |
| M365-CHG-004 | SMS and voice disabled as authentication methods | SIM swap / interception; Authenticator and passkeys registered by everyone first |
| M365-CHG-005 *(planned)* | CA005 requires a compliant device only (drop hybrid join) | Hybrid join proves ownership, not health – after the whole fleet is enrolled in Intune |

## 7. Lab procedure (when the lab tenant exists)

1. Registration campaign (§1) until 20/20 have Authenticator; FIDO2 keys for the admin and break-glass accounts.
2. Create named locations, the two CA groups and the authentication-method policy.
3. `Test-TechCorpConditionalAccess.ps1 -ExportPath ./output/ca`, replace the placeholders, create the wave-1 policies in report-only (`New-MgIdentityConditionalAccessPolicy -BodyParameter`).
4. 7 days later: report-only results reviewed, wave 1 on. Repeat for waves 2 and 3.
5. Replay the 17 test cases with What If and real sign-ins; screenshots and sign-in log ids into `16-reports/identity/`.
6. SSPR + writeback on; reset a test user's password from home and sign in to the laptop with it.

## Related

- [Intune](../intune/README.md) – compliance, which CA005 relies on
- Scenarios: [SC-M365-006](../../14-scenarios/microsoft-365/sc-m365-006-locked-out-by-conditional-access.md), [SC-M365-007](../../14-scenarios/microsoft-365/sc-m365-007-mfa-prompt-not-started.md), [SC-M365-009](../../14-scenarios/microsoft-365/sc-m365-009-blocked-on-client-trip.md)
- [Incident response PB-01](../../08-cybersecurity/incident-response/playbooks/pb-01-phishing-reported.md) – compromised account
- [Conditional Access documentation](https://learn.microsoft.com/entra/identity/conditional-access/overview) · [Authentication strengths](https://learn.microsoft.com/entra/identity/authentication/concept-authentication-strengths) · [SSPR writeback](https://learn.microsoft.com/entra/identity/authentication/concept-sspr-writeback)
