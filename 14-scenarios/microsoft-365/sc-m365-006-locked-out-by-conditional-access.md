# SC-M365-006: Nobody can open Outlook after a new Conditional Access policy

| Field | Value |
|---|---|
| Scenario ID | SC-M365-006 |
| Category | Microsoft 365 – identity |
| Difficulty | ⭐⭐⭐ |
| Priority (if real) | P1 – company-wide, no workaround |
| Status | Designed – policy logic **simulated** (what-if model), not yet performed in the lab tenant |
| Lab | Lab tenant |

## 1. The report

> *"Outlook says 'You can't get there from here' – and so does everybody in Sales."* – Jean Kirstein, Sales & Marketing Manager, 09:05 Monday

## 2. Environment / context

Friday afternoon the wave-3 policy CA005 (*company device required*) was
switched from report-only to **On** to save time, five days early. The
helpdesk receives eight calls in ten minutes.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

CA005 enabled while half the lab laptops are hybrid-joined only in AD (the
Entra Connect device sync scope misses `TechCorp/Computers/Workstations`) and
none is Intune-enrolled yet – so the devices are neither *hybrid-joined in
Entra* nor *compliant*.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Scope | Ticket count, who is affected | Everyone on laptops; phones (CA006) still work | Device-based policy, not an outage |
| 2 | Sign-in log of one user | *Entra → Sign-in logs* → failure → *Conditional Access* tab | CA005 **Failure**; *Device: not compliant, not hybrid-joined* | The new policy blocks |
| 3 | What changed | *Audit logs* → *Update conditional access policy* | CA005 state report-only → enabled, Friday 16:40 | Change without the waiting period |
| 4 | Report-only results that were ignored | *Sign-in logs* → *Report-only* → CA005 | "Would have failed" for most sign-ins since day 1 | The warning was there |
| 5 | Device state | `dsregcmd /status` on a laptop | `AzureAdJoined : NO`, `DomainJoined : YES` | Hybrid join never completed ([SC-WIN-004](../windows/sc-win-004-not-hybrid-joined.md)) |
| 6 | Can IT still administer? | `adm-` account sign-in | Works (admin account not in `GG_All_Staff`); break-glass excluded anyway | No tenant lockout |

## 5. Root cause

A device-based policy was enforced before the devices it relies on were
registered: the report-only data that showed the failure was not reviewed.

## 6. Resolution

1. Immediate: set CA005 back to **report-only** (P1 workaround, 2 minutes), tell the users.
2. Fix the cause: device OU in the sync scope, wait for hybrid join; enrol in Intune.
3. Re-enable only when the report-only view shows zero "would fail" for staff laptops for a full working week.

## 7. Verification

Users open Outlook; sign-in logs show CA005 *Success* (hybrid-joined) for every laptop; the what-if case CT01 still passes.

## 8. Prevention

- The rollout table in [entra-id/README.md](../../05-microsoft-365/entra-id/README.md#rollout-report-only-first) is a change-record checklist: report-only results reviewed and attached before *On*.
- Policies are created from the repository (report-only by default) – nobody edits them in the portal.
- Break-glass exclusion and the separate admin accounts mean IT can always undo.

## 9. Skills practised

- Reading the Conditional Access tab of a failed sign-in
- Report-only mode as a safety net – and why it only works if someone reads it
- Fast, reversible incident workaround vs root-cause fix
