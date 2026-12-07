#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }
# Unit tests for every function of the TechCorp.Helpdesk module (Milestone 11):
# the SLA clock (business hours, Greek public holidays, DST), the priority matrix,
# exercise validation and the Zammad request bodies.

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Helpdesk/TechCorp.Helpdesk.psd1') -Force
    $config = Join-Path $PSScriptRoot '../../06-helpdesk/ticketing-system/config'
    $Hours = @(Import-Csv (Join-Path $config 'business-hours.csv'))
    $Holidays = @(Import-Csv (Join-Path $config 'public-holidays.csv') -Encoding UTF8)
    $Slas = @(Import-Csv (Join-Path $config 'priorities-slas.csv') -Encoding UTF8)
    $Cal = New-TcBusinessCalendar -Hours $Hours -Holidays $Holidays
    function New-TestTicket([string]$Priority, [datetime]$Created, $First, $Solved) {
        [pscustomobject]@{ Number = '1'; Priority = $Priority; Created = $Created; FirstResponse = $First; Solved = $Solved }
    }
}

Describe 'Time zone and date conversion' {
    It 'finds Europe/Athens on Windows PowerShell 5.1 and PowerShell 7' {
        $tz = Get-TcTimeZone 'Europe/Athens'
        $tz.GetUtcOffset([datetime]'2026-12-07 12:00').TotalHours | Should -Be 2
        $tz.GetUtcOffset([datetime]'2027-07-01 12:00').TotalHours | Should -Be 3
    }
    It 'throws for an unknown zone' { { Get-TcTimeZone 'Mars/Olympus' } | Should -Throw }
    It 'converts API values to UTC whatever their shape' {
        (ConvertTo-TcUtcDateTime '2026-12-07T14:20:30.203Z').ToString('yyyy-MM-dd HH:mm:ss') | Should -Be '2026-12-07 14:20:30'
        (ConvertTo-TcUtcDateTime '2026-12-07T16:20:30+02:00').Hour | Should -Be 14
        $utc = [datetime]::SpecifyKind([datetime]'2026-12-07 14:00', 'Utc')
        (ConvertTo-TcUtcDateTime $utc) | Should -Be $utc
        (ConvertTo-TcUtcDateTime ([datetime]::SpecifyKind([datetime]'2026-12-07 14:00', 'Unspecified'))).Hour | Should -Be 14
        ConvertTo-TcUtcDateTime $null | Should -BeNullOrEmpty
        ConvertTo-TcUtcDateTime '' | Should -BeNullOrEmpty
    }
    It 'converts UTC to Athens local time in winter and summer' {
        $tz = Get-TcTimeZone
        (ConvertTo-TcLocalDateTime '2026-12-07T14:00:00Z' -TimeZone $tz).Hour | Should -Be 16
        (ConvertTo-TcLocalDateTime '2027-07-01T14:00:00Z' -TimeZone $tz).Hour | Should -Be 17
        (ConvertTo-TcLocalDateTime '2026-12-07T14:00:00Z' -TimeZone $tz).Kind | Should -Be 'Unspecified'
        ConvertTo-TcLocalDateTime $null -TimeZone $tz | Should -BeNullOrEmpty
        ConvertTo-TcLocalDateTime '' -TimeZone $tz | Should -BeNullOrEmpty
    }
}

Describe 'New-TcBusinessCalendar and Get-TcBusinessWindow' {
    It 'loads five working days and every holiday from the repository' {
        $Cal.Hours.Count | Should -Be 5
        $Cal.Holidays.Count | Should -Be $Holidays.Count
        $Cal.TimeZoneId | Should -Be 'Europe/Athens'
    }
    It 'rejects hours that end before they start, and an empty week' {
        { New-TcBusinessCalendar -Hours @([pscustomobject]@{ Day = 'Monday'; Start = '17:00'; End = '09:00' }) } | Should -Throw
        { New-TcBusinessCalendar -Hours @() } | Should -Throw
    }
    It 'opens 08:30-17:30 on a working day' {
        $w = Get-TcBusinessWindow -Date ([datetime]'2026-12-07') -Calendar $Cal
        $w.Start | Should -Be ([datetime]'2026-12-07 08:30')
        $w.End | Should -Be ([datetime]'2026-12-07 17:30')
    }
    It 'is closed at weekends and on public holidays' {
        Get-TcBusinessWindow -Date ([datetime]'2026-12-12') -Calendar $Cal | Should -BeNullOrEmpty   # Saturday
        Get-TcBusinessWindow -Date ([datetime]'2026-12-25') -Calendar $Cal | Should -BeNullOrEmpty   # Christmas, Friday
        Get-TcBusinessWindow -Date ([datetime]'2027-03-15') -Calendar $Cal | Should -BeNullOrEmpty   # Clean Monday
    }
}

