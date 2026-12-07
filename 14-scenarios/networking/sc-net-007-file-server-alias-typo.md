# SC-NET-007: Nobody can open the S: drive and scans fail

| Field | Value |
|---|---|
| Scenario ID | SC-NET-007 |
| Category | Networking |
| Difficulty | ⭐⭐ |
| Priority (if real) | P2 – every department affected, workaround (OneDrive/Teams) exists |
| Status | **Solved – container lab (emulated)** 2026-11-27 · evidence: [lab-report.md](../../16-reports/network/lab-report.md#sc-net-007) · helpdesk ticket EX-05 #84006 ([exercise report](../../16-reports/helpdesk/exercise-report.md)) |
| Lab | [Container lab](../../02-network-infrastructure/container-lab/README.md) `--exercise SC-NET-007` |

## 1. The report

> *"S: says 'Windows cannot access \\corp.techcorp.example\dfs\Company'. And the printer says the scan-to-folder failed."* – Dot Pixis, Finance Manager

## 2. Environment / context

Yesterday evening a firewall change was made to add a new server to the
aliases. Internet, e-mail and Teams work.

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

The firewall alias `HOST_FS` was edited and now contains `10.10.30.21` instead of `10.10.30.20`.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Scope | Two departments + the printer | Everyone on STAFF and PRINTERS | Not a user or laptop problem |
| 2 | Port test from a laptop | `Test-NetConnection 10.10.30.20 -Port 445` (lab: `nc -w 2 10.10.30.20 445`) | Times out | Something drops it |
| 3 | Is the server up? Test from a network that may reach anything (MGMT / SERVERS) | Same test from the IT service port | **Open** | Server fine → the path (firewall) |
| 4 | Recent change | Change log / pfSense *Diagnostics → Backup & Restore → Config History* | Alias edited yesterday | Prime suspect |
| 5 | Alias | *Firewall → Aliases → HOST_FS* (lab: `nft list set inet tc HOST_FS`) | `10.10.30.21` | Root cause |

## 5. Root cause

A typo in the alias: rules STAFF 4 and PRINTERS 2 now allow SMB to a host
that doesn't exist, and the default-deny drops the traffic to the real server.

## 6. Resolution

Correct `HOST_FS` to `10.10.30.20`, apply, then on clients reconnect S: (or
`net use` / log off-on).

## 7. Verification

`Test-NetConnection 10.10.30.20 -Port 445` = True from STAFF and from the
printer VLAN (lab `SC7-FIXED`); re-run the verification matrix.

## 8. Prevention

- Aliases are the single place an IP lives – review alias changes like rule changes.
- After **any** firewall change: run the verification matrix (container lab in CI for the design, `Test-TechCorpNetwork.ps1` in the office).

## 9. Skills practised

- Splitting the problem: test from a network that has fewer restrictions to separate "server down" from "path blocked"
- Change history as a troubleshooting tool
