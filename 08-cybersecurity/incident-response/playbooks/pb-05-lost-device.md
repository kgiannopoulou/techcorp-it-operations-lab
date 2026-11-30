# PB-05: Lost or Stolen Laptop or Phone

| Field | Value |
|---|---|
| Document ID | SEC-PRC-015 |
| Owner | IT Specialist |
| Status | Draft – Intune remote actions added in M7 |
| Last reviewed | 2026-11-30 |
| Default severity | SEV-3 (SEV-2 if BitLocker was off or the device was unlocked) |

**Trigger:** a user reports a lost or stolen laptop or phone – ask them to do
it **the same hour**, including at weekends (incident card: IT mobile).

## First 15 minutes

- [ ] Record: who, which device (asset tag from `hardware-inventory.csv`), where, when last seen, **was it locked/off?**, was anything written down with it (password, PIN)?
- [ ] **Encryption:** `Get-ADObject -Filter 'objectClass -eq "msFVE-RecoveryInformation"' -SearchBase (Get-ADComputer TC-LT-0xx).DistinguishedName` – a recovery key in AD = BitLocker was on (the GPO refuses to encrypt before escrow)
- [ ] Revoke the user's sessions (Entra → user → *Revoke sessions*) – tokens on the device stop working
- [ ] Entra → *Devices* → the laptop → **Disable** (stops device-based sign-in and the PRT)
- [ ] Password reset with the user on the phone if the device was unlocked, or a password was with it
- [ ] Phone with Outlook/Teams: Microsoft 365 admin center → user → *Sign out of all sessions*; remote wipe of the Outlook app data via Exchange (*Mobile devices → Wipe data*) (Intune selective wipe in M7)
- [ ] Defender for Business: note the last check-in time; if it comes online, isolate it

## Assess (GDPR)

| Situation | Risk | Action |
|---|---|---|
| BitLocker on, device off or locked, key only in AD | Unlikely to result in a risk | Breach register entry only (Art. 33(5)); no notification |
| BitLocker on, device **unlocked** or password with it | Possible risk | DPO advice; likely notify the authority within 72 h |
| No encryption (should not exist – SC-HW-001 / BitLocker GPO) | Risk | Notify within 72 h; Art. 34 if sensitive data |

## Recover

- [ ] Police report (theft) – needed for insurance
- [ ] Spare laptop from stock (`AssignedTo = Spare`), built per laptop-build.md; OneDrive restores the user's files
- [ ] `hardware-inventory.csv`: lost device → Status *Lost*, note the police reference; Defender / Entra / AD objects deleted after 30 days if not found
- [ ] Found again → do not reconnect; reimage before use

Related: [SC-SEC-004](../../../14-scenarios/security/sc-sec-004-laptop-lost-on-metro.md) · [BitLocker](../../../04-endpoint-management/windows-11/laptop-build.md)
