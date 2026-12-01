# 14 – Scenarios

**Status:** 🟡 Started – 38 scenarios designed (Milestones 4–6 and 8–10), none solved in the lab yet

Practical problems I am given (or inject into the lab), investigate and solve –
the troubleshooting evidence of this repository. Each one uses the
[scenario template](../15-documentation/templates/scenario-template.md) and is
listed in **[scenario-index.md](scenario-index.md)**.

| Folder | Scenarios |
|---|---|
| [networking/](networking/) | SC-NET-001 … SC-NET-005: trunk allowed list, native VLAN mismatch, visitor on staff VLAN, wrong DNS option, BPDU guard |
| [hardware/](hardware/) | SC-HW-001 … SC-HW-002: BitLocker recovery after a BIOS update, dock with one monitor |
| [windows/](windows/) | SC-WIN-001 … SC-WIN-004: domain join DNS, GPO security filtering (MS16-072), user GPO on a computer OU, laptops not hybrid joined |
| [accounts/](accounts/) | SC-ACC-001 … SC-ACC-004: lockout source, stale Kerberos token, traverse vs list, AD Recycle Bin |
| [microsoft-365/](microsoft-365/) | SC-M365-001 … SC-M365-005: usage location, scan-to-e-mail connector, leaver out of sync scope, dynamic team rule, shared mailbox auto-mapping |
| [security/](security/) | SC-SEC-001 … SC-SEC-006: password-expiry phish with attacker inbox rule, password spray from a test container, ASR blocks a Finance macro, laptop stolen (GDPR), ransomware on the Sales share, Domain Admins at 02:13 |
| [infrastructure/](infrastructure/) | SC-INF-001: Kerberos clock skew on a DC · more in Phases 10–11 |
| [backup/](backup/) | SC-BCK-001 … SC-BCK-006: saved-over workbook, green job with an empty restore, DC that will not boot (rebuild, not restore), silent offsite-copy failure, backups encrypted too, Teams files past the recycle bin |
| [automation/](automation/) | SC-PS-001 … SC-PS-005: scheduled task blocked by Mark of the Web, logon name not re-used, leaver script safety stop, stale report exposing broken replication, clean-up task with an empty path |
