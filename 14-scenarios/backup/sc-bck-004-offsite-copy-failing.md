# SC-BCK-004: The offsite copy has not run for nine days and nobody noticed

| Field | Value |
|---|---|
| Scenario ID | SC-BCK-004 |
| Category | Backup & recovery – monitoring |
| Difficulty | ⭐⭐ |
| Priority (if real) | P2 – 3-2-1 broken, no immutable copy |
| Status | Designed – the detection is Pester-tested (`Test-TechCorpBackup.ps1` copy check); **not yet performed in the lab** |
| Lab | Lab NAS disk + a second folder as "offsite"; copy job as a scheduled task |

## 1. The report

> *"The cloud storage invoice has not grown since the 3rd – did we stop using it?"* – Dot Pixis, Finance Manager (monthly invoice review)

## 2. Environment / context

The offsite copy job runs on TC-NAS01 at 23:00 (and 13:00, BCK-CHG-004) and
uploads through the firewall's `WAN_FAILOVER` gateway (rule SERVERS 4).

## 3. How the fault is introduced (lab only)

<details>
<summary>Spoiler – fault injected</summary>

Expire the storage access key (or change it on the provider side). The job
fails with HTTP 403 every night; its e-mail goes to a mailbox nobody reads.

</details>

## 4. Expected investigation

| # | What to check | Command / tool | Expected finding | Conclusion |
|---|---|---|---|---|
| 1 | Copy freshness | `Test-TechCorpBackup.ps1 -CopyRepository …` | `FAIL Offsite copy … missed` | Should have alerted on day 2 |
| 2 | Job log | NAS suite → copy job history | 403 Forbidden since the 3rd | Credential problem |
| 3 | Credential | Provider console → access keys | Key expired (90-day policy) | Rotate the key, update the job |
| 4 | Why no alert | Daily check output | Copy check not part of the daily check | Add it |

## 5. Root cause

An access key with a 90-day lifetime, no reminder, and job alerts going to an
unread mailbox.

## 6. Resolution

New key (vault), job updated, manual copy run → `PASS`; the copy check added
to the 08:30 daily check; job e-mails to `it@` with a Teams notification.

## 7. Verification

`Test-TechCorpBackup.ps1` PASS for primary and copy; the provider shows
today's objects with lock dates 30 days ahead.

## 8. Prevention

- Reminder 14 days before every credential expiry (secrets register, M12).
- Monitor **outcomes** (age of the copy), not job e-mails.

## 9. Skills practised

- Freshness checks with an RPO per job
- Silent failure modes of "set and forget" jobs

## 10. Related

[backup-strategy.md §6](../../09-backup-disaster-recovery/backup-strategy/backup-strategy.md#6-monitoring) · [firewall-rules.md](../../02-network-infrastructure/firewall/firewall-rules.md)