Describe 'Get-TcBusinessMinutes' {
    It 'counts <Name>' -ForEach @(
        @{ Name = 'inside one day'; S = '2026-12-07 09:00'; E = '2026-12-07 10:30'; M = 90 }
        @{ Name = 'a whole business day'; S = '2026-12-07 08:00'; E = '2026-12-07 18:00'; M = 540 }
        @{ Name = 'Friday evening to Monday morning'; S = '2026-12-04 17:00'; E = '2026-12-07 09:00'; M = 60 }
        @{ Name = 'nothing outside hours'; S = '2026-12-07 18:00'; E = '2026-12-08 08:00'; M = 0 }
        @{ Name = 'across Christmas'; S = '2026-12-24 17:00'; E = '2026-12-28 09:00'; M = 60 }
        @{ Name = 'end before start as zero'; S = '2026-12-07 10:00'; E = '2026-12-07 09:00'; M = 0 }
        @{ Name = 'a full week'; S = '2026-12-07 00:00'; E = '2026-12-14 00:00'; M = 2700 }
    ) {
        Get-TcBusinessMinutes -Start ([datetime]$S) -End ([datetime]$E) -Calendar $Cal | Should -Be $M
    }
}

Describe 'Add-TcBusinessMinutes' {
    It 'finds the due time <Name>' -ForEach @(
        @{ Name = 'on the same day'; S = '2026-12-07 09:00'; M = 60; D = '2026-12-07 10:00' }
        @{ Name = 'exactly at closing'; S = '2026-12-07 08:30'; M = 540; D = '2026-12-07 17:30' }
        @{ Name = 'on the next day'; S = '2026-12-07 17:00'; M = 60; D = '2026-12-08 09:00' }
        @{ Name = 'over a weekend'; S = '2026-12-11 17:00'; M = 60; D = '2026-12-14 09:00' }
        @{ Name = 'over Christmas (P3 first response)'; S = '2026-12-24 17:00'; M = 240; D = '2026-12-28 12:00' }
        @{ Name = 'for zero minutes out of hours (next opening)'; S = '2026-12-07 18:10'; M = 0; D = '2026-12-08 08:30' }
        @{ Name = 'for a 3-day P3 resolution'; S = '2026-12-07 16:00'; M = 1620; D = '2026-12-10 16:00' }
    ) {
        Add-TcBusinessMinutes -Start ([datetime]$S) -Minutes $M -Calendar $Cal | Should -Be ([datetime]$D)
    }
    It 'is the inverse of Get-TcBusinessMinutes' {
        $start = [datetime]'2026-12-23 11:17'
        foreach ($m in 1, 59, 540, 777, 2700) {
            $due = Add-TcBusinessMinutes -Start $start -Minutes $m -Calendar $Cal
            Get-TcBusinessMinutes -Start $start -End $due -Calendar $Cal | Should -Be $m
        }
    }
    It 'stops when the calendar has no open day' {
        $closed = New-TcBusinessCalendar -Hours $Hours -Holidays @(0..20 | ForEach-Object { [pscustomobject]@{ Date = ([datetime]'2026-12-01').AddDays($_).ToString('yyyy-MM-dd'); Holiday = 'x' } })
        { Add-TcBusinessMinutes -Start ([datetime]'2026-12-01') -Minutes 10 -Calendar $closed -MaxDays 15 } | Should -Throw
    }
}

