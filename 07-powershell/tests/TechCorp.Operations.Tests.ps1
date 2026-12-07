#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Unit tests for the TechCorp.Operations module (Milestone 12): maintenance dates,
# licence demand and compliance, monitoring checks (real loopback sockets) and the
# monitor's ticket decisions.

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Operations/TechCorp.Operations.psd1') -Force
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $Holidays = @(Import-Csv (Join-Path $root '06-helpdesk/ticketing-system/config/public-holidays.csv') -Encoding UTF8 | ForEach-Object { $_.Date })
    $Employees = @(Import-Csv (Join-Path $root '00-company-overview/data/employees.csv') -Encoding UTF8)
    $Inventory = @(Import-Csv (Join-Path $root '01-office-deployment/equipment-inventory/hardware-inventory.csv') -Encoding UTF8)
    function New-Task([string]$Frequency, [string]$When) {
        [pscustomobject]@{ Id = 'T'; Task = 'test'; Frequency = $Frequency; When = $When; Minutes = 10; Owner = 'eren.yeager'; How = '-'; Requirement = '-' }
    }
    function New-Licence([hashtable]$Override) {
        $l = [ordered]@{ Id = 'LIC-X'; Product = 'Test'; Type = 'Subscription'; Demand = 'employees'; Purchased = 20; UnitCostEUR = 10; CostPeriod = 'Month'; RenewalDate = '2028-01-15' }
        foreach ($k in $Override.Keys) { $l[$k] = $Override[$k] }
        [pscustomobject]$l
    }
    function New-Check([hashtable]$Override) {
        $c = [ordered]@{ Id = 'MON-99'; Name = 'Test service'; Type = 'Tcp'; Target = '127.0.0.1'; Port = ''; Expect = ''; Retries = 1; Priority = 'P2'; Category = 'Network'; Kb = 'NET-001'; Purpose = 'test' }
        foreach ($k in $Override.Keys) { $c[$k] = $Override[$k] }
        [pscustomobject]$c
    }
}

Describe 'Get-TcPatchTuesday' {
    It 'is the second Tuesday of <Month>/<Year>' -ForEach @(
        @{ Year = 2027; Month = 1; Expected = '2027-01-12' }
        @{ Year = 2027; Month = 6; Expected = '2027-06-08' }
        @{ Year = 2027; Month = 9; Expected = '2027-09-14' }
        @{ Year = 2026; Month = 12; Expected = '2026-12-08' }
    ) {
        (Get-TcPatchTuesday -Year $Year -Month $Month).ToString('yyyy-MM-dd') | Should -Be $Expected
    }
}

Describe 'Get-TcMaintenanceDate' {
    It 'runs daily tasks on business days only (no weekends, no holidays)' {
        $d = @(Get-TcMaintenanceDate -Task (New-Task 'Daily' '') -From '2027-03-12' -To '2027-03-16' -Holiday $Holidays).Date
        @($d | ForEach-Object { $_.ToString('yyyy-MM-dd') }) | Should -Be @('2027-03-12', '2027-03-16')   # 13/14 weekend, 15 Clean Monday
    }
    It 'moves a weekly Monday task to Tuesday when Monday is a holiday' {
        $d = @(Get-TcMaintenanceDate -Task (New-Task 'Weekly' 'Mon') -From '2027-03-15' -To '2027-03-21' -Holiday $Holidays)
        $d[0].Date.ToString('yyyy-MM-dd') | Should -Be '2027-03-16'
    }
    It 'schedules Patch Tuesday + 2 on the Thursday' {
        $d = @(Get-TcMaintenanceDate -Task (New-Task 'Monthly' 'PatchTuesday+2') -From '2027-01-01' -To '2027-12-31' -Holiday $Holidays)
        $d.Count | Should -Be 12
        @($d | Where-Object { $_.Date.DayOfWeek -ne 'Thursday' }).Count | Should -Be 0
        $d[0].Date.ToString('yyyy-MM-dd') | Should -Be '2027-01-14'
    }
    It 'skips New Year and Epiphany for the first business day of January' {
        (Get-TcMaintenanceDate -Task (New-Task 'Monthly' 'FirstBusinessDay') -From '2027-01-01' -To '2027-01-31' -Holiday $Holidays).Date.ToString('yyyy-MM-dd') | Should -Be '2027-01-04'
    }
    It 'puts quarterly tasks in the right month of every quarter' {
        $d = @(Get-TcMaintenanceDate -Task (New-Task 'Quarterly' 'M2-10') -From '2027-01-01' -To '2027-12-31' -Holiday $Holidays)
        @($d | ForEach-Object { $_.Date.Month }) | Should -Be @(2, 5, 8, 11)
    }
    It 'moves a yearly date that falls on a Sunday' {
        (Get-TcMaintenanceDate -Task (New-Task 'Yearly' '08-15') -From '2027-01-01' -To '2027-12-31' -Holiday $Holidays).Date.ToString('yyyy-MM-dd') | Should -Be '2027-08-16'
    }
    It 'throws for a rule it does not understand' {
        { Get-TcMaintenanceDate -Task (New-Task 'Monthly' 'LastFriday') -From '2027-01-01' -To '2027-01-31' } | Should -Throw '*LastFriday*'
        { Get-TcMaintenanceDate -Task (New-Task 'Fortnightly' '') -From '2027-01-01' -To '2027-01-31' } | Should -Throw '*Fortnightly*'
    }
    It 'schedules every committed task' {
        $tasks = @(Import-Csv (Join-Path $root '13-maintenance-calendar/maintenance-tasks.csv') -Encoding UTF8)
        $d = @(Get-TcMaintenanceDate -Task $tasks -From '2027-01-01' -To '2027-12-31' -Holiday $Holidays)
        @($tasks | Where-Object { $_.Id -notin $d.Id }) | Should -BeNullOrEmpty
    }
}

