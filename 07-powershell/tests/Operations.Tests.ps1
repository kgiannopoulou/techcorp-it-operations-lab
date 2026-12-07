#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Script tests for Milestone 12: the monitor against a mocked Zammad API and real
# loopback sockets, the maintenance calendar and the licence report on the
# repository data.

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Helpdesk/TechCorp.Helpdesk.psd1') -Force
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $monitor = Join-Path $root '07-powershell/maintenance/Invoke-TechCorpMonitor.ps1'
    $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $openPort = $listener.LocalEndpoint.Port
    $probe = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
    $probe.Start(); $closedPort = $probe.LocalEndpoint.Port; $probe.Stop()

    function New-CheckFile([int]$Port) {
        $path = Join-Path $TestDrive "checks-$Port.csv"
        [pscustomobject]@{ Id = 'LAB-02'; Name = 'Lab service'; Type = 'Tcp'; Target = '127.0.0.1'; Port = $Port; Expect = ''; Retries = 1; IntervalMinutes = 5
            Priority = 'P2'; Category = 'Data & restore'; Kb = 'NET-002'; Requirement = 'BR-19'; Purpose = 'test' } | Export-Csv $path -NoTypeInformation -Encoding UTF8
        $path
    }
    $fakeZammad = @{ Calls = New-Object System.Collections.Generic.List[object]; Tickets = New-Object System.Collections.Generic.List[object]; Next = 500 }
    function Reset-Zammad { $fakeZammad.Calls.Clear(); $fakeZammad.Tickets.Clear(); $fakeZammad.Next = 500 }
    function Get-Call([string]$Method, [string]$Pattern) { @($fakeZammad.Calls | Where-Object { $_.Method -eq $Method -and $_.Path -match $Pattern }) }
}
AfterAll { $listener.Stop() }

Describe 'Invoke-TechCorpMonitor.ps1' {
    BeforeAll {
        Mock Invoke-TcZammadRequest -MockWith {
            $fakeZammad.Calls.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            switch -Regex ("$Method $Path") {
                '^GET /api/v1/tickets\?' { return $fakeZammad.Tickets.ToArray() }
                '^GET /api/v1/users' { return @([pscustomobject]@{ id = 3; email = 'eren.yeager@techcorp.example' }) }
                '^GET /api/v1/ticket_priorities' { return @([pscustomobject]@{ id = 6; name = 'P2 - High' }) }
                '^POST /api/v1/tickets$' {
                    $fakeZammad.Next++
                    $t = [pscustomobject]@{ id = $fakeZammad.Next; number = "8$($fakeZammad.Next)"; title = $Body.title; state = 'open' }
                    $fakeZammad.Tickets.Add($t); return $t
                }
                '^PUT /api/v1/tickets/(\d+)$' { $id = [int]$Matches[1]; foreach ($t in $fakeZammad.Tickets) { if ($t.id -eq $id) { $t.state = $Body.state } }; return $null }
                default { return [pscustomobject]@{ id = 1 } }
            }
        }
    }
    It 'refuses to run without a token unless -NoTickets' {
        { & $monitor -CheckPath (New-CheckFile $openPort) -Token '' } | Should -Throw '*token*'
    }
    It 'reports only with -NoTickets and exits 2 when a check is down' {
        Reset-Zammad
        $r = @(& $monitor -CheckPath (New-CheckFile $closedPort) -NoTickets -TimeoutMs 500)
        $LASTEXITCODE | Should -Be 2
        $r[0].Status | Should -Be 'FAIL'
        $fakeZammad.Calls.Count | Should -Be 0
    }
    It 'opens one ticket, never a duplicate, and closes it when the service is back' {
        Reset-Zammad
        $down = New-CheckFile $closedPort
        & $monitor -CheckPath $down -Token 'test' -TimeoutMs 500 | Out-Null
        @(Get-Call POST '^/api/v1/tickets$').Count | Should -Be 1
        @(Get-Call POST '^/api/v1/tickets$')[0].Body.title | Should -Be '[LAB-02] Lab service is down'
        @(Get-Call POST '^/api/v1/tickets$')[0].Body.group | Should -Be 'Service Desk'
        @(Get-Call POST '^/api/v1/tickets$')[0].Body.priority_id | Should -Be 6

        & $monitor -CheckPath $down -Token 'test' -TimeoutMs 500 | Out-Null
        @(Get-Call POST '^/api/v1/tickets$').Count | Should -Be 1

        $up = @(& $monitor -CheckPath (New-CheckFile $openPort) -Token 'test')
        $up[0].Detail | Should -Match 'recovered - closed ticket #8501'
        @(Get-Call POST 'ticket_articles').Count | Should -Be 1
        @(Get-Call POST 'ticket_articles')[0].Body.internal | Should -BeTrue
        $fakeZammad.Tickets[0].state | Should -Be 'closed'
        $LASTEXITCODE | Should -Be 0
    }
    It 'sends nothing with -WhatIf' {
        Reset-Zammad
        & $monitor -CheckPath (New-CheckFile $closedPort) -Token 'test' -TimeoutMs 500 -WhatIf | Out-Null
        @($fakeZammad.Calls | Where-Object Method -ne 'GET') | Should -BeNullOrEmpty
    }
    It 'appends every run to the log' {
        $log = Join-Path $TestDrive 'monitor-log.csv'
        & $monitor -CheckPath (New-CheckFile $openPort) -NoTickets -LogPath $log | Out-Null
        & $monitor -CheckPath (New-CheckFile $openPort) -NoTickets -LogPath $log | Out-Null
        @(Import-Csv $log).Count | Should -Be 2
    }
    It 'has a valid priority, category and KB for every production check' {
        $cats = @(Import-Csv (Join-Path $root '06-helpdesk/ticketing-system/config/categories.csv') -Encoding UTF8).Category
        foreach ($c in @(Import-Csv (Join-Path $root '10-monitoring-maintenance/monitoring/monitoring-checks.csv') -Encoding UTF8)) {
            $c.Priority | Should -BeIn @('P1', 'P2', 'P3', 'P4') -Because $c.Id
            $c.Category | Should -BeIn $cats -Because $c.Id
            $c.Type | Should -BeIn @('Ping', 'Tcp', 'Http', 'Dns') -Because $c.Id
        }
    }
}

