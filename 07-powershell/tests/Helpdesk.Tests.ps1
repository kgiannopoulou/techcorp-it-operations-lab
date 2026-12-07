#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Script tests for 07-powershell/helpdesk (Milestone 11). The Zammad API is mocked:
# the tests prove what each script sends, in which order, and that -WhatIf sends nothing.
# The report script is tested offline on the committed export and on broken fixtures.

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Helpdesk/TechCorp.Helpdesk.psd1') -Force
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $scripts = Join-Path $root '07-powershell/helpdesk'
    $employees = @(Import-Csv (Join-Path $root '00-company-overview/data/employees.csv'))
    $exercise = @(Import-Csv (Join-Path $root '06-helpdesk/ticketing-system/config/exercise-tickets.csv') -Encoding UTF8)
    $api = @{ Calls = New-Object System.Collections.Generic.List[object]; Next = 100; Existing = @(); Store = @{} }

    function Reset-Api([object[]]$ExistingTickets = @()) {
        $api.Calls.Clear(); $api.Next = 100; $api.Existing = $ExistingTickets; $api.Store.Clear()
    }
    function Get-Call([string]$Method, [string]$Pattern) { @($api.Calls | Where-Object { $_.Method -eq $Method -and $_.Path -match $Pattern }) }
}

Describe 'Initialize-TechCorpHelpdesk.ps1' {
    BeforeAll {
        Mock Start-Sleep -MockWith { }
        # A small in-memory Zammad: objects POSTed to a resource are returned by the next GET of that resource.
        Mock Invoke-TcZammadRequest -MockWith {
            $api.Calls.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            $resource = if ($Path -match '^/api/v1/([a-z_]+)') { $Matches[1] } else { '' }
            if ($Method -ne 'GET') {
                $api.Next++
                $obj = [pscustomobject]@{ id = $api.Next }
                if ($Method -eq 'POST' -and $Body -is [hashtable]) {
                    foreach ($k in $Body.Keys) { $obj | Add-Member -NotePropertyName $k -NotePropertyValue $Body[$k] -Force }
                    if (-not $api.Store.ContainsKey($resource)) { $api.Store[$resource] = New-Object System.Collections.Generic.List[object] }
                    $api.Store[$resource].Add($obj)
                }
                return $obj
            }
            if ($Path -match '^/api/v1/users/me') { return [pscustomobject]@{ id = 3; email = 'eren.yeager@techcorp.example'; group_ids = [pscustomobject]@{ '1' = @('full') } } }
            if ($resource -ne 'ticket_priorities' -and $api.Store.ContainsKey($resource)) { return $api.Store[$resource].ToArray() }
            switch -Regex ($Path) {
                '^/api/v1/ticket_priorities' {
                    return @(
                        [pscustomobject]@{ id = 1; name = '1 low'; active = $true }
                        [pscustomobject]@{ id = 2; name = '2 normal'; active = $true }
                        [pscustomobject]@{ id = 3; name = '3 high'; active = $true }
                    )
                }
                default { return @() }
            }
        }
    }
    It 'refuses to run without a token' {
        { & (Join-Path $scripts 'Initialize-TechCorpHelpdesk.ps1') -Token '' } | Should -Throw '*token*'
    }
    It 'changes nothing with -WhatIf' {
        Reset-Api
        & (Join-Path $scripts 'Initialize-TechCorpHelpdesk.ps1') -Token 'test' -WhatIf | Out-Null
        @($api.Calls | Where-Object Method -ne 'GET') | Should -BeNullOrEmpty
    }
    It 'builds an empty Zammad from the repository CSVs' {
        Reset-Api
        $result = @(& (Join-Path $scripts 'Initialize-TechCorpHelpdesk.ps1') -Token 'test')
        $LASTEXITCODE | Should -Be 0
        @($result | Where-Object Status -ne 'PASS') | Should -BeNullOrEmpty
        @(Get-Call POST '^/api/v1/groups$').Count | Should -Be 2
        @(Get-Call POST '^/api/v1/ticket_priorities$').Count | Should -Be 4
        @(Get-Call PUT '^/api/v1/ticket_priorities/\d+$').Count | Should -Be 3   # Zammad defaults deactivated
        @(Get-Call POST '^/api/v1/calendars$').Count | Should -Be 1
        @(Get-Call POST '^/api/v1/slas$').Count | Should -Be 4
        @(Get-Call POST '^/api/v1/text_modules$').Count | Should -Be 8
        @(Get-Call POST '^/api/v1/organizations$').Count | Should -Be 1
        @(Get-Call POST '^/api/v1/users$').Count | Should -Be $employees.Count
        @(Get-Call POST '^/api/v1/object_manager_attributes$').Count | Should -Be 1
        @(Get-Call POST 'execute_migrations').Count | Should -Be 1
    }
    It 'creates priorities with exactly one default (P3) and SLAs on the calendar' {
        Reset-Api
        & (Join-Path $scripts 'Initialize-TechCorpHelpdesk.ps1') -Token 'test' | Out-Null
        $prios = Get-Call POST '^/api/v1/ticket_priorities$'
        @($prios | Where-Object { $_.Body.default_create }).Body.name | Should -Be 'P3 - Normal'
        $sla = @(Get-Call POST '^/api/v1/slas$')[0].Body
        $sla.first_response_time | Should -Be 15
        $sla.calendar_id | Should -BeGreaterThan 0
    }
    It 'gives the agent full access to the new groups, keeping existing access' {
        Reset-Api
        & (Join-Path $scripts 'Initialize-TechCorpHelpdesk.ps1') -Token 'test' | Out-Null
        $put = @(Get-Call PUT '^/api/v1/users/3$')
        $put.Count | Should -Be 1
        @($put[0].Body.group_ids.Keys).Count | Should -Be 3
        $put[0].Body.group_ids['1'] | Should -Be @('full')
    }
    It 'never sends the IT Specialist as a customer' {
        Reset-Api
        & (Join-Path $scripts 'Initialize-TechCorpHelpdesk.ps1') -Token 'test' | Out-Null
        $it = @(Get-Call POST '^/api/v1/users$' | Where-Object { $_.Body.email -eq 'eren.yeager@techcorp.example' })
        $it[0].Body.ContainsKey('roles') | Should -BeFalse
    }
    It 'creates the category field last and waits for Zammad to restart' {
        Reset-Api
        & (Join-Path $scripts 'Initialize-TechCorpHelpdesk.ps1') -Token 'test' | Out-Null
        $writes = @($api.Calls | Where-Object Method -ne 'GET')
        $writes[-1].Path | Should -Match 'execute_migrations'
        Should -Invoke Start-Sleep -Scope It
    }
}

