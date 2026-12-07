# SC-OPS-005: Laptop dead – is it still under warranty?

| Field | Value |
|---|---|
| Scenario ID | SC-OPS-005 |
| Category | Asset management – hardware lifecycle |
| Difficulty | ⭐ |
| Priority (if real) | P3 – one user, loan laptop available |
| Status | Designed |
| Lab | – |

## 1. The report

Annie (Software Developer): *"My laptop won't turn on – only the power light
blinks orange three times."*

## 2. Environment / context

Laptops come with 3 years NBD on-site warranty; spare laptops are kept in
stock ([asset management](../../11-it-asset-management/README.md)). The
laptop is BitLocker-encrypted and Intune-managed; data lives in OneDrive and
on TC-FS01.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – what goes wrong</summary>

Mainboard failure in month 37 – one month after the warranty ended, because
nobody extended it in year 3 when the refresh was postponed.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Fault | Vendor LED code table, diagnostics | 3 × orange = mainboard | Hardware, not software |
| 2 | Warranty | `Get-TechCorpInventoryReport.ps1` (warranty end per asset) | Ended last month | Paid repair or replace |
| 3 | User impact | Spare in stock? | Yes – loan laptop | Annie works again in 30 min |

## 5. Root cause

The refresh plan said "extend the warranty in year 3 if refresh is deferred";
the deferral was decided, the extension was not bought.

## 6. Resolution

Loan laptop (Autopilot, 30 minutes, data from OneDrive); get a repair quote vs
replacement; disk kept and destroyed if the board is swapped (BR-12).

## 7. Verification

Annie works on the loan laptop; the asset record shows *In repair* / *Retired*.

## 8. Prevention

- Monthly inventory report (MT-M04) lists warranties ending in the next 90 days.
- MT-Y05 turns refresh deferrals into warranty-extension purchases.

## 9. Skills practised

- Hardware triage · Warranty / RMA process · Asset records
