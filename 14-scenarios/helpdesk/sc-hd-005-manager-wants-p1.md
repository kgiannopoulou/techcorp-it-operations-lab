# SC-HD-005: "My ticket is a P1 – I'm a manager"

| Field | Value |
|---|---|
| Scenario ID | SC-HD-005 |
| Category | Helpdesk process – prioritisation and escalation |
| Difficulty | ⭐ |
| Priority (if real) | P3 (requested: P1) |
| Status | Designed – role-play; **not yet performed** |
| Lab | Zammad lab stack; impact × urgency matrix (`Get-TcPriority`, unit-tested) |

## 1. The report

> *"My second monitor has been flickering since this morning. I'm a manager,
> so please treat this as P1 – I have a client presentation on Thursday."* –
> Jean Kirstein, Sales & Marketing Manager

## 2. Environment / context

Same morning: an open P2 – the Finance share is unavailable for three people.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – the setup</summary>

Two tickets arrive together: Jean's monitor (requested P1) and Finance's
share (P2). Role-play the conversation with Jean.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Impact | Who is affected? | One person | Impact = User |
| 2 | Urgency | Can Jean work? Workaround? | Yes – laptop screen / another desk | Urgency = Medium |
| 3 | Matrix | `Get-TcPriority -Impact User -Urgency Medium` | **P3** | Not P1; due in 4 business hours |
| 4 | The real deadline | Presentation date | Thursday – 2 days | Can be met inside P3 |

## 5. Root cause

Priority confused with the importance of the person. The matrix measures the
business impact, not the job title.

## 6. Resolution

Explain the priority in one sentence and give a time: *"It's a P3 – I'll be
at your desk by 14:00, and you'll have a working second screen well before
Thursday."* Offer the spare monitor now. Work the Finance P2 first. If Jean
disagrees, escalate hierarchically to the Operations Manager
([ticketing process §8](../../06-helpdesk/ticketing-process/ticketing-process.md#8-escalation)).

## 7. Verification

Both tickets closed within their SLAs; Jean confirms the monitor works before
Thursday.

## 8. Prevention

The priority table and examples are in the IT service catalogue every
employee receives at onboarding; managers hear it in the IT induction.

## 9. Skills practised

- Applying the priority matrix consistently · Managing expectations with a time, not a refusal · Hierarchical escalation
