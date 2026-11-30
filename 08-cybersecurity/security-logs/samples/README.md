# Security Event Sample (synthetic training data)

`security-events-2027-w10.csv` is one invented week (Mon 8 – Sat 13 March
2027) of events from TechCorp's domain controllers, file server and laptops,
already flattened to the columns `ConvertFrom-TcWinEvent` produces:

`TimeCreated, Id, Computer, Account, Group, Member, Actor, SourceIp, Workstation, LogonType, Status, Detail`

It is **not** an export of a real log: it was written to contain routine
activity plus 14 findings for [log-review.md §3](../log-review.md#3-practice-the-sample-week)
and the Pester tests. Names are the fictional TechCorp staff; IPs are the
fictional TechCorp VLANs (10.10.x.x). Real exports (`-ExportCsv`) stay on
`\\TC-FS01\IT$\Logs` and are never committed.
