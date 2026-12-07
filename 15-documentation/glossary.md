# Glossary

| Field | Value |
|---|---|
| Document ID | DOC-REF-001 |
| Owner | IT Specialist |
| Status | Living document – grows with every phase |
| Last reviewed | 2026-12-07 |

| Term | Meaning |
|---|---|
| **3-2-1 backup** | 3 copies of data, on 2 different media, 1 offsite |
| **3-2-1-1-0** | 3-2-1 plus 1 immutable or offline copy and 0 errors after verification (restore-tested) |
| **ABE** | Access-based enumeration – a share only lists the folders and files the user can open |
| **AD DS** | Active Directory Domain Services – Microsoft's on-prem directory for users, computers and Group Policy |
| **App protection policy (MAM)** | Intune rules for company data inside apps (Outlook, Teams) on a device that is not enrolled – copy/paste limits, PIN, selective wipe of company data only |
| **AUP** | Acceptable Use Policy – what staff may do with company accounts, devices and data; signed by every employee (POL-001, BR-29) |
| **Authoritative restore** | Restoring AD objects from a backup and marking them so replication overwrites the newer (deleted) state on the other DCs – `ntdsutil` in DSRM |
| **AGDLP** | Accounts → Global groups → Domain Local groups → Permissions; the recommended way to grant access in AD |
| **AP** | Wireless Access Point |
| **ASR rules** | Attack surface reduction – Defender rules that block behaviours malware uses (Office starting processes, scripts launching downloads, LSASS access); Audit, Warn or Block |
| **Autopilot** | Windows service that configures a new laptop from the cloud when the user first signs in |
| **BEC** | Business e-mail compromise – fraud by e-mail pretending to be a manager or supplier to get a payment; usually no link or attachment |
| **BitLocker** | Windows full-disk encryption, uses the TPM chip |
| **Break-glass account** | Emergency cloud admin account excluded from normal controls, used only if normal admin access fails |
| **Bypass traverse checking** | Windows user right (Everyone by default) that lets a user open a deep path without access to the folders above it |
| **CAL** | Client Access Licence – required for each user accessing Windows Server |
| **Capex / Opex** | Capital expenditure (one-off purchases) / operating expenditure (recurring costs) |
| **Change record** | The written what / why / risk / test / rollback / result of a normal or emergency change, ID `<AREA>-CHG-NNN` (POL-PRC-004) |
| **Compliance policy** | Intune rules a device must meet (encryption, OS version, Defender) – Conditional Access can require a compliant device |
| **Conditional Access** | Entra ID policies that allow/block sign-in based on user, device, location and risk |
| **Data owner** | The manager who approves access to a department's data; IT grants it, the owner decides (POL-PRC-003) |
| **DC** | Domain Controller – server running AD DS |
| **Defang** | Rewriting a URL, address or IP so it cannot be clicked (`hxxps://evil[.]example`) before it goes into a ticket or report |
| **DFS-N** | Distributed File System Namespace – a single path (`\corp.techcorp.example\dfs`) in front of one or more file servers |
| **DHCP failover** | Two DHCP servers sharing a scope so leases continue if one fails |
| **DHCP relay** | A router/firewall forwarding DHCP broadcasts from a VLAN to a DHCP server in another subnet |
| **DKIM / SPF / DMARC** | DNS-published e-mail authentication: DKIM signs messages, SPF lists allowed senders, DMARC tells receivers what to do when both fail |
| **Drop** | A network cable run from the patch panel to a wall/floor outlet |
| **DSRM** | Directory Services Restore Mode – offline recovery mode of a DC, with its own password set at promotion |
| **Dynamic group** | Entra ID group whose members are calculated from a rule on user attributes, e.g. `user.department -eq "Finance"` |
| **EDR** | Endpoint Detection and Response – behaviour-based endpoint security (e.g. Defender for Business) |
| **EICAR test file** | A harmless standard string every antivirus detects – used to prove detection and alerting work without real malware |
| **Entra Connect** | Tool that synchronises on-prem AD users to Entra ID (hybrid identity) |
| **Entra ID** | Microsoft's cloud identity service (formerly Azure AD) |
| **FSMO** | Flexible Single Master Operation – five AD roles (schema, naming, PDC, RID, infrastructure) held by one DC each |
| **FSRM** | File Server Resource Manager – quotas, file screens and storage reports on Windows file servers |
| **gMSA** | Group Managed Service Account – a service account whose long password AD rotates automatically |
| **GPO** | Group Policy Object – a set of settings applied to users/computers in AD |
| **GPP** | Group Policy Preferences – GPO items such as drive maps and local groups, with item-level targeting |
| **GFS retention** | Grandfather-father-son: keep daily, weekly and monthly restore points for different lengths of time |
| **Group-based licensing** | Assigning Microsoft 365 licences to a group instead of to each user; nested members are not licensed |
| **Hot-desking** | Any employee can use any free desk |
| **HTML smuggling** | An `.htm` attachment that builds the malicious content inside the browser, past mail and URL filters |
| **Hybrid Entra join** | A device joined to on-prem AD and registered in Entra ID, so it gets GPOs and cloud single sign-on |
| **Hypercare** | Period of extra on-site support right after go-live |
| **iDRAC / iLO** | Out-of-band management controller in a server (Dell / HPE) |
| **Immutable backup / object lock** | A copy that cannot be changed or deleted by anyone until its lock date – the copy ransomware cannot reach |
| **Intune** | Microsoft's cloud device management (MDM) service |
| **IOC** | Indicator of compromise – a sender, domain, URL, IP, file name or hash to search for and block |
| **Kerberos** | Default AD authentication protocol – ticket based, fails if clocks differ by more than 5 minutes |
| **Known Folder Move (KFM)** | OneDrive feature that redirects Desktop, Documents and Pictures into OneDrive |
| **LACP** | Link Aggregation Control Protocol – bundles several cables into one logical link |
| **LAPS** | Local Administrator Password Solution – unique, rotated local admin password per device |
| **Least privilege** | Giving an account only the access its job needs, for only as long as it needs it |
| **Licence metric** | What a licence counts – per user, per device, per core, per VM; decides how demand grows (licence register) |
| **LSA protection** | Runs LSASS as a protected process so tools cannot read credentials from its memory (`RunAsPPL`) |
| **MFA** | Multi-factor authentication |
| **MoSCoW** | Prioritisation: Must, Should, Could, Won't |
| **MS16-072** | 2016 security update after which user GPOs are read with the computer's credentials – filtered GPOs need Authenticated Users: Read |
| **Named location** | An IP range or list of countries defined in Entra ID and used as a condition in Conditional Access |
| **NBD** | Next business day (warranty response) |
| **NTFS permissions** | File-system ACLs on folders and files – the real access control behind every TechCorp share |
| **ODT** | Office Deployment Tool – installs Microsoft 365 Apps from an XML configuration |
| **OU** | Organisational Unit – a container in AD used to apply GPOs and delegate admin |
| **Password spray** | Trying one or two common passwords against many accounts – stays under the lockout threshold, unlike brute force |
| **Patch Tuesday** | Microsoft's monthly security release, the second Tuesday of the month; TechCorp patches servers two days later (MT-M01) |
| **PDC emulator** | FSMO role holder that is the domain's time source and receives every password change and lockout first |
| **PHS** | Password hash synchronisation – Entra Connect syncs a hash of the AD password hash so users sign in to M365 with the same password |
| **PoE+** | Power over Ethernet (802.3at, up to 30 W per port) |
| **Protected Users** | Built-in AD group that disables NTLM, credential caching and delegation for its members |
| **PRT** | Primary Refresh Token – the Entra ID token on a joined Windows device that gives single sign-on to Microsoft 365 |
| **PSO** | Password Settings Object – a fine-grained password policy applied to specific groups |
| **RACI** | Responsible, Accountable, Consulted, Informed |
| **Recycle Bin (AD)** | Optional AD feature that restores deleted objects with all attributes and group memberships |
| **Report-only mode** | Conditional Access state in which a policy is evaluated and logged but not enforced – the safe way to test |
| **RMA** | Return merchandise authorisation – the vendor's warranty repair or replacement process |
| **Router-on-a-stick** | One router/firewall interface carrying several VLANs as tagged sub-interfaces |
| **RPO / RTO** | Recovery Point Objective (max data loss) / Recovery Time Objective (max downtime) |
| **SCP** | Service Connection Point – AD object that tells domain-joined devices which Entra tenant to register with |
| **Security defaults** | Free baseline in Entra ID that enforces MFA registration and blocks legacy authentication; replaced by Conditional Access |
| **SET** | Switch Embedded Teaming – Hyper-V NIC teaming |
| **Shared mailbox** | Mailbox without its own sign-in used by a team (support@); free up to 50 GB |
| **SLA** | Service Level Agreement – committed response/resolution times |
| **SRV record** | DNS record that tells clients which host offers a service, e.g. `_ldap._tcp.dc._msdcs` for domain controllers |
| **SSID** | Wi-Fi network name |
| **SYSVOL** | Folder replicated between DCs that holds GPO files and logon scripts |
| **Snapshot (backup)** | One restore point: the list of files and their hashes at a moment in time |
| **Tabletop exercise** | An incident walked through on paper by the people who would handle it, to test the plan without touching systems |
| **Tiering (admin)** | Separating admin accounts by what they control (Tier 0 identity, Tier 1 servers, Tier 2 workstations) so a stolen laptop credential cannot reach the domain |
| **Tombstone lifetime** | How long AD keeps deleted objects (180 days) – no DC may be restored from a backup older than this |
| **TPM** | Trusted Platform Module – security chip used by BitLocker and Windows Hello |
| **True-up** | Adjusting the number of licences bought to the number in use before a renewal (MT-Y06) |
| **Trunk** | A switch port carrying multiple VLANs with 802.1Q tags |
| **Update ring** | A group of devices receiving Windows updates with the same deferral and deadline – pilot first, then broad |
| **UPN** | User Principal Name – sign-in name in the form `user@domain` |
| **UPS** | Uninterruptible Power Supply |
| **Usage location** | Country set on a Microsoft 365 user; required before a licence can be assigned |
| **USN rollback** | Replication failure caused by restoring an old copy (snapshot) of a domain controller |
| **VLAN** | Virtual LAN – logical separation of a switch into isolated networks |
| **VLSM** | Variable Length Subnet Masking – subnets of different sizes from one block |
| **winget** | Windows Package Manager – command-line installer used for the software baseline |
| **Zammad** | Open-source helpdesk (ticketing) system used in the lab, run in Docker (M11) |
