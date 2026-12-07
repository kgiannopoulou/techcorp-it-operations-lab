# Lessons Learned: Milestone 7 – Intune, MFA and Conditional Access

| Field | Value |
|---|---|
| Document ID | DOC-LL-008 |
| Related phase / scenario | Phase 6 (M7), SC-M365-006 … SC-M365-009 |
| Date | 2026-12-07 |

## What happened

Designed identity and device protection for the tenant as data: eight
Conditional Access policies, the authentication-method policy, named
locations, cloud groups, an Intune compliance policy, 13 configuration
profiles and the Windows Update rings. Without a tenant, the design is
verified by a **model** of Conditional Access (`TechCorp.Identity`) that
replays 17 realistic sign-ins on every push and checks the design rules,
plus the BR-16 arithmetic of the update rings. Nothing was deployed to a real
tenant yet – the status of every scenario says so.

## What went well

- Writing the test sign-ins first (office laptop, home PC, IMAP client, trip,
  personal phone, admin abroad, break-glass, guest, device-code phish …)
  forced every policy decision to be explicit before any portal click.
- The design rules caught my own mistake at once: CA006's name broke the
  `CA0nn-Who-What-Control` convention.
- The same CSV produces the Graph request bodies (report-only), so the
  deployment cannot drift from what was tested.

## What went wrong / was harder than expected

| Problem | Found when | Change |
|---|---|---|
| A trusted-location MFA exemption felt convenient | Writing CA002 | Rejected: the office line also carries guest Wi-Fi, and a stolen password works inside the office too. The self-test fails any MFA-for-all policy with a location exclusion |
| *Compliant **or** hybrid-joined* is weaker than it looks | Test case CT01 vs CT16 | Hybrid join proves ownership, not health. Kept for the transition, planned change M365-CHG-005 drops it once the fleet is in Intune |
| Help text invisible to `Get-Help` | Script standards test | A `#Requires` line *before* the comment-based help hides it in Windows PowerShell – help comes first |
| A "deadline 14 days" ring would look compliant with BR-16 | Designing the rings | The worst case is deferral + deadline + grace period: the broad ring is 4 + 5 + 2 = 11 days and `Test-TcUpdateRing` checks the sum, not the deadline |
| A GPO and an Intune profile both configuring BitLocker | Mapping profiles to GPOs | Each Intune profile names the GPO it replaces; the GPO is unlinked in the same change |

## What I learned (technical)

- Conditional Access is "every applied policy must be satisfied"; Block wins;
  OR/AND is per policy. Breaking a policy set into who / what / condition /
  control makes it testable.
- Break-glass accounts are excluded everywhere – and therefore watched by
  alerts. An exclusion without monitoring is a back door.
- Report-only mode is only a safety net if someone reads the report
  (SC-M365-006).
- An MFA prompt the user did not start means the password is already known
  (SC-M365-007).
- Phones: app protection without enrolment is the proportionate answer for a
  20-person company with personal phones.

## What I will do differently

| Action | Where it is documented | Done |
|---|---|---|
| CA design checked and simulated in CI | Test-TechCorpConditionalAccess.ps1, what-if report | ☑ |
| Replay the 17 cases with Entra What If in the lab tenant | entra-id/README.md §7 | ☐ |
| Enrol a lab laptop, break compliance, watch CA005 (SC-M365-008) | intune/README.md §6 | ☐ |
| M365-CHG-005: CA005 compliant-only | entra-id/README.md §6 | ☐ |
| Daily non-compliant device list in the morning check | Maintenance calendar (M12), task MT-D04 | ☑ |
