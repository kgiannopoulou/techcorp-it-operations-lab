# 14 – Scenarios

**Status:** 🟡 55 scenarios + the capstone week (Milestones 4–13) – 6 network scenarios **solved** in the emulated container lab, 3 simulated against real script output (Conditional Access what-if, holiday calendar, licence demand), the rest designed and awaiting the VirtualBox lab and the lab tenant

Practical problems I am given (or inject into the lab), investigate and solve –
the troubleshooting evidence of this repository. Each one uses the
[scenario template](../15-documentation/templates/scenario-template.md) and is
listed in **[scenario-index.md](scenario-index.md)**.

| Folder | Scenarios |
|---|---|
| [networking/](networking/) | SC-NET-001 … SC-NET-008: trunk allowed list, native VLAN mismatch, visitor on staff VLAN, wrong DNS option, BPDU guard, guest DHCP pool exhausted, file-server alias typo, NAT rule lost (001, 003, 004, 006–008 solved in the [container lab](../02-network-infrastructure/container-lab/README.md)) |
| [hardware/](hardware/) | SC-HW-001 … SC-HW-002: BitLocker recovery after a BIOS update, dock with one monitor |
| [windows/](windows/) | SC-WIN-001 … SC-WIN-004: domain join DNS, GPO security filtering (MS16-072), user GPO on a computer OU, laptops not hybrid joined |
| [accounts/](accounts/) | SC-ACC-001 … SC-ACC-004: lockout source, stale Kerberos token, traverse vs list, AD Recycle Bin |
| [microsoft-365/](microsoft-365/) | SC-M365-001 … SC-M365-009: usage location, scan-to-e-mail connector, leaver out of sync scope, dynamic team rule, shared mailbox auto-mapping; M7: Conditional Access enforced too early, MFA prompt the user did not start, non-compliant laptop after a BIOS update, blocked on a client trip |
| [security/](security/) | SC-SEC-001 … SC-SEC-006: password-expiry phish with attacker inbox rule, password spray from a test container, ASR blocks a Finance macro, laptop stolen (GDPR), ransomware on the Sales share, Domain Admins at 02:13 |
| [infrastructure/](infrastructure/) | SC-INF-001: Kerberos clock skew on a DC · more in Phases 10–11 |
| [backup/](backup/) | SC-BCK-001 … SC-BCK-006: saved-over workbook, green job with an empty restore, DC that will not boot (rebuild, not restore), silent offsite-copy failure, backups encrypted too, Teams files past the recycle bin |
| [helpdesk/](helpdesk/) | SC-HD-001 … SC-HD-005: one outage / fourteen tickets, SLA report at 60 %, urgent reset by phone (vishing), SLA due on a holiday, manager wants P1 |
| [operations/](operations/) | SC-OPS-001 … SC-OPS-005: monitor on the host that died, alert tickets after a rename, missing holidays for next year, new starter without a licence, laptop out of warranty |
| [capstone/](capstone/) | SC-CAP-001: the first year at TechCorp replayed as one scenario week through the helpdesk |
| [automation/](automation/) | SC-PS-001 … SC-PS-005: scheduled task blocked by Mark of the Web, logon name not re-used, leaver script safety stop, stale report exposing broken replication, clean-up task with an empty path |