Describe 'Get-TcLicenceDemand' {
    It '<Rule> needs <Expected>' -ForEach @(
        @{ Rule = 'employees'; Expected = 20 }
        @{ Rule = 'laptops'; Expected = 22 }
        @{ Rule = 'virtual-servers/2'; Expected = 2 }
        @{ Rule = 'tier:Creative'; Expected = 1 }
        @{ Rule = 'inventory:Firewall'; Expected = 1 }
        @{ Rule = '3'; Expected = 3 }
    ) {
        Get-TcLicenceDemand -Rule $Rule -Employee $Employees -Inventory $Inventory | Should -Be $Expected
    }
    It 'needs a third Windows Server licence for a fifth VM' {
        $more = @($Inventory) + [pscustomobject]@{ Category = 'Virtual server'; Status = 'Planned' }
        Get-TcLicenceDemand -Rule 'virtual-servers/2' -Employee $Employees -Inventory $more | Should -Be 3
    }
    It 'does not count retired hardware' {
        $inv = @($Inventory | ForEach-Object { $c = $_.PSObject.Copy(); if ($c.AssetTag -eq 'TC-LT-001') { $c.Status = 'Retired' }; $c })
        Get-TcLicenceDemand -Rule 'laptops' -Employee $Employees -Inventory $inv | Should -Be 21
    }
    It 'throws for an unknown rule' {
        { Get-TcLicenceDemand -Rule 'per-coffee' -Employee $Employees -Inventory $Inventory } | Should -Throw '*per-coffee*'
    }
}

Describe 'Test-TcLicenceCompliance' {
    It 'FAILs an under-licensed product' {
        $r = Test-TcLicenceCompliance -Licence (New-Licence @{ Purchased = 19 }) -Employee $Employees -Inventory $Inventory -Now '2027-03-01'
        $r.Status | Should -Be 'FAIL'
        $r.Detail | Should -Match 'under-licensed: 19 purchased, 20 needed'
    }
    It 'WARNs about unused subscription licences but not unused perpetual ones' {
        (Test-TcLicenceCompliance -Licence (New-Licence @{ Purchased = 23 }) -Employee $Employees -Inventory $Inventory -Now '2027-03-01').Status | Should -Be 'WARN'
        (Test-TcLicenceCompliance -Licence (New-Licence @{ Purchased = 23; Type = 'Perpetual'; RenewalDate = '-' }) -Employee $Employees -Inventory $Inventory -Now '2027-03-01').Status | Should -Be 'PASS'
    }
    It 'WARNs before a renewal and FAILs after a missed one' {
        (Test-TcLicenceCompliance -Licence (New-Licence @{}) -Employee $Employees -Inventory $Inventory -Now '2027-11-20').Detail | Should -Match 'renews in 56 days'
        (Test-TcLicenceCompliance -Licence (New-Licence @{}) -Employee $Employees -Inventory $Inventory -Now '2028-01-16').Status | Should -Be 'FAIL'
    }
    It 'works out the yearly cost (monthly x 12, yearly, one-off = 0)' {
        (Test-TcLicenceCompliance -Licence (New-Licence @{}) -Employee $Employees -Inventory $Inventory -Now '2027-03-01').AnnualCostEUR | Should -Be 2400
        (Test-TcLicenceCompliance -Licence (New-Licence @{ Demand = '1'; Purchased = 1; UnitCostEUR = 900; CostPeriod = 'Year' }) -Employee $Employees -Inventory $Inventory -Now '2027-03-01').AnnualCostEUR | Should -Be 900
        (Test-TcLicenceCompliance -Licence (New-Licence @{ Type = 'Perpetual'; CostPeriod = 'Once'; RenewalDate = '-' }) -Employee $Employees -Inventory $Inventory -Now '2027-03-01').AnnualCostEUR | Should -Be 0
    }
}