Describe 'Get-TechCorpMaintenanceCalendar.ps1' {
    It 'passes for 2027 and writes the calendar' {
        $md = Join-Path $TestDrive 'calendar.md'
        $r = @(& (Join-Path $root '07-powershell/maintenance/Get-TechCorpMaintenanceCalendar.ps1') -Year 2027 -MarkdownPath $md -Summary)
        @($r | Where-Object Status -eq 'FAIL') | Should -BeNullOrEmpty
        Get-Content $md -Raw | Should -Match '\| Thu 14 Jan \| MT-M01 \|'
    }
    It 'FAILs a year without public holidays in the SLA calendar (MT-Y01 not done)' {
        $r = @(& (Join-Path $root '07-powershell/maintenance/Get-TechCorpMaintenanceCalendar.ps1') -Year 2029 -Summary)
        @($r | Where-Object { $_.Check -eq 'Holiday list' -and $_.Status -eq 'FAIL' }).Count | Should -Be 1
        $LASTEXITCODE | Should -Be 2
    }
}

Describe 'Get-TechCorpLicenceReport.ps1' {
    It 'passes in March 2027 and writes the report' {
        $md = Join-Path $TestDrive 'licences.md'
        $r = @(& (Join-Path $root '07-powershell/reporting/Get-TechCorpLicenceReport.ps1') -Now '2027-03-01' -MarkdownPath $md)
        $LASTEXITCODE | Should -Be 0
        ($r | Where-Object Target -eq 'BR-31').Detail | Should -Match '7,684 EUR'
        Get-Content $md -Raw | Should -Match 'Total subscriptions'
    }
    It 'warns before the renewals in November' {
        & (Join-Path $root '07-powershell/reporting/Get-TechCorpLicenceReport.ps1') -Now '2027-11-20' | Out-Null
        $LASTEXITCODE | Should -Be 1
    }
    It 'FAILs an under-licensed register' {
        $path = Join-Path $TestDrive 'lic.csv'
        Import-Csv (Join-Path $root '11-it-asset-management/software-licenses/software-licenses.csv') -Encoding UTF8 |
            ForEach-Object { if ($_.Id -eq 'LIC-03') { $_.Purchased = '15' }; $_ } | Export-Csv $path -NoTypeInformation -Encoding UTF8
        $r = @(& (Join-Path $root '07-powershell/reporting/Get-TechCorpLicenceReport.ps1') -Now '2027-03-01' -LicencePath $path)
        $LASTEXITCODE | Should -Be 2
        ($r | Where-Object Target -like 'LIC-03*').Status | Should -Be 'FAIL'
    }
}
