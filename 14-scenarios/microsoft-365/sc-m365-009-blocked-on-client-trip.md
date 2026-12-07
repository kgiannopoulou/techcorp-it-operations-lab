# SC-M365-009: Account executive blocked at a client in New York

| Field | Value |
|---|---|
| Scenario ID | SC-M365-009 |
| Category | Microsoft 365 – identity |
| Difficulty | ⭐ |
| Priority (if real) | P2 – user abroad cannot work, client meeting today |
| Status | **Simulated** – CA004 decision reproduced by the what-if model (cases CT04 and the travel-exception unit test); lab tenant replay pending |
| Lab | What-if model now; lab tenant What If tool later |

## 1. The report

> *"I'm at the client in New York and I can't open my presentation from OneDrive – it says I'm not allowed to sign in from here."* – Connie Springer, Account Executive (phoned from the hotel)

## 2. Environment / context

CA004 blocks sign-ins from outside the office and the EU/EEA. Business trips
outside Europe need an approved, time-boxed exception (group
`CA-Exception-TravelOutsideEEA`). Nobody asked for one.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

Lab: sign in through a VPN exit in the US. Model: case CT04 in
[ca-test-cases.csv](../../05-microsoft-365/entra-id/ca-test-cases.csv).

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Sign-in log | Failure 53003, *Blocked by Conditional Access*, CA004, location US | CA004 | Location policy, working as designed |
| 2 | Is it really Connie? | Call back on the number in the HR record; her manager confirms the trip | Yes | Not an attack |
| 3 | What-if | `Test-TechCorpConditionalAccess.ps1` → CT04 *Block → Denied* | Same decision | Design and reality agree |

## 5. Root cause

A legitimate trip outside the allowed countries without the exception the
process requires.

## 6. Resolution

1. Manager (Jean Kirstein) approves in the ticket; IT adds Connie to `CA-Exception-TravelOutsideEEA` **with an end date** in the ticket (return day + 1).
2. She signs in (MFA + compliant laptop still required).
3. On the end date: removed from the group; the access review lists any member left in it.

## 7. Verification

Sign-in succeeds with CA004 *Not applied*; the group is empty again after the trip.
In the model: the unit test *"lets a member of the travel exception group sign in from outside the EU/EEA"* passes.

## 8. Prevention

- Travel request form gets a "countries outside EU/EEA" field → exception created before the trip ([request forms](../../06-helpdesk/ticket-templates/request-forms.md)).
- Phone check on identity before any exception – a "traveller" asking for one is a classic social-engineering line.

## 9. Skills practised

- Reading error 53003 and the policy that caused it
- Time-boxed exceptions instead of weakening a policy
- Verifying identity before granting access
