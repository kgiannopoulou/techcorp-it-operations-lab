# Helpdesk System – Zammad Lab Stack

| Field | Value |
|---|---|
| Document ID | HD-PRC-002 |
| Owner | IT Specialist |
| Status | Approved – built and exercised 2026-12-07 (Zammad 7.3, Docker Desktop on Windows 11 Home) |
| Last reviewed | 2026-12-07 |
| Related requirements | BR-31 (opex), BR-32 (one IT person – simple to operate) |
| Evidence | [16-reports/helpdesk/exercise-report.md](../../16-reports/helpdesk/exercise-report.md) |

## 1. Objective

Run the TechCorp helpdesk in a real ticketing system – not in a spreadsheet –
and build it **from the repository**, so it can be recreated in minutes and
every setting (priorities, SLAs, calendar, categories, canned responses,
customers) is reviewed like code.

## 2. Why Zammad

| Option | Cost (20 users, 1 agent) | Decision |
|---|---|---|
| Shared mailbox + Excel | €0 | No SLA clock, no history per user, no reporting – rejected |
| Microsoft Lists / Planner | Included in M365 | Easy, but no e-mail-to-ticket threading or SLAs – rejected |
| Freshservice / Jira Service Management | ≈ €0–€20 per agent / month | Good, but lab data would live in a vendor trial that expires |
| **Zammad** (open source) | €0 self-hosted; hosted from ≈ €6 per agent / month | **Chosen:** e-mail channel, SLAs with business calendars, text modules, REST API, runs in Docker for the lab |

Production recommendation: **hosted Zammad** (no server to patch, backups
included – BR-32); the lab uses the same version self-hosted.

## 3. Environment

| Item | Value |
|---|---|
| Stack | [docker-compose.yml](docker-compose.yml) – Zammad 7.3, PostgreSQL 17, Redis, Memcached (trimmed from the official compose; no Elasticsearch) |
| URL | <http://localhost:8080> – bound to 127.0.0.1 only |
| Agent | `eren.yeager@techcorp.example` (Admin + Agent) – created by [bootstrap-admin.rb](bootstrap-admin.rb) |
| Customers | The 20 employees from [employees.csv](../../00-company-overview/data/employees.csv), organisation *TechCorp Solutions* |
| Config as data | [config/](config/) – categories, priorities and SLAs, business hours, public holidays, canned responses, exercise tickets |

## 4. Build

From `06-helpdesk/ticketing-system` with Docker Desktop running:

```powershell
# 1. Start the stack (first start pulls ~2 GB and takes 2-4 minutes)
docker compose -p techcorp-helpdesk up -d
```

Expected: `docker compose -p techcorp-helpdesk ps` shows `zammad-railsserver`
*healthy*; <http://localhost:8080> shows the Zammad page.

```powershell
# 2. Create the agent and an API token. The password is chosen at run time and never stored in the repository.
$env:TC_ADMIN_PASSWORD = Read-Host 'Password for eren.yeager' -AsSecureString |
    ForEach-Object { [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($_)) }
docker cp bootstrap-admin.rb techcorp-helpdesk-zammad-railsserver-1:/tmp/bootstrap-admin.rb
docker compose -p techcorp-helpdesk exec -T -e TC_ADMIN_PASSWORD zammad-railsserver bundle exec rails r /tmp/bootstrap-admin.rb
Remove-Item Env:TC_ADMIN_PASSWORD
```

Expected: one line `TOKEN=…` (64 characters). Keep it in the password
manager; put it in the session only: `$env:TC_ZAMMAD_TOKEN = '<token>'`.

```powershell
# 3. Configure everything from the CSVs (idempotent - safe to re-run)
../../07-powershell/helpdesk/Initialize-TechCorpHelpdesk.ps1 | Format-Table
```

Expected: every row `PASS`; on the first run the rows say *created*, on the
next runs *already as configured*. Creating the *Category* field runs a
database migration that restarts Zammad's application – the script waits for
the API to come back (≈ 30 s).

