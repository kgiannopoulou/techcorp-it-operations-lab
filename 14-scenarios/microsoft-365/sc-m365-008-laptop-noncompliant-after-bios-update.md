# SC-M365-008: Teams works on the phone but not on the laptop

| Field | Value |
|---|---|
| Scenario ID | SC-M365-008 |
| Category | Microsoft 365 – devices (Intune) |
| Difficulty | ⭐⭐ |
| Priority (if real) | P3 – one user, phone workaround |
| Status | Designed – not yet performed in the lab tenant |
| Lab | Lab tenant + Windows 11 VM with vTPM |

## 1. The report

> *"Since yesterday Outlook and Teams on my laptop say my device doesn't meet the requirements. I didn't change anything!"* – Armin Arlert, Senior Software Developer

## 2. Environment / context

Armin's laptop is an Entra-joined refresh device (CA005 accepts it only if
**compliant**). The vendor tool installed a BIOS update the day before.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

`Suspend-BitLocker -MountPoint C: -RebootCount 0` (what BIOS updaters do),
then wait for the next compliance check-in.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Which policy blocks | Sign-in log → Conditional Access tab | CA005 failure – device *not compliant* | Device, not account |
| 2 | Which setting | Intune → Devices → laptop → *Device compliance* (or Company Portal → *Check status*) | *Require BitLocker: Not compliant* | Encryption state |
| 3 | On the laptop | `manage-bde -status C:` | *Protection Off*, conversion 100 % | Suspended, not decrypted |
| 4 | Why | Event log *BitLocker-API*; vendor update history | Suspended by the BIOS update, `RebootCount 0` = until resumed | Known pattern ([SC-HW-001](../hardware/sc-hw-001-bitlocker-recovery-after-bios-update.md)) |

## 5. Root cause

BitLocker protection was suspended indefinitely by the firmware update and
never resumed, so Device Health Attestation reports it off and the device
falls out of compliance after the 1-day grace period.

## 6. Resolution

`Resume-BitLocker -MountPoint C:` → Company Portal → *Check status* (forces a
check-in) → compliant within minutes → Outlook/Teams sign in.

## 7. Verification

`manage-bde -status` *Protection On*; Intune *Compliant*; CA005 *Success* in the sign-in log.

## 8. Prevention

- Firmware updates through Windows Update (drivers and firmware) use `RebootCount 1`; vendor tools only by IT.
- The daily non-compliant device list is part of the morning check (M12 maintenance calendar).

## 9. Skills practised

- Following a block from Conditional Access to the exact compliance setting
- BitLocker suspend vs decrypt
- Forcing an Intune check-in
