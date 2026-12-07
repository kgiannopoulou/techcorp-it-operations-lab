# KB SEC-001: Suspicious E-mail

| Field | Value |
|---|---|
| Document ID | HD-KB-SEC-001 |
| Category | Security |
| Typical priority | P3 – reported, nobody clicked · **P2** – somebody clicked, entered a password or opened an attachment · P1 – several accounts or ransomware |
| Applies to | Exchange Online mailboxes, the `phishing@` reporting mailbox |
| Related | [phishing-response.md](../../08-cybersecurity/phishing/phishing-response.md) · [investigation walkthrough](../../08-cybersecurity/phishing/phishing-investigation-walkthrough.md) · [SC-SEC-001](../../14-scenarios/security/sc-sec-001-password-expiry-phish.md) · exercise ticket EX-09 ([report](../../16-reports/helpdesk/exercise-report.md)) |
| Last reviewed | 2026-12-07 |

## 1. What the employee reports

> *"I got an e-mail saying my password expires today – is it real?"* or
> *"The CEO asked me to pay a supplier urgently."*

**Thank the user every time.** A reported phish is the security control
working; a user who is told off will not report the next one.

## 2. Questions to ask (in this order)

| Question | Why |
|---|---|
| **Did you click a link, open an attachment, or reply?** | Decides P3 vs P2 and whether containment is needed |
| **Did you type your password or approve an MFA prompt?** | Yes → account compromise: reset + revoke sessions **now** |
| Did you pay or send anything? | BEC – call the bank immediately |
| Did others get it too? | Scope of removal |

Then: *"Please forward it **as an attachment** to `phishing@techcorp.example`
(Outlook: More → Forward as attachment) or use the **Report** button, and
delete it."* Forwarding inline loses the headers.

## 3. First checks

1. The headers (in the attachment): real `From` address vs display name, `Reply-To`, `Return-Path`, SPF/DKIM/DMARC results in `Authentication-Results`.
2. Links: hover / defang – where do they really go? Lookalike domain?
3. Attachments: type (HTML, ISO, macro-enabled Office, password-protected ZIP = red flags). **Never open on a production laptop.**

## 4. Diagnostic commands

```powershell
# Triage the saved .eml with the TechCorp phishing script (indicators, score, verdict, defanged links)
./07-powershell/security/Get-TechCorpPhishingReport.ps1 -Path .\reported\message.eml
# Exchange Online (adm- account): who else received it?
Get-MessageTraceV2 -SenderAddress 'erwin.smith.ceo@freemail.example' -StartDate (Get-Date).AddDays(-2) -EndDate (Get-Date) |
    Select-Object Received, RecipientAddress, Subject, Status
# If a password was entered: was there a sign-in from somewhere unusual? (Microsoft Graph)
Get-MgAuditLogSignIn -Filter "userPrincipalName eq 'dot.pixis@techcorp.example'" -Top 20 |
    Select-Object CreatedDateTime, IpAddress, @{n='Country';e={$_.Location.CountryOrRegion}}, AppDisplayName, @{n='Result';e={$_.Status.ErrorCode}}
```

| Result | Meaning |
|---|---|
| Verdict *Phishing* (score ≥ 5), no click | Remove from all mailboxes, block sender/domain – P3 |
| Display name of an employee on a freemail address + Reply-To elsewhere | CEO fraud / BEC – no link at all; the call-back rule is the defence |
| Sign-in from an unknown country / IP after the click | **Compromise** → §6 containment |
| Verdict *Legitimate* / low score but user unsure | Explain the checks; confirm with the sender by phone |

## 5. Possible root causes

Credential phishing (fake Microsoft sign-in page) · CEO fraud / BEC (payment
change, gift cards) · malicious attachment (HTML smuggling, ISO, macro) ·
compromised supplier mailbox (a real supplier sends a fake invoice) · a
legitimate but unusual e-mail.

## 6. Confirmed solutions

| Situation | Action |
|---|---|
| Reported, nobody clicked | Delete from all mailboxes (Defender *Threat Explorer* / `New-ComplianceSearch` purge), block sender in the Tenant Allow/Block List, reply `::phish` |
| Clicked, no password entered | Defender scan on the laptop, check browser downloads, monitor sign-ins for 48 h |
| Password entered / MFA approved | **Now:** `Invoke-TechCorpAccountContainment.ps1` (reset password, revoke sessions, check inbox rules and MFA methods) – [PB-02](../../08-cybersecurity/incident-response/playbooks/pb-02-compromised-account.md) |
| Payment made | Call the bank's fraud line at once, inform the CEO and Finance Manager; IR plan, GDPR check |

## 7. Verification

The message is gone from every mailbox (message trace + search shows 0
remaining); the sender is blocked; for compromises: no new risky sign-ins, no
forwarding/inbox rules, MFA methods are the user's own. Record the case in the
monthly phishing metrics ([phishing-response.md §5](../../08-cybersecurity/phishing/phishing-response.md#5-metrics-monthly-report-m12)).

## 8. Escalation

Any compromise, payment, malware execution or more than one victim → security
incident under the [incident response plan](../../08-cybersecurity/incident-response/incident-response-plan.md);
inform the Operations Manager. Personal data exposed → GDPR assessment
(72-hour notification clock).