```powershell
# 4. Record the exercise tickets, then build the report
../../07-powershell/helpdesk/Invoke-TechCorpHelpdeskExercise.ps1 | Format-Table
../../07-powershell/helpdesk/Get-TechCorpHelpdeskReport.ps1 | Format-Table
```

Expected: 10 tickets *created and closed*, then the report in
`16-reports/helpdesk/` with *Result PASS* (every ticket within SLA and
Zammad's SLA clock equal to the module's).

## 5. What the build configures

| Object | Source | Result in Zammad |
|---|---|---|
| Groups | `categories.csv` → Group | *Service Desk*, *Security*; agent has full access |
| Priorities | `priorities-slas.csv` | P1 – Critical … P4 – Low, P3 default; Zammad's 1 low / 2 normal / 3 high deactivated |
| Calendar | `business-hours.csv` + `public-holidays.csv` | *TechCorp Athens*: Mon–Fri 08:30–17:30 Europe/Athens, 14 Greek public holidays |
| SLAs | `priorities-slas.csv` | One SLA per priority on that calendar (first response + solution time) |
| Ticket field | `categories.csv` | Select field *Category* (9 values) on create and edit |
| Text modules | `canned-responses.csv` | 8 canned responses – type `::ack` in a reply |
| Organisation, customers | `employees.csv` | 20 people with department and laptop asset tag in the note |

## 6. Verification

| Check | How | Expected |
|---|---|---|
| Re-run is clean | `Initialize-TechCorpHelpdesk.ps1` twice | Second run: no *created/updated* rows |
| SLA applied | Open a ticket → right sidebar | SLA *TechCorp P2 – High*, escalation times shown |
| Holiday respected | Create a P3 at 17:00 on 24 Dec | First response due Mon 28 Dec 12:00 (30 min on the 24th, then 25–27 Dec closed) – same as `Add-TcBusinessMinutes` (unit-tested) |
| Report agrees | `Get-TechCorpHelpdeskReport.ps1` | *SLA clocks agree on 10 / 10* |

## 7. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `502 Bad Gateway` right after a field change | The migration restarts the Rails processes | Wait 30 s; `docker compose -p techcorp-helpdesk ps` until *healthy* |
| `403 Forbidden` when creating a ticket | Agent has no access to the ticket's group | Re-run the initialise script (grants full access to every helpdesk group) |
| Ticket has no first response time | Reply was an internal or a *note* article | First response = a reply the user sees on their channel (phone / web / e-mail) |
| Customer note shows `&amp;` | Zammad stores notes HTML-escaped | Expected; the script compares decoded text |
| All tickets show 0 min | Exercise recorded in one sitting | Expected for the lab – see the report's *what this does not prove* |

## 8. Security considerations

- Web UI on **loopback only**; nothing is exposed to the network.
- The admin password is typed at run time and the token lives in the session
  and the password manager – neither is in the repository or in a log.
- Lab database password defaults to `zammad-lab-only`; set `POSTGRES_PASS` for
  anything beyond a disposable lab.
- In production: hosted Zammad with SSO (Entra ID) and MFA for the agent,
  customers sign in with their Microsoft 365 account.

## 9. Backup and removal

Lab data is disposable and rebuilt from the repository. To remove everything:
`docker compose -p techcorp-helpdesk down -v`. Production backups are part of
the hosted service (checked yearly in the [maintenance calendar](../../13-maintenance-calendar/README.md)).

## 10. Lessons learned

- **Replies, not notes, are first responses.** The first run recorded every
  ticket without a first response because the acknowledgement was a *note* –
  the script now replies on the user's channel.
- **Windows PowerShell 5.1 returns a JSON array as one object** – the API
  wrapper re-emits the response so arrays unroll on every edition.
- Adding a custom field is a **schema change** in Zammad: it restarts the
  application, so it is done last and the script waits.
