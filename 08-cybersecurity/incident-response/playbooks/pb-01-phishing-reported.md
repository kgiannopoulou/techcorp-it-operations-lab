# PB-01: Phishing Reported

| Field | Value |
|---|---|
| Document ID | SEC-PRC-011 |
| Owner | IT Specialist |
| Status | Draft |
| Last reviewed | 2026-11-30 |
| Default severity | SEV-4 – SEV-2 as soon as anyone typed credentials or opened an attachment |

**Trigger:** a message in `phishing@`, a phone call, a Defender for Office 365
alert (*Email messages containing malicious URL removed after delivery*, *User
clicked through to a potentially malicious URL*).

## First 15 minutes

- [ ] Ticket opened, category *Security – phishing*, reporter thanked
- [ ] `.eml` saved, `Get-TechCorpPhishingReport.ps1` run, message read by a person ([phishing-response.md §2](../../phishing/phishing-response.md#2-triage-it-within-1-hour))
- [ ] Decision: phishing / spam / legitimate
- [ ] If phishing: **who received it** and **who clicked** (Real-time detections / message trace, Safe Links URL clicks)

## Contain

- [ ] Anyone who typed a password or approved an MFA prompt → **PB-02** for that user now
- [ ] Anyone who opened an attachment → **PB-03** for that laptop now
- [ ] Purge the message from every mailbox (Content search + `New-ComplianceSearchAction -Purge -PurgeType SoftDelete`)
- [ ] Block sender address/domain and URLs (Tenant Allow/Block List) from the IOC CSV
- [ ] Lookalike of our domain → add to anti-phishing impersonation protection

## Communicate

- [ ] Recipients: "already removed; if you clicked, call ext. 200"
- [ ] Payment request (BEC) → Finance Manager informed; if money moved → bank recall at once (incident-response-plan.md §7)

## Close

- [ ] Ticket: recipients, clicks, actions, IOCs
- [ ] Reached > 5 people or anyone compromised → incident report in `16-reports/incidents/`
- [ ] Good example for the yearly training? Save it (anonymised)

Related: [SC-SEC-001](../../../14-scenarios/security/sc-sec-001-password-expiry-phish.md) · [walkthrough](../../phishing/phishing-investigation-walkthrough.md)