Describe 'Invoke-TechCorpHelpdeskExercise.ps1' {
    BeforeAll {
        Mock Invoke-TcZammadRequest -MockWith {
            $api.Calls.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            if ($Method -eq 'POST' -and $Path -eq '/api/v1/tickets') { $api.Next++; return [pscustomobject]@{ id = $api.Next; number = "71$($api.Next)" } }
            if ($Method -ne 'GET') { return [pscustomobject]@{ id = 1 } }
            switch -Regex ($Path) {
                '^/api/v1/users/me' { return [pscustomobject]@{ id = 3; email = 'eren.yeager@techcorp.example' } }
                '^/api/v1/ticket_priorities' { $i = 3; return @('P1 - Critical', 'P2 - High', 'P3 - Normal', 'P4 - Low' | ForEach-Object { $i++; [pscustomobject]@{ id = $i; name = $_ } }) }
                '^/api/v1/users' { $i = 10; return @($employees | ForEach-Object { $i++; [pscustomobject]@{ id = $i; email = "$($_.Username)@techcorp.example" } }) }
                '^/api/v1/tickets' { return $api.Existing }
                default { return @() }
            }
        }
    }
    It 'changes nothing with -WhatIf' {
        Reset-Api
        & (Join-Path $scripts 'Invoke-TechCorpHelpdeskExercise.ps1') -Token 'test' -WhatIf | Out-Null
        @($api.Calls | Where-Object Method -ne 'GET') | Should -BeNullOrEmpty
    }
    It 'creates and closes one ticket per exercise row' {
        Reset-Api
        $r = @(& (Join-Path $scripts 'Invoke-TechCorpHelpdeskExercise.ps1') -Token 'test')
        $r.Count | Should -Be $exercise.Count
        @(Get-Call POST '^/api/v1/tickets$').Count | Should -Be $exercise.Count
        @(Get-Call PUT '^/api/v1/tickets/\d+$').Count | Should -Be $exercise.Count
    }
    It 'records EX-06 in process order: report, public acknowledgement, work log, resolution, closure' {
        Reset-Api
        & (Join-Path $scripts 'Invoke-TechCorpHelpdeskExercise.ps1') -Token 'test' -Ref EX-06 | Out-Null
        $ticket = @(Get-Call POST '^/api/v1/tickets$')[0].Body
        $ticket.article.sender | Should -Be 'Customer'
        $ticket.category | Should -Be 'Network'
        $ticket.owner_id | Should -Be 3
        $articles = @(Get-Call POST 'ticket_articles')
        $steps = @(ConvertTo-TcWorkLog @($exercise | Where-Object Ref -eq 'EX-06')[0].WorkLog).Count
        $articles.Count | Should -Be ($steps + 4)
        $articles[0].Body.internal | Should -BeFalse
        $articles[0].Body.type | Should -Be 'phone'          # phoned in -> called back: counts as first response
        $articles[0].Body.body | Should -Match '^Hi Hange'
        @($articles[1..$steps] | Where-Object { -not $_.Body.internal }) | Should -BeNullOrEmpty
        $articles[-2].Body.internal | Should -BeFalse          # resolution the user sees
        $articles[-1].Body.internal | Should -BeTrue           # closing note
        $api.Calls[-1].Method | Should -Be 'PUT'
        $api.Calls[-1].Body.state | Should -Be 'closed'
    }
    It 'skips a ticket that is already recorded' {
        Reset-Api -ExistingTickets @([pscustomobject]@{ id = 9; number = '71009'; title = @($exercise | Where-Object Ref -eq 'EX-01')[0].Title })
        $r = @(& (Join-Path $scripts 'Invoke-TechCorpHelpdeskExercise.ps1') -Token 'test' -Ref EX-01)
        $r[0].Detail | Should -Match 'already recorded as #71009'
        @($api.Calls | Where-Object Method -ne 'GET') | Should -BeNullOrEmpty
    }
    It 'creates nothing when one exercise row is invalid' {
        Reset-Api
        $bad = Join-Path $TestDrive 'exercise.csv'
        $rows = @($exercise | ForEach-Object { $_.PSObject.Copy() })
        $rows[1].Requester = 'zeke.yeager'
        $rows | Export-Csv $bad -NoTypeInformation -Encoding UTF8
        { & (Join-Path $scripts 'Invoke-TechCorpHelpdeskExercise.ps1') -Token 'test' -ExercisePath $bad 3>$null } | Should -Throw '*invalid exercise row*'
        @($api.Calls | Where-Object Method -ne 'GET') | Should -BeNullOrEmpty
    }
}