Describe 'Get-TcPriority (impact x urgency)' {
    It '<Impact> + <Urgency> = <P>' -ForEach @(
        @{ Impact = 'Company'; Urgency = 'High'; P = 'P1' }, @{ Impact = 'Company'; Urgency = 'Medium'; P = 'P2' }, @{ Impact = 'Company'; Urgency = 'Low'; P = 'P3' }
        @{ Impact = 'Department'; Urgency = 'High'; P = 'P2' }, @{ Impact = 'Department'; Urgency = 'Medium'; P = 'P3' }, @{ Impact = 'Department'; Urgency = 'Low'; P = 'P4' }
        @{ Impact = 'User'; Urgency = 'High'; P = 'P3' }, @{ Impact = 'User'; Urgency = 'Medium'; P = 'P3' }, @{ Impact = 'User'; Urgency = 'Low'; P = 'P4' }
    ) {
        Get-TcPriority -Impact $Impact -Urgency $Urgency | Should -Be $P
    }
    It 'raises a security incident to at least P2' {
        Get-TcPriority -Impact User -Urgency Low -SecurityIncident | Should -Be 'P2'
        Get-TcPriority -Impact Company -Urgency High -SecurityIncident | Should -Be 'P1'
    }
    It 'extracts the code from a display name' {
        Get-TcPriorityCode 'P2 - High' | Should -Be 'P2'
        Get-TcPriorityCode 'P4' | Should -Be 'P4'
        { Get-TcPriorityCode '2 normal' } | Should -Throw
    }
}

Describe 'Get-TcTicketSla' {
    It 'meets a P3 answered next morning' {
        $r = Get-TcTicketSla -Ticket (New-TestTicket 'P3 - Normal' '2026-12-07 16:00' '2026-12-08 09:00' '2026-12-09 12:00') -SlaTable $Slas -Calendar $Cal
        $r.FirstResponseMinutes | Should -Be 120
        $r.FirstResponseMet | Should -BeTrue
        $r.SolutionMinutes | Should -Be 840
        $r.Status | Should -Be 'Met'
        $r.FirstResponseDue | Should -Be ([datetime]'2026-12-08 11:00')
    }
    It 'reports a breached P2 first response' {
        $r = Get-TcTicketSla -Ticket (New-TestTicket 'P2 - High' '2026-12-07 09:00' '2026-12-07 10:30' '2026-12-07 12:00') -SlaTable $Slas -Calendar $Cal
        $r.FirstResponseMet | Should -BeFalse
        $r.SolutionMet | Should -BeTrue
        $r.Status | Should -Be 'Breached'
    }
    It 'keeps an open ticket running until it passes its target' {
        $t = New-TestTicket 'P4 - Low' '2026-12-07 09:00' '2026-12-07 10:00' $null
        (Get-TcTicketSla -Ticket $t -SlaTable $Slas -Calendar $Cal -Now ([datetime]'2026-12-08 09:00')).Status | Should -Be 'Running'
        (Get-TcTicketSla -Ticket $t -SlaTable $Slas -Calendar $Cal -Now ([datetime]'2026-12-21 09:00')).Status | Should -Be 'Breached'
    }
    It 'measures P1 on the elapsed clock when asked (out-of-hours best effort)' {
        $t = New-TestTicket 'P1 - Critical' '2026-12-07 18:00' '2026-12-07 18:10' '2026-12-07 20:00'
        $business = Get-TcTicketSla -Ticket $t -SlaTable $Slas -Calendar $Cal
        $elapsed = Get-TcTicketSla -Ticket $t -SlaTable $Slas -Calendar $Cal -P1AroundTheClock
        $business.SolutionMinutes | Should -Be 0
        $elapsed.Clock | Should -Be 'Elapsed'
        $elapsed.SolutionMinutes | Should -Be 120
        $elapsed.FirstResponseMet | Should -BeTrue
    }
    It 'throws for a priority without an SLA row' {
        { Get-TcTicketSla -Ticket (New-TestTicket 'P2 - High' '2026-12-07 09:00' $null $null) -SlaTable @($Slas | Where-Object Priority -ne 'P2') -Calendar $Cal } | Should -Throw
    }
}

