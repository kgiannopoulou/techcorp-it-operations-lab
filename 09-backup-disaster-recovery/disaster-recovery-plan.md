# Disaster Recovery Plan

| Field | Value |
|---|---|
| Document ID | BCK-PRC-002 |
| Owner | IT Specialist (Eren Yeager) |
| Approved by | CEO (Erwin Smith) · Operations Manager (Hange Zoe) |
| Status | Designed – Milestone 10; tabletop DR-TT-01 planned |
| Last reviewed | 2026-12-01 |
| Requirements | BR-19 (99.5 % availability), BR-21, BR-22, BR-23 (power), BR-24, BR-32 (one IT person) |

## 1. When this plan is used

A **disaster** is anything that stops a whole service for longer than its
normal fix: a server or the Hyper-V host is gone, the comms room is unusable,
ransomware has hit more than one machine, or Microsoft 365 data is lost
beyond the recycle bins. Single files and folders are a normal ticket
([RP-01](recovery-procedures/rp-01-file-and-folder-restore.md)).

The IT Specialist **declares** a disaster together with the Operations
Manager. From then on: one person leads, the others get updates every hour
(Teams on phones – Microsoft 365 does not depend on the office).

## 2. Recovery objectives

| Service | Depends on | RPO | RTO | Notes |
|---|---|---|---|---|
| E-mail, Teams, OneDrive, SharePoint | Microsoft 365, internet | 24 h (BJ-08/09) | **Works during an office disaster** | Staff work from home / 4G (BR-25) |
| Sign-in to laptops | Cached credentials; later a DC | – | 1 business day | Cached logon keeps laptops usable without a DC |
| Internet and VLANs in the office | TC-FW01, TC-SW01 | 168 h (config) | 2 h | Config restore; spare: lab pfSense VM on a laptop |
| Department shares (TC-FS01) | TC-HV01, TC-DC0x, TC-NAS01 | 24 h – in practice ≤ 4 h | 4 h (files) / 1 business day (server) | BR-21 / BR-22 |
| Active Directory | One healthy DC | 24 h | 1 business day | Rebuild preferred over restore |
| Entra Connect sync | TC-SYNC01 | 24 h | 1 business day | Cloud sign-in keeps working while sync is down (PHS) |

## 3. Recovery order

Dependencies decide the order – restoring the file server before there is a
domain controller and a network gives a server nobody can log on to.

```mermaid
flowchart TD
    A[1. Declare, contain<br/>PB-04 if ransomware] --> B[2. Network<br/>TC-FW01 + TC-SW01 configs · RP-05]
    B --> C[3. Hyper-V host or replacement<br/>RP-02]
    C --> D[4. First domain controller<br/>restore TC-DC01 or rebuild · RP-03]
    D --> E[5. File server TC-FS01<br/>VM image or shares from BJ-04 · RP-02 / RP-01]
    E --> F[6. TC-SYNC01, print, second DC]
    F --> G[7. Verify with the scripts<br/>Test-TechCorpAd · Test-TechCorpNetwork · daily check]
    G --> H[8. Report + lessons learned<br/>16-reports/incidents]
```

## 4. Disaster scenarios

| Scenario | Runbook | First hour | Back to normal |
|---|---|---|---|
| One VM does not boot | [RP-02](recovery-procedures/rp-02-virtual-machine-and-host-restore.md) | Restore last night's image as a new VM | Same day |
| TC-HV01 host failure | [RP-02](recovery-procedures/rp-02-virtual-machine-and-host-restore.md) | NBD hardware call; meanwhile restore DC01 + FS01 to the spare/loan server or the lab PC | Next business day |
| Domain controller lost / AD damaged | [RP-03](recovery-procedures/rp-03-active-directory-recovery.md) | Check the other DC; seize roles; or Recycle Bin / authoritative restore | Same day |
| Microsoft 365 data deleted or encrypted | [RP-04](recovery-procedures/rp-04-microsoft-365-restore.md) | Native restore if ≤ 30/93 days, else backup service | Same day |
| Firewall / switch dead or misconfigured | [RP-05](recovery-procedures/rp-05-network-configuration-restore.md) | Restore config; failover to 4G | 2 h (spare) / NBD (hardware) |
| **Ransomware** on servers and/or the NAS | [RP-06](recovery-procedures/rp-06-ransomware-and-site-recovery.md) + [PB-04](../08-cybersecurity/incident-response/playbooks/pb-04-ransomware.md) | Isolate, preserve evidence, find the last clean point | 1–3 business days |
| **Site loss** (fire, flood, theft of the rack) | [RP-06](recovery-procedures/rp-06-ransomware-and-site-recovery.md) | Everyone works on Microsoft 365 from home; order hardware; restore from offsite | 3–5 business days for the file server* |

\* The BR-22 "1 business day" covers a failed server, not the loss of the
whole comms room: replacement hardware has to be delivered first. Accepted by
the CEO as a known risk (BR-32: no second site for 20 people).

## 5. How long does a restore from the cloud take?

Measured restore drills ([16-reports/backup](../16-reports/backup/)) prove the
procedure on a few MB. For the real volume the internet line decides:

| Data | Size (est.) | At ~80 MB/s (1 Gbit/s fibre, realistic) | At 4G failover (~5 MB/s) |
|---|---:|---:|---:|
| Department shares (BJ-04) | 300 GB | ≈ 1 h 05 min | ≈ 17 h |
| TC-DC01 image | 40 GB used | ≈ 10 min | ≈ 2 h 15 min |
| TC-FS01 image (OS + data) | 340 GB | ≈ 1 h 15 min | ≈ 19 h |
| Everything (BJ-01 … BJ-05) | ≈ 480 GB | ≈ 1 h 45 min | not realistic – wait for the fibre |

Restores from TC-NAS01 run at LAN speed (2 × 1 GbE LACP) and are the normal case.

## 6. Contacts and what is needed

| What | Where |
|---|---|
| Hardware support (server, NAS) – 3-year NBD | Vendor contract, [it-responsibilities.md](../00-company-overview/it-responsibilities.md) |
| Backup encryption key, NAS admin, cloud storage account | IT password vault + sealed envelope in the Operations Manager's safe |
| Break-glass Microsoft 365 accounts | Sealed envelope, [tenant-setup.md](../05-microsoft-365/tenant/tenant-setup.md) |
| DSRM password of the DCs | IT password vault |
| This plan, printed | Comms room door + Operations Manager's office (the wiki may be down) |

## 7. Testing this plan

| Test | When | Evidence |
|---|---|---|
| Automated restore drill (FS-01 … FS-06) | Every push (CI) + quarterly run recorded | [16-reports/backup](../16-reports/backup/) |
| Lab restore tests (FS-07 … FS-12) | One per quarter, rotating | [restore-test-log.csv](restore-testing/restore-test-log.csv) |
| **DR-TT-01** tabletop: "Monday 07:30, the comms room is flooded" | Once a year with the CEO and Operations Manager | Tabletop notes in `16-reports/` |

## Rollback

Not applicable – this plan is executed, not deployed. After every real use
or test, the lessons go into the plan, the runbooks and
[lessons learned](../15-documentation/lessons-learned/).
