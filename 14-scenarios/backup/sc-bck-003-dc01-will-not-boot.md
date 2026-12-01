# SC-BCK-003: TC-DC01 does not boot after patch night – "just restore last night's backup?"

| Field | Value |
|---|---|
| Scenario ID | SC-BCK-003 |
| Category | Backup & recovery – Active Directory |
| Difficulty | ⭐⭐⭐ |
| Priority (if real) | P2 – TC-DC02 still serves logons |
| Status | Designed – **not yet performed in the lab** |
| Lab | TC-DC01, TC-DC02, TC-FS01 VMs; BJ-01 and BJ-06 (wbadmin) |

## 1. The report

> *"DC01 has been stuck at 'Preparing Windows' since the updates. Can't we restore it from last night? Logons work, but slowly."* – Hange Zoe, Operations Manager (08:10)

## 2. Environment / context

TC-DC01 holds all five FSMO roles and is the PDC time source; TC-DC02 is a
healthy second DC; DHCP hands out 10.10.30.11 then 10.10.30.12 as DNS.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

Detach the TC-DC01 system disk in VirtualBox (or delete
`\Windows\System32\config\SYSTEM` from WinPE).

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Is AD still working? | On TC-DC02: `dcdiag /q`, `repadmin /replsummary` | Only errors about DC01 | No AD restore needed |
| 2 | Who holds the roles? | `netdom query fsmo` | All on TC-DC01 | PDC and RID master unavailable |
| 3 | Restore or rebuild? | RP-03 §1 | One healthy DC | **Rebuild** – a restored DC01 is a day behind and needs care |
| 4 | Time | `w32tm /query /source` on clients | Falling back | Make DC02 the PDC time source |

## 5. Root cause

A failed update on the DC – no data problem: the directory lives on in TC-DC02.

## 6. Resolution

Seize the roles to TC-DC02 → metadata clean-up of TC-DC01 → DHCP DNS order
swapped → new TC-DC01 built and promoted → roles moved back. The VM image
(BJ-01) is **not** used; it is kept for the case where both DCs are lost.

## 7. Verification

`dcdiag` / `repadmin` clean on both DCs; `Test-TechCorpAd.ps1` PASS; clock
skew check (SC-INF-001) fine.

## 8. Prevention

- Patch the two DCs on **different nights** (DC02 first).
- Keep AD backups shorter than the tombstone lifetime – enforced in CI.

## 9. Skills practised

- When *not* to restore: multi-master replication is the first recovery tool
- FSMO seizure and metadata clean-up

## 10. Related

[RP-03](../../09-backup-disaster-recovery/recovery-procedures/rp-03-active-directory-recovery.md) · FS-07 · [SC-INF-001](../infrastructure/sc-inf-001-kerberos-clock-skew.md)
