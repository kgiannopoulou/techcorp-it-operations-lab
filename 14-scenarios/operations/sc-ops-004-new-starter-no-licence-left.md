# SC-OPS-004: New starter – "no licences available"

| Field | Value |
|---|---|
| Scenario ID | SC-OPS-004 |
| Category | Asset management – licences |
| Difficulty | ⭐ |
| Priority (if real) | P3 – one new starter, day 1 |
| Status | Simulated – licence check with a 21st employee, run 2026-12-07 (`Test-TcLicenceCompliance`) |
| Lab | Repository scripts |

## 1. The report

Monday 09:00, Jean (Sales & Marketing Manager): *"Floch started today – his
account works but Outlook says he has no licence."*

## 2. Environment / context

TechCorp bought exactly 20 Microsoft 365 Business Premium licences (one per
employee, [licence register](../../11-it-asset-management/software-licenses/software-licenses.csv)).
Group-based licensing assigns them through `LIC_M365_BusinessPremium`.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – what goes wrong</summary>

HR's new-starter form arrived on Friday; the account was created, but nobody
bought a 21st licence. The group assignment fails with *"not enough licences"*.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Licence state of the user | Entra → Users → Licences | Business Premium *Error: count violation* | No free licence |
| 2 | Everything a 21st person needs | Licence check with the new employee row | FAIL for LIC-01, LIC-03, LIC-05, LIC-06 | Four products, not one |

Actual output with a 21st employee (2026-12-07):

```text
LIC-01 Microsoft 365 Business Premium          FAIL   under-licensed: 20 purchased, 21 needed
LIC-03 Windows Server 2025 User CAL            FAIL   under-licensed: 20 purchased, 21 needed
LIC-05 Microsoft 365 backup (third-party SaaS) FAIL   under-licensed: 20 purchased, 21 needed
LIC-06 Business password manager               FAIL   under-licensed: 20 purchased, 21 needed
```

## 5. Root cause

Onboarding started IT work without a licence step – per-user costs grow with
headcount.

## 6. Resolution

Operations Manager approves; buy one more of each (M365 admin center →
Billing; vendors for the others); update `Purchased` in the register; the
group assignment retries automatically.

## 7. Verification

Licence report all PASS; Floch opens Outlook.

## 8. Prevention

- Onboarding checklist: licence check when HR sends the form (5 working days ahead).
- Monthly licence report (MT-M03) – the next starter would have been seen in time.

## 9. Skills practised

- Licence demand per metric · Group-based licensing errors
