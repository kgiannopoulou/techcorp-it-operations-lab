# SC-SEC-003: "Excel says my month-end workbook was blocked by the organisation"

| Field | Value |
|---|---|
| Scenario ID | SC-SEC-003 |
| Category | Security – endpoint protection |
| Difficulty | ⭐⭐ |
| Priority (if real) | P2 – month-end close is blocked (Finance deadline) |
| Status | Designed – expected investigation written; **not yet performed in the lab** (evidence pending) |
| Lab | Lab laptop with Office, `C-AllComputers-Defender` with the ASR rules in Block |

## 1. The report

> *"Since this week my MonthEnd-Close workbook shows a security message and the macro does nothing. It worked last month. We close the books on Friday."* – Nile Dok, Accountant

## 2. Environment / context

The ASR rules moved from Audit to Block on Monday (endpoint-protection.md §4,
phase 3). The workbook is on `T:` (`\\corp.techcorp.example\dfs\Departments\Finance\Month-End`).

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

A test workbook with a VBA module that declares a Windows API function
(`Private Declare PtrSafe Function GetUserNameA Lib "advapi32.dll" ...`) to
write the user name into the report, and `Sleep` from `kernel32` between
steps. ASR rule *Block Win32 API calls from Office macros* in Block.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | What blocked it? | Event Viewer → *Windows Defender/Operational*, event **1121**; or the daily review (*AsrBlock*) | Rule `92e97fa1-…` = *Block Win32 API calls from Office macros*, path = the workbook | ASR, not antivirus |
| 2 | Was it in audit before? | Events 1122 during the audit phase | Present – the review missed it | Process gap in phase 2 |
| 3 | What does the macro call? | VBA editor → `Declare` statements | `GetUserNameA`, `Sleep` | Convenience, not necessity |

## 5. Root cause

A legitimate macro uses two Windows API calls for things VBA can do itself,
and the audit-phase detection was not reviewed before switching to Block.

## 6. Resolution

1. **Fix the macro, not the rule:** `Environ("USERNAME")` instead of `GetUserNameA`; `Application.Wait Now + TimeValue("0:00:01")` instead of `Sleep`. Nile tests the close on a copy.
2. Rule stays in Block for everyone; no exclusion needed (asr-rules.csv notes SC-SEC-003).
3. If a rewrite were impossible before Friday: a per-rule exclusion for that one file, with a change record and an expiry date in the *Exceptions* column – never the rule off.

## 7. Verification

The workbook runs; no new 1121 on TC-LT-004; `Test-TechCorpHardening.ps1`
still PASS for ASR-92E97FA1.

## 8. Prevention

Phase 2 of the ASR rollout now has a checklist item: every 1122 event is
explained and assigned before a rule goes to Block.

## 9. Skills practised

- ASR event IDs 1121/1122 and rule GUIDs
- Choosing the smallest fix: change the process before weakening a control

## 10. Related

- [endpoint-protection.md §4](../../08-cybersecurity/endpoint-protection/endpoint-protection.md#4-attack-surface-reduction-rules) · [asr-rules.csv](../../08-cybersecurity/endpoint-protection/asr-rules.csv) · PB-03
