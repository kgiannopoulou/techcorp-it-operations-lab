# 06 – Helpdesk

**Status:** ✅ Milestone 11 (Training Phase 8) – process, knowledge base and a real ticketing system built from the repository; 10 exercise tickets worked and reported ([report](../16-reports/helpdesk/exercise-report.md))

The *how to help a user* side of the manual: how a request becomes a ticket,
how it is prioritised and worked, and the first-line procedures for the
problems users report most.

| Document / folder | Contents |
|---|---|
| [ticketing-process/ticketing-process.md](ticketing-process/ticketing-process.md) | Intake, lifecycle, impact × urgency matrix, SLAs on a business-hours calendar, 10-step troubleshooting method, major incidents (P1), escalation, closure and knowledge, KPIs |
| [knowledge-base.md](knowledge-base.md) | Index of the knowledge-base articles and the backlog |
| [hardware/](hardware/) · [windows/](windows/) · [networking/](networking/) · [accounts/](accounts/) · [microsoft-365/](microsoft-365/) · [printers/](printers/) · [security/](security/) | 10 KB articles: HW-001/002, WIN-001/002, NET-001/002, AD-001, M365-001, PRN-001, SEC-001 – each with questions, priority, first checks, commands and their meaning, causes, fix, verification, escalation |
| [ticket-templates/request-forms.md](ticket-templates/request-forms.md) | What IT needs for new starters, leavers, software, access and equipment requests |
| [ticketing-system/](ticketing-system/) | Zammad lab stack ([zammad.md](ticketing-system/zammad.md)) and its configuration as data: categories, priorities and SLAs, business hours, Greek public holidays, canned responses, exercise tickets |

## How it fits together

```mermaid
flowchart LR
    CSV["config/*.csv<br/>employees.csv"] -->|Initialize-TechCorpHelpdesk.ps1| Z["Zammad<br/>groups, P1-P4, SLAs,<br/>calendar, customers"]
    EX["exercise-tickets.csv<br/>(work done in the labs)"] -->|Invoke-TechCorpHelpdeskExercise.ps1| Z
    Z -->|Get-TechCorpHelpdeskReport.ps1| R["16-reports/helpdesk<br/>tickets.csv + SLA report"]
    KB["Knowledge base<br/>(this folder)"] -.->|linked from resolutions| Z
    R -.->|CI re-checks offline| CI["GitHub Actions"]
```

## Evidence

| What | Where |
|---|---|
| Helpdesk built from the repository, idempotent re-run | [zammad.md §4–6](ticketing-system/zammad.md#4-build) |
| 10 tickets: report → acknowledgement → work log → resolution → closed, all within SLA; Zammad's SLA clock = the module's | [exercise-report.md](../16-reports/helpdesk/exercise-report.md) · [tickets.csv](../16-reports/helpdesk/tickets.csv) |
| SLA clock, priority matrix, payloads | 70+ Pester tests ([TechCorp.Helpdesk.Tests.ps1](../07-powershell/tests/TechCorp.Helpdesk.Tests.ps1), [Helpdesk.Tests.ps1](../07-powershell/tests/Helpdesk.Tests.ps1)) |
| Process scenarios | [SC-HD-001 … 005](../14-scenarios/scenario-index.md) |
