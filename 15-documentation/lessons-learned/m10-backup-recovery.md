# Lessons Learned: Milestone 10 – Backup and Recovery

| Field | Value |
|---|---|
| Document ID | DOC-LL-006 |
| Related phase / scenario | Phase 10 (M10), SC-BCK-001 … SC-BCK-006, FS-01 … FS-12 |
| Date | 2026-12-01 |

## What happened

Practised the three parts of the brief – **create backups**, **simulate
failures** and **test restoration** – for a company with one Hyper-V host,
one NAS, Microsoft 365 and one IT person.

- Backups: a 3-2-1-1-0 strategy and a job register of 11 jobs (VM images,
  file shares, AD system state, GPOs, Microsoft 365, network configs) with
  RPO/RTO, retention and a runbook each; the NAS isolated from the domain
  and an immutable offsite copy.
- Failures: a catalogue of 12 simulations, six of them automated – a drill
  that really deletes, overwrites, encrypts, corrupts and destroys data in a
  sandbox.
- Restoration: six runbooks, a restore script that proves every file by
  hash, a daily backup check, and a restore-test log that CI keeps honest.

Backup and recovery was done as M10 on request; helpdesk moves to M11.

## What went well

- Building a small **content-addressed** backup engine (objects named by
  SHA-256) made the three hard questions cheap to answer: *is the backup
  intact* (re-hash), *is the restore correct* (compare hashes), and *can the
  offsite copy stand in for a damaged object* (same name = same content).
- The drill found a real design weakness on its first run: a site loss late
  in the day loses almost a full RPO because the offsite copy only ran at
  night → **BCK-CHG-004**. A plan on paper would not have shown it.
- Letting the **backup itself** detect ransomware (extensions, ransom notes,
  mass change) means the infected snapshot is marked at 15:00 – and the
  restore script can never pick it by accident.

## What went wrong / was harder than expected

| Problem | Found when | Change |
|---|---|---|
| The scheduled backup after an infection happily stores the encrypted files – "restore the latest backup" would restore the damage | Designing FS-04 | Snapshots carry an anomaly flag; `Find-TcRestorePoint` skips suspicious and partial snapshots; the restore script warns which ones it skipped |
| `.NET` file APIs resolve relative paths against the **process** directory, PowerShell against its **location** – a relative `-MarkdownPath` failed, a relative repository would have written elsewhere | First run of the drill from the repository root | `Resolve-TcbPath` (GetUnresolvedProviderPathFromPSPath) at the start of every I/O function and script |
| `$x = if (...) { @(...) } else { @() }` gives `$null` for an empty result, not an empty array – the copy check crashed on a repository without snapshots | First run of `Test-TechCorpBackup.ps1` against a fresh copy | `$x = @(if (...) { ... })` |
| `@($list.Property)` throws under `Set-StrictMode` when the list is empty (PS 5.1) | Drill FS-01 verification | `ForEach-Object { $_.Property }` |
| `Invoke-DrillWork @($a)` is an array argument, not splatting | First drill run | Named parameters |
| `'{0}/{1}' -f $a, $b` as a hashtable value – the comma ends the value (again, as in M9) | Same | Parentheses |
| Module functions do not see the calling script's `-WhatIf` preference | Writing `Backup-TechCorpData.ps1` | One `ShouldProcess` decision in the script for the whole job; module calls get `-Confirm:$false` |
| AD backups kept 12 months by default in the first draft – past the 180-day tombstone lifetime | Writing the retention table | ≤ 150 days for anything holding the AD database; CI check (BCK-CHG-003) |
| Exchange Online keeps deleted items 14 days by default, not 30 | Writing RP-04 | BCK-CHG-005 |

## What I learned (technical)

- 3-2-1 is not enough against ransomware: the attacker deletes what the
  admin account can reach. The copy that matters is the **immutable /
  offline** one – and the encryption key for it must exist somewhere the
  attacker and the fire cannot reach.
- A green backup job proves only that the job ran. Restore tests, file counts
  and hash verification are what prove a backup (SC-BCK-002).
- Recovery order follows dependencies: network → host → DC → file server →
  sync. And with two DCs, the best AD "restore" is usually a rebuild.
- Microsoft 365 retention is per workload (93 days SharePoint, 30 days
  mailbox recovery after the change, 30 days deleted users/groups) – useful,
  but not a backup.
- RTO from the cloud is a bandwidth calculation: 480 GB over 1 Gbit/s is
  under two hours; over 4G it is days.

## What I will do differently

| Action | Where it is documented | Done |
|---|---|---|
| Automated restore drill on every push | CI, restore-test-plan.md | ☑ |
| Second offsite copy at 13:00 | BCK-CHG-004 | ☑ (design) |
| Add the backup check (`Test-TechCorpBackup.ps1`) to the 08:30 daily check | M12 monitoring | ☐ |
| Alert on a > 10 % drop in file count per folder (SC-BCK-002) | M12 monitoring | ☐ |
| Perform FS-07 … FS-12 in the lab and log them | restore-test-log.csv | ☐ |
| DR-TT-01 tabletop with the CEO | disaster-recovery-plan.md | ☐ |