Describe 'Get-TcHelpdeskKpi' {
    It 'calculates within-SLA percent against the 90 % target' {
        $res = @(
            [pscustomobject]@{ Priority = 'P2'; Status = 'Met'; SolutionMet = $true }
            [pscustomobject]@{ Priority = 'P3'; Status = 'Met'; SolutionMet = $true }
            [pscustomobject]@{ Priority = 'P3'; Status = 'Breached'; SolutionMet = $false }
            [pscustomobject]@{ Priority = 'P4'; Status = 'Running'; SolutionMet = $null }
        )
        $k = Get-TcHelpdeskKpi -SlaResult $res -Ticket @([pscustomobject]@{ Category = 'Network' }, [pscustomobject]@{ Category = 'Network' }, [pscustomobject]@{ Category = 'Device' })
        $k.Closed | Should -Be 3
        $k.WithinSlaPercent | Should -Be 66.7
        $k.TargetMet | Should -BeFalse
        ($k.ByPriority | Where-Object Priority -eq 'P3').Breached | Should -Be 1
        ($k.ByCategory | Where-Object Category -eq 'Network').Tickets | Should -Be 2
    }
    It 'has no percentage when nothing is closed' {
        (Get-TcHelpdeskKpi -SlaResult @()).WithinSlaPercent | Should -BeNullOrEmpty
    }
}

Describe 'Exercise data' {
    BeforeAll {
        $categories = @(Import-Csv (Join-Path $config 'categories.csv') -Encoding UTF8)
        $users = @(Import-Csv (Join-Path $PSScriptRoot '../../00-company-overview/data/employees.csv')).Username
        $rows = @(Import-Csv (Join-Path $config 'exercise-tickets.csv') -Encoding UTF8)
    }
    It 'splits a work log on ||' {
        @(ConvertTo-TcWorkLog 'a ||b||  c ||') | Should -Be @('a', 'b', 'c')
        @(ConvertTo-TcWorkLog '').Count | Should -Be 0
    }
    It 'accepts every exercise ticket in the repository' {
        @(Test-TcExerciseTicket -Ticket $rows -Category $categories -SlaTable $Slas -Username $users | Where-Object Status -ne 'PASS') | Should -BeNullOrEmpty
    }
    It 'rejects an unknown requester, category, channel and priority, and duplicates' {
        $bad = $rows[0].PSObject.Copy(); $bad.Requester = 'zeke.yeager'; $bad.Category = 'Coffee'; $bad.Channel = 'fax'; $bad.Priority = 'urgent'
        $r = @(Test-TcExerciseTicket -Ticket @($rows[0], $rows[0], $bad) -Category $categories -SlaTable $Slas -Username $users)
        $r[1].Detail | Should -Match 'duplicate'
        $r[2].Status | Should -Be 'FAIL'
        foreach ($word in 'requester', 'category', 'channel', 'priority') { $r[2].Detail | Should -Match $word }
    }
    It 'links every exercise ticket to evidence that exists' {
        foreach ($t in $rows) {
            Join-Path $PSScriptRoot "../../$(($t.Evidence -split '#')[0])" | Should -Exist
        }
    }
}

Describe 'Zammad request bodies' {
    It 'builds the calendar with business hours, closed weekend and holidays' {
        $b = ConvertTo-TcZammadCalendar -Calendar $Cal -Name 'TechCorp Athens'
        $b.timezone | Should -Be 'Europe/Athens'
        $b.business_hours['mon'].active | Should -BeTrue
        $b.business_hours['sat'].active | Should -BeFalse
        $json = ConvertTo-Json -InputObject $b -Depth 8 -Compress
        $json | Should -Match '"timeframes":\[\["08:30","17:30"\]\]'
        $b.public_holidays.Count | Should -Be $Holidays.Count
        $b.public_holidays['2026-12-25'].summary | Should -Be 'Christmas Day'
    }
    It 'builds an SLA on a priority and a calendar' {
        $b = ConvertTo-TcZammadSla -Sla $Slas[0] -PriorityId 5 -CalendarId 2
        $b.name | Should -Be 'TechCorp P1 - Critical'
        $b.first_response_time | Should -Be 15
        $b.solution_time | Should -Be 240
        $b.condition['ticket.priority_id'].value | Should -Be @('5')
    }
    It 'builds a customer from an employee row' {
        $e = [pscustomobject]@{ EmployeeID = 'E007'; FirstName = 'Sasha'; LastName = 'Blouse'; Username = 'sasha.blouse'; Department = 'Human Resources'; JobTitle = 'HR & Office Coordinator'; AssetTag = 'TC-LT-007' }
        $u = ConvertTo-TcZammadUser -Employee $e -Domain 'techcorp.example'
        $u.email | Should -Be 'sasha.blouse@techcorp.example'
        $u.roles | Should -Be @('Customer')
        $u.note | Should -Match 'TC-LT-007'
    }
    It 'maps channels to article types that never send mail' {
        ConvertTo-TcZammadArticleType 'phone' | Should -Be 'phone'
        ConvertTo-TcZammadArticleType 'walk-up' | Should -Be 'phone'
        ConvertTo-TcZammadArticleType 'email' | Should -Be 'web'
        ConvertTo-TcZammadArticleType 'teams' | Should -Be 'web'
        { ConvertTo-TcZammadArticleType 'pigeon' } | Should -Throw
    }
    It 'builds a ticket with tags, category and the report as a customer article' {
        $t = [pscustomobject]@{ Ref = 'EX-06'; Scenario = 'SC-NET-008'; Channel = 'phone'; Type = 'Service request'; Category = 'Network'; Title = 'Internet down'; Report = 'Nothing works' }
        $b = New-TcZammadTicketPayload -Ticket $t -CustomerId 7 -PriorityId 4 -Group 'Service Desk' -WithCategory
        $b.tags | Should -Be 'exercise,ex-06,channel-phone,service-request,sc-net-008'
        $b.category | Should -Be 'Network'
        $b.article.sender | Should -Be 'Customer'
        $b.article.internal | Should -BeFalse
        $b.article.body | Should -Match '^Nothing works'
        (New-TcZammadTicketPayload -Ticket $t -CustomerId 7 -PriorityId 4 -Group 'Service Desk').ContainsKey('category') | Should -BeFalse
    }
}

