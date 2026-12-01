# RP-05: Firewall and Switch Configuration Restore

| Field | Value |
|---|---|
| Runbook ID | RP-05 |
| Covers | FS-12 firewall configuration lost · bad change · replacement appliance or switch |
| Backup jobs | BJ-10 (pfSense `config.xml`), BJ-11 (TC-SW01 running-config) |
| Target | RTO ≤ 2 h with working hardware |
| Runs on | Laptop on the MGMT VLAN (port 1 / console cable) |
| Status | Designed – lab run pending (pfSense VM + Packet Tracer) |

## 1. Firewall (TC-FW01, pfSense)

Config backups are **encrypted** (they contain password hashes, VPN keys,
certificates – `.gitignore` keeps `config*.xml` out of git) and live on
`\\TC-NAS01\config-drop\firewall\` plus Netgate's AutoConfigBackup.

1. If the GUI is reachable: *Diagnostics → Backup & Restore → Restore
   Backup* → choose the file from before the change → enter the encryption
   password (vault) → *Restore*. The firewall reboots.
2. Factory-reset / replaced appliance: console → assign WAN/LAN interfaces →
   from a laptop on LAN, GUI with the default credentials → restore as in 1.
   Interface names on new hardware may differ – map them when asked.
3. While it is down: the office has no internet and no inter-VLAN routing;
   Microsoft 365 still works on phones / 4G hotspots.

## 2. Switch (TC-SW01)

```text
! known-good config on flash (kept before every change - switch-configuration.md)
configure replace flash:backup-20270311.cfg
! or from the NAS copy
copy scp://netbackup@10.10.30.30/tc-sw01/tc-sw01-20270311.cfg running-config
copy running-config startup-config
```

On a replacement switch: same model or the CLI from
[tc-sw01.cfg](../../02-network-infrastructure/switching/tc-sw01.cfg) – it is
generated from `switch-port-plan.csv` and is always current in git.

## 3. Verification

```powershell
.\Test-TechCorpNetwork.ps1      # from a staff and a guest port: policy as designed
.\Test-TechCorpServicePort.ps1  # every server and printer answers
```

And: an AP on each floor broadcasts, the 4G failover still triggers
(pull the fibre for 1 minute).

## Rollback

Keep the export taken **before** the restore (*Download configuration*) – if
the restored config is older than expected, roll forward to it.

Related: [firewall-rules.md](../../02-network-infrastructure/firewall/firewall-rules.md) · [switch-configuration.md](../../02-network-infrastructure/switching/switch-configuration.md)