Describe 'Get-TechCorpHelpdeskReport.ps1 (offline)' {
    BeforeAll {
        $export = Join-Path $root '16-reports/helpdesk/tickets.csv'
        $rows = @(Import-Csv $export -Encoding UTF8)
    }
    It 'passes on the committed export: every ticket within SLA, both clocks agree' {
        $md = Join-Path $TestDrive 'report.md'
        $r = @(& (Join-Path $scripts 'Get-TechCorpHelpdeskReport.ps1') -InputCsv $export -MarkdownPath $md)
        $LASTEXITCODE | Should -Be 0
        $r.Count | Should -Be $rows.Count
        $text = Get-Content $md -Raw
        $text | Should -Match '\| Result \| \*\*PASS\*\* \|'
        $text | Should -Match "agree on $($rows.Count) / $($rows.Count)"
    }
    It 'links every ticket to its scenario file and its evidence' {
        $md = Join-Path $TestDrive 'links.md'
        & (Join-Path $scripts 'Get-TechCorpHelpdeskReport.ps1') -InputCsv $export -MarkdownPath $md | Out-Null
        $links = [regex]::Matches((Get-Content $md -Raw), '\]\(\.\./\.\./([^)#]+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
        @($links).Count | Should -BeGreaterThan 5
        foreach ($l in $links) { Join-Path $root $l | Should -Exist }
    }
    It 'fails a P1 that took a business day to close' {
        $fixture = @($rows | ForEach-Object { $_.PSObject.Copy() })
        $p1 = @($fixture | Where-Object { $_.Priority -like 'P1*' })[0]
        $p1.CreatedUtc = '2026-12-07T07:00:00.000Z'; $p1.FirstResponseUtc = '2026-12-07T07:05:00.000Z'; $p1.ClosedUtc = '2026-12-08T07:00:00.000Z'
        $p1.ZammadFirstResponseMin = '5'; $p1.ZammadCloseMin = '540'
        $csv = Join-Path $TestDrive 'breach.csv'; $fixture | Export-Csv $csv -NoTypeInformation -Encoding UTF8
        $r = @(& (Join-Path $scripts 'Get-TechCorpHelpdeskReport.ps1') -InputCsv $csv -MarkdownPath (Join-Path $TestDrive 'breach.md'))
        $LASTEXITCODE | Should -Be 2
        @($r | Where-Object Status -eq 'FAIL').Count | Should -Be 1
        Get-Content (Join-Path $TestDrive 'breach.md') -Raw | Should -Match '\*\*breached\*\*'
    }
    It 'fails when Zammad and the module disagree about the SLA clock' {
        $fixture = @($rows | ForEach-Object { $_.PSObject.Copy() })
        $fixture[0].ZammadCloseMin = '999'
        $csv = Join-Path $TestDrive 'disagree.csv'; $fixture | Export-Csv $csv -NoTypeInformation -Encoding UTF8
        $r = @(& (Join-Path $scripts 'Get-TechCorpHelpdeskReport.ps1') -InputCsv $csv -MarkdownPath (Join-Path $TestDrive 'disagree.md'))
        $LASTEXITCODE | Should -Be 2
        $r[0].Detail | Should -Match 'clocks agree: False'
    }
    It 'reports a ticket still open as running (WARN)' {
        $fixture = @($rows | ForEach-Object { $_.PSObject.Copy() })
        $fixture[0].ClosedUtc = ''; $fixture[0].ZammadCloseMin = ''
        $csv = Join-Path $TestDrive 'open.csv'; $fixture | Export-Csv $csv -NoTypeInformation -Encoding UTF8
        $created = ConvertTo-TcUtcDateTime $fixture[0].CreatedUtc
        & (Join-Path $scripts 'Get-TechCorpHelpdeskReport.ps1') -InputCsv $csv -MarkdownPath (Join-Path $TestDrive 'open.md') -Now $created.AddMinutes(1) | Out-Null
        $LASTEXITCODE | Should -Be 1
    }
}