Describe 'Test-TcMonitorTarget' {
    BeforeAll {
        $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
        $listener.Start()
        $openPort = $listener.LocalEndpoint.Port
        $probe = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
        $probe.Start(); $closedPort = $probe.LocalEndpoint.Port; $probe.Stop()
    }
    AfterAll { $listener.Stop() }
    It 'is up when the TCP port accepts' {
        $r = Test-TcMonitorTarget -Check (New-Check @{ Port = $openPort })
        $r.Up | Should -BeTrue
        $r.Detail | Should -Be "port $openPort open"
    }
    It 'is down when the port is closed, after every retry' {
        $r = Test-TcMonitorTarget -Check (New-Check @{ Port = $closedPort; Retries = 2 }) -RetryDelayMs 0
        $r.Up | Should -BeFalse
        $r.Attempts | Should -Be 2
    }
    It 'checks the DNS answer against the expected address' {
        (Test-TcMonitorTarget -Check (New-Check @{ Type = 'Dns'; Target = 'localhost'; Expect = '127.0.0.1' })).Up | Should -BeTrue
        $wrong = Test-TcMonitorTarget -Check (New-Check @{ Type = 'Dns'; Target = 'localhost'; Expect = '10.10.30.20' })
        $wrong.Up | Should -BeFalse
        $wrong.Detail | Should -Match 'expected 10.10.30.20'
    }
    It 'reports a name that does not resolve as down, not as a crash' {
        $r = Test-TcMonitorTarget -Check (New-Check @{ Type = 'Dns'; Target = 'tc-nothing.invalid' }) -RetryDelayMs 0
        $r.Up | Should -BeFalse
        $r.Detail | Should -Match '^dns error'
    }
    It 'throws for an unknown check type' {
        { Test-TcMonitorTarget -Check (New-Check @{ Type = 'Smoke' }) } | Should -Throw '*Smoke*'
    }
}

Describe 'Monitor decisions and tickets' {
    It 'decides <Expected> when up=<Up> and open ticket=<Open>' -ForEach @(
        @{ Up = $false; Open = $false; Expected = 'Open' }
        @{ Up = $false; Open = $true; Expected = 'StillDown' }
        @{ Up = $true; Open = $true; Expected = 'Resolve' }
        @{ Up = $true; Open = $false; Expected = 'None' }
    ) {
        Get-TcMonitorAction -Up $Up -HasOpenTicket $Open | Should -Be $Expected
    }
    It 'builds a ticket with the check id in the title and the tags' {
        $c = New-Check @{ Id = 'MON-06'; Name = 'TC-FS01 file shares (SMB)'; Target = 'tc-fs01'; Port = 445 }
        $b = New-TcMonitorTicketPayload -Check $c -Result ([pscustomobject]@{ Attempts = 2; Detail = 'port 445 refused' }) -CustomerId 3 -PriorityId 7 -Group 'Service Desk' -Now '2027-03-01 09:00'
        $b.title | Should -Be '[MON-06] TC-FS01 file shares (SMB) is down'
        $b.tags | Should -Be 'monitor,mon-06'
        $b.priority_id | Should -Be 7
        $b.article.body | Should -Match 'tc-fs01:445 failed 2 time\(s\) - port 445 refused'
        $b.article.body | Should -Match 'KB NET-001'
    }
}
