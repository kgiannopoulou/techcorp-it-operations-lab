# KB M365-001: Outlook Won't Open

| Field | Value |
|---|---|
| Document ID | HD-KB-M365-001 |
| Category | E-mail & collaboration |
| Typical priority | P3 – Outlook on the web is the workaround; P2 for a whole department or the shared `support@` mailbox |
| Applies to | Microsoft 365 Apps (classic Outlook) and new Outlook on Windows 11, Exchange Online |
| Related | [exchange-online.md](../../05-microsoft-365/exchange-online/exchange-online.md) · [SC-M365-005 shared mailbox not in Outlook](../../14-scenarios/microsoft-365/sc-m365-005-shared-mailbox-not-in-outlook.md) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"Outlook is stuck on 'Loading profile'"*, *"Outlook closes straight away"*,
> or *"it keeps asking for my password"*.

## 2. Questions to ask

| Question | Why |
|---|---|
| Does <https://outlook.office.com> work in the browser? | Yes → mailbox fine, problem is the Outlook client; No → account/licence/service |
| Exact symptom: stuck on loading, crash, password prompt, "cannot start"? | Different causes |
| Did it start after an Office update, a password change, a new shared mailbox? | Recent change |
| Others affected? | Service incident → Microsoft 365 *Service health* |

## 3. First checks

1. **Outlook on the web** – the immediate workaround and the main split.
2. **Service health:** Microsoft 365 admin center → *Health → Service health* (Exchange Online).
3. **Safe mode:** `Win + R` → `outlook.exe /safe`. Opens? → an add-in is the cause.
4. **Restart** the laptop (Office updates finish on restart).

## 4. Diagnostic commands

```powershell
# Is Outlook hanging in the background?
Get-Process OUTLOOK -ErrorAction SilentlyContinue | Select-Object Id, StartTime, Responding
# Office version and update channel (Monthly Enterprise per m365-apps-configuration.xml)
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' | Select-Object VersionToReport, CDNBaseUrl, UpdateChannel
# Size of the cached mailbox (very large OSTs make Outlook slow to open)
Get-ChildItem "$env:LOCALAPPDATA\Microsoft\Outlook" -Filter *.ost | Select-Object Name, @{n='GB';e={[math]::Round($_.Length/1GB,1)}}
# Applications log: Outlook crashes (event 1000 with faulting module)
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1000; StartTime = (Get-Date).AddDays(-2) } |
    Where-Object Message -match 'OUTLOOK.EXE' | Select-Object -First 3 TimeCreated, Message
```

On the admin side (Exchange Online PowerShell, `adm-` account):

```powershell
Get-EXOMailbox sasha.blouse@techcorp.example | Select-Object DisplayName, RecipientTypeDetails
Get-EXOMailboxStatistics sasha.blouse@techcorp.example | Select-Object TotalItemSize, LastLogonTime
```

| Result | Meaning |
|---|---|
| Web works, safe mode works | Add-in → disable it (*File → Options → Add-ins → COM add-ins*) |
| Web works, safe mode fails | Profile or OST corrupted |
| Crash event names a faulting module of Office | Damaged Office install → Quick Repair |
| Web fails too / no mailbox | Licence or account ([SC-M365-001](../../14-scenarios/microsoft-365/sc-m365-001-licence-usage-location.md)) or a service incident |
| Repeated password prompts | Device not hybrid-joined / token broken ([SC-WIN-004](../../14-scenarios/windows/sc-win-004-not-hybrid-joined.md)) |

## 5. Possible root causes

Faulty add-in · corrupted profile / OST · Office half-updated · large shared
mailbox auto-mapped into the profile · authentication token problem after a
password change · licence removed · Exchange Online incident.

## 6. Confirmed solutions

| Cause | Fix |
|---|---|
| Add-in | Disable it; report to the add-in owner; remove from the deployment if it repeats |
| Profile / OST | *Control Panel → Mail (Microsoft Outlook) → Show Profiles → Add* a new profile, set it as default; the OST rebuilds from the cloud (data is in Exchange Online, nothing is lost) |
| Office install | *Settings → Apps → Microsoft 365 Apps → Modify → Quick Repair* (offline), then *Online Repair* if needed |
| Auth prompts | Sign out of Office apps, `dsregcmd /status` (AzureAdJoined / PRT), re-sign-in; fix hybrid join |
| Licence / mailbox | Restore the licence group membership; wait for the mailbox (up to 1 h) |

## 7. Verification

Outlook opens in normal mode in under a minute, the inbox and the shared
mailboxes (support@, info@ as applicable) update, sending a test mail to
yourself works.

## 8. Escalation

Exchange Online service incident → follow Microsoft's status, inform users
(Outlook on the web / Teams), no ticket to Microsoft needed. Mailbox or
licensing problems that persist after 24 h → Microsoft 365 support case from
the admin center.
