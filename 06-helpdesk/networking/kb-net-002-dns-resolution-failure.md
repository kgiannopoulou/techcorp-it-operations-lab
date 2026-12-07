# KB NET-002: DNS Resolution Failure

| Field | Value |
|---|---|
| Document ID | HD-KB-NET-002 |
| Category | Network |
| Typical priority | P3 one user · P2 a VLAN or the S: drive for everyone (AD DNS) |
| Applies to | Office clients (DNS = TC-DC01 10.10.30.11, TC-DC02 10.10.30.12), guest VLAN (firewall resolver) |
| Related | [dns-design.md](../../02-network-infrastructure/dns/dns-design.md) · [SC-NET-004](../../14-scenarios/networking/sc-net-004-internet-by-ip-not-by-name.md) · [SC-WIN-001](../../14-scenarios/windows/sc-win-001-domain-join-fails-dns.md) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"Websites say DNS_PROBE_FINISHED_NXDOMAIN / 'server not found', but my
> Teams call kept working."* – or: *"S: drive: the network path was not found."*

The tell-tale sign: **things that connect by IP work, things that need a
name do not.**

## 2. Questions to ask

| Question | Why |
|---|---|
| Which names fail – websites, the S: drive, both? | Public names → resolver/forwarder; internal names → AD DNS |
| Everyone or just you? Office or home? | Scope; at home the DCs are not reachable without VPN (expected) |
| Did it start after a restart or a network change this morning? | New DHCP lease = new (maybe wrong) DNS server |

## 3. First checks

1. `ipconfig /all` – which **DNS servers** did the laptop get? Office staff must have 10.10.30.11 and 10.10.30.12 (guests: 10.10.50.1).
2. Ping a public IP (1.1.1.1) – works? Then routing is fine; it is DNS.
3. Resolve an internal and a public name **against each DNS server directly** (below).

## 4. Diagnostic commands

```powershell
ipconfig /all | Select-String 'DNS Servers' -Context 0,1
Resolve-DnsName www.microsoft.com                               # what the client gets
Resolve-DnsName www.microsoft.com -Server 10.10.30.11           # ask DC01 directly (forwarder to the internet)
Resolve-DnsName tc-fs01.corp.techcorp.example -Server 10.10.30.11   # internal zone
Resolve-DnsName _ldap._tcp.dc._msdcs.corp.techcorp.example -Type SRV   # can the laptop find a DC?
Get-DnsClientCache | Where-Object Entry -match 'microsoft' | Select-Object -First 3   # stale cached answer?
```

| Result | Meaning |
|---|---|
| DNS server is not .11/.12 (e.g. a typo like 10.10.30.99, or a public DNS) | Wrong DHCP option 6 or a manual setting – [SC-NET-004](../../14-scenarios/networking/sc-net-004-internet-by-ip-not-by-name.md) |
| Direct query to DC01 fails for public names, works for internal | DC forwarder to the firewall broken / firewall resolver down |
| Internal names fail, public work | AD DNS zone / DC problem, or the client uses a public resolver |
| Direct queries work, client's own fails | Client cache / hosts file / VPN DNS settings |
| SRV record not found | Domain logon and GPO will fail too – treat as P2 |

## 5. Possible root causes

Wrong DNS server in the DHCP scope · manually set DNS on the adapter (e.g.
8.8.8.8 from a home "fix") · DC DNS service stopped · forwarder misconfigured ·
firewall blocks UDP/TCP 53 from the DCs · stale negative cache entry ·
`hosts` file entry · split-tunnel VPN without office DNS.

## 6. Confirmed solutions

| Cause | Fix |
|---|---|
| Wrong scope option | Correct option 6 in the DHCP scope ([dhcp-configuration.md](../../02-network-infrastructure/dhcp/dhcp-configuration.md)); clients: `ipconfig /renew` |
| Manual DNS on the adapter | Set back to *Automatic (DHCP)* (`Set-DnsClientServerAddress -InterfaceAlias Ethernet -ResetServerAddresses`) |
| Stale cache | `ipconfig /flushdns` (also `Clear-DnsClientCache`) |
| DNS service on a DC | `Get-Service DNS -ComputerName TC-DC01`; restart; check event log *DNS Server*; clients keep working via DC02 meanwhile |
| Forwarder | DNS Manager → server → *Forwarders* = firewall resolver; test with `Resolve-DnsName -Server` |

## 7. Verification

`Resolve-DnsName www.microsoft.com` and `Resolve-DnsName tc-fs01.corp.techcorp.example`
both answer on the user's laptop; the browser opens a site; S: reconnects.

## 8. Escalation

Both DCs fail to resolve → P2 at least (domain logons, file shares, printing
will follow): check the DCs with `Get-TechCorpServerHealth.ps1`, follow
[RP-03 Active Directory](../../09-backup-disaster-recovery/recovery-procedures/rp-03-active-directory-recovery.md) if a DC is damaged.
Public resolution fails for everyone and the firewall cannot resolve either →
ISP / upstream resolver.
