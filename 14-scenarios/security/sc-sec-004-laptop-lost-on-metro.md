# SC-SEC-004: A laptop was stolen on the metro – do we have to tell the authority?

| Field | Value |
|---|---|
| Scenario ID | SC-SEC-004 |
| Category | Security – lost device / GDPR |
| Difficulty | ⭐⭐ |
| Priority (if real) | P2 – SEV-3 (SEV-2 if not encrypted) |
| Status | Designed – expected investigation written; **not yet performed in the lab** (evidence pending) |
| Lab | Lab laptop VM (BitLocker with vTPM), TC-DC01, lab tenant |

## 1. The report

> *"Someone took my bag on the metro at Omonia, laptop inside. It was in sleep mode. Sorry!"* – Reiner Braun, Account Executive (SMS to the IT mobile, Sunday 21:40)

## 2. Environment / context

TC-LT-010, Windows 11 Pro, BitLocker by GPO with the key escrowed to AD
before encryption (`C-Workstations-BitLocker`). Sales laptop: client
contacts in Outlook and OneDrive. Intune remote wipe is not available yet (M7).

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

Treat the lab laptop VM as "stolen": suspend it, then do every step from the
admin PC without touching the VM. Variant: remove the BitLocker escrow for
the VM in AD first, to practise the "cannot prove encryption" branch.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Was it encrypted? | `Get-ADObject` for `msFVE-RecoveryInformation` under TC-LT-010; Defender device page → *Security recommendations* / BitLocker status | Recovery key present, encryption reported | Data at rest protected |
| 2 | In what state? | Ask: sleep, Windows Hello PIN, nothing written down | Sleep + PIN | Memory attack theoretically possible, practically unlikely |
| 3 | Cut cloud access | Entra → revoke sessions; *Devices* → TC-LT-010 → **Disable** | Tokens and PRT unusable | Cloud data protected |
| 4 | Anything else in the bag? | Ask | No papers | – |

## 5. Root cause

Theft. The question is not technical but legal: is it a personal-data breach
that must be notified?

## 6. Resolution

1. PB-05: sessions revoked, device disabled in Entra, password reset with Reiner on the phone (Monday), Exchange mobile wipe of the phone not needed (phone not lost).
2. GDPR assessment with the DPO service: encrypted, locked, key not with the device → **unlikely to result in a risk** → entry in the breach register (Art. 33(5)), **no** notification to the authority, no letter to clients (Art. 34(3)(a)).
3. Police report for the insurance; spare laptop TC-LT-021 built and handed over Monday morning; OneDrive restores files; inventory row → *Lost*.

## 7. Verification

Sign-in logs: no use of Reiner's account from unknown devices for 14 days;
TC-LT-010 never checks in to Defender (or, if it does, is isolated at once).

## 8. Prevention

- M7: Intune remote wipe / retire; hibernate instead of sleep after 30 minutes on battery (BitLocker pre-boot state).
- Awareness: report the same hour, even on Sunday – it worked here.

## 9. Skills practised

- Proving encryption from AD escrow
- Entra device disable vs session revoke
- GDPR Art. 33/34 decision and the breach register

## 10. Related

- [PB-05](../../08-cybersecurity/incident-response/playbooks/pb-05-lost-device.md) · [incident-response-plan.md §7](../../08-cybersecurity/incident-response/incident-response-plan.md#7-legal-and-regulatory-gdpr) · SC-HW-001 (BitLocker recovery)