Describe 'Report helpers' {
    It 'makes table cells safe' {
        ConvertTo-TcMarkdownCell 'a | b' | Should -Be 'a \| b'
        ConvertTo-TcMarkdownCell "line1`nline2" | Should -Be 'line1 line2'
        ConvertTo-TcMarkdownCell $null | Should -Be '-'
        ConvertTo-TcMarkdownCell ([datetime]'2026-12-07 16:20') | Should -Be '2026-12-07 16:20'
    }
    It 'formats <M> minutes as <T>' -ForEach @(
        @{ M = 0; T = '0 min' }, @{ M = 45; T = '45 min' }, @{ M = 60; T = '1 h' }, @{ M = 200; T = '3 h 20 min' }
        @{ M = 540; T = '1 d' }, @{ M = 1620; T = '3 d' }, @{ M = 600; T = '1 d 1 h' }
    ) {
        Format-TcDuration $M | Should -Be $T
    }
    It 'formats $null as a dash' { Format-TcDuration $null | Should -Be '-' }
}

Describe 'Helpdesk configuration data' {
    BeforeAll {
        $categories = @(Import-Csv (Join-Path $config 'categories.csv') -Encoding UTF8)
        $canned = @(Import-Csv (Join-Path $config 'canned-responses.csv') -Encoding UTF8)
    }
    It 'has exactly one SLA row per priority P1..P4 and one default' {
        @($Slas.Priority) | Should -Be @('P1', 'P2', 'P3', 'P4')
        @($Slas | Where-Object Default -eq 'Yes').Count | Should -Be 1
        foreach ($s in $Slas) { [int]$s.FirstResponseMinutes | Should -BeLessThan ([int]$s.SolutionMinutes) }
    }
    It 'matches the SLA table in it-responsibilities.md' {
        $doc = Get-Content (Join-Path $PSScriptRoot '../../00-company-overview/it-responsibilities.md') -Raw -Encoding UTF8
        $doc | Should -Match '\| P1 . Critical \|[^\n]*\| 15 min \| 4 h \|'
        $doc | Should -Match '\| P3 . Normal \|[^\n]*\| 4 business hours \| 3 business days \|'
    }
    It 'routes every category to a group and has unique canned-response keywords' {
        foreach ($c in $categories) { $c.Group | Should -BeIn @('Service Desk', 'Security') }
        @($canned.Keyword | Sort-Object -Unique).Count | Should -Be $canned.Count
    }
    It 'has valid, unique holiday dates' {
        @($Holidays.Date | Sort-Object -Unique).Count | Should -Be $Holidays.Count
        foreach ($h in $Holidays) { { [datetime]::ParseExact($h.Date, 'yyyy-MM-dd', $null) } | Should -Not -Throw }
    }
}
