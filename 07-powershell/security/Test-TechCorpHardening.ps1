<#
.SYNOPSIS
    Checks a Windows computer against TechCorp's hardening baseline (registry,
    services, Defender settings and attack surface reduction rules) and reports
    PASS / WARN / FAIL per setting. Read-only.

.DESCRIPTION
    The baseline is data, not code:
      08-cybersecurity/hardening/hardening-baseline.csv     26 checks (HB-01 ...)
      08-cybersecurity/endpoint-protection/asr-rules.csv    16 ASR rules (laptops)
    Most values are set by the GPOs C-AllComputers-SecurityBaseline and
    C-AllComputers-Defender; Test-RepoData.ps1 checks in CI that baseline and
    GPO data agree, so this script verifies on the computer what the GPO is
    supposed to have delivered.

    Each row applies to All, Workstation, Server or DomainController (-Role,
    detected from Win32_OperatingSystem.ProductType when not given). A miss is
    FAIL for High severity rows and WARN for Medium ones.

    -ExportState writes what was read (CheckID, Present, Value) so a computer can
    be assessed elsewhere; -StateCsv assesses such an export (and is how the
    Pester tests run on Linux). Run elevated for complete results: some Defender
    values are hidden from standard users.

    Output: hardening-<computer>-<date>.csv/.html; exit code 0 = all PASS,
    1 = WARN, 2 = at least one FAIL.

.EXAMPLE
    .\Test-TechCorpHardening.ps1                       # this computer

.EXAMPLE
    .\Test-TechCorpHardening.ps1 -ExportState .\output\TC-LT-004-state.csv

.EXAMPLE
    ./Test-TechCorpHardening.ps1 -StateCsv ./TC-LT-004-state.csv -Role Workstation -ComputerLabel TC-LT-004
#>
[CmdletBinding()]
param(
    [ValidateSet('Auto', 'Workstation', 'Server', 'DomainController')][string]$Role = 'Auto',
    [string]$StateCsv,
    [string]$ExportState,
    [string]$ComputerLabel = [Environment]::MachineName,
    [string]$OutputFolder = (Join-Path (Get-Location) 'output/reports'),
    [datetime]$Now = (Get-Date)
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Admin/TechCorp.Admin.psd1') -Force
Import-Module (Join-Path $PSScriptRoot '../modules/TechCorp.Security/TechCorp.Security.psd1') -Force

$checks = @(Import-TcData hardening-baseline) + @(Import-TcData asr-rules | ConvertTo-TcAsrCheck)
$onWindows = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT

if ($Role -eq 'Auto') {
    if (-not $onWindows -or $StateCsv) { throw 'Give -Role when assessing an export or when not running on Windows.' }
    $productType = (Get-CimInstance -ClassName Win32_OperatingSystem).ProductType
    $Role = switch ($productType) { 1 { 'Workstation' } 2 { 'DomainController' } default { 'Server' } }
}
$roleMatches = @{
    Workstation      = @('All', 'Workstation')
    Server           = @('All', 'Server')
    DomainController = @('All', 'Server', 'DomainController')
}[$Role]
$applicable = @($checks | Where-Object { @($_.AppliesTo.Split(';') | Where-Object { $_ -in $roleMatches }).Count -gt 0 })

# ------------------------------------------------------------------ read the state
$state = @{}
if ($StateCsv) {
    foreach ($row in Import-Csv -LiteralPath $StateCsv -Encoding UTF8) {
        $state[$row.CheckID] = @{ Present = (ConvertTo-TcBool $row.Present); Value = $row.Value }
    }
}
else {
    if (-not $onWindows) { throw 'Live checks need Windows - use -StateCsv to assess an export.' }
    $mpStatus = $null; $mpPref = $null
    try { $mpStatus = Get-MpComputerStatus -ErrorAction Stop } catch { Write-Verbose "Get-MpComputerStatus: $($_.Exception.Message)" }
    try { $mpPref = Get-MpPreference -ErrorAction Stop } catch { Write-Verbose "Get-MpPreference: $($_.Exception.Message)" }
    foreach ($c in $applicable) {
        $present = $false; $value = $null
        switch ($c.Type) {
            'Registry' {
                $key = 'Registry::' + ($c.Path -replace '^HKLM\\', 'HKEY_LOCAL_MACHINE\')
                $item = Get-ItemProperty -LiteralPath $key -Name $c.Name -ErrorAction SilentlyContinue
                if ($item -and $item.PSObject.Properties[$c.Name]) { $present = $true; $value = $item.($c.Name) }
            }
            'Service' {
                $svc = Get-Service -Name $c.Name -ErrorAction SilentlyContinue
                if ($svc) { $present = $true; $value = [string]$svc.StartType }
            }
            'DefenderStatus' {
                if ($mpStatus -and $mpStatus.PSObject.Properties[$c.Name]) { $present = $true; $value = $mpStatus.($c.Name) }
            }
            'DefenderPreference' {
                if ($mpPref -and $mpPref.PSObject.Properties[$c.Name]) { $present = $true; $value = $mpPref.($c.Name) }
            }
            'Asr' {
                if ($mpPref -and $mpPref.AttackSurfaceReductionRules_Ids) {
                    $ids = @($mpPref.AttackSurfaceReductionRules_Ids | ForEach-Object { ([string]$_).ToLowerInvariant() })
                    $index = [array]::IndexOf($ids, $c.Name)
                    if ($index -ge 0) { $present = $true; $value = @($mpPref.AttackSurfaceReductionRules_Actions)[$index] }
                }
            }
            default { throw "Unknown check type '$($c.Type)' in $($c.CheckID)" }
        }
        if ($value -is [bool]) { $value = if ($value) { 'True' } else { 'False' } }
        $state[$c.CheckID] = @{ Present = $present; Value = $value }
    }
    if ($ExportState) {
        $dir = Split-Path -Parent $ExportState
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $applicable | ForEach-Object { [pscustomobject]@{ CheckID = $_.CheckID; Present = $state[$_.CheckID].Present; Value = $state[$_.CheckID].Value } } |
            Export-Csv -LiteralPath $ExportState -NoTypeInformation -Encoding UTF8
    }
}

# ------------------------------------------------------------------ assess
$results = @(foreach ($c in $applicable) {
        if (-not $state.ContainsKey($c.CheckID)) {
            [pscustomobject]@{ Check = $c.Area; Target = "$($c.CheckID) $($c.Setting)"; Status = 'SKIP'; Detail = 'not in the state export'; Source = $c.Source }
            continue
        }
        $r = Test-TcBaselineSetting -Setting $c -Present $state[$c.CheckID].Present -Value $state[$c.CheckID].Value
        [pscustomobject]@{ Check = $c.Area; Target = $r.Target; Status = $r.Status; Detail = $r.Detail; Source = $c.Source }
    })

if (-not (Test-Path -LiteralPath $OutputFolder)) { New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null }
$stamp = $Now.ToString('yyyy-MM-dd')
$base = Join-Path $OutputFolder ("hardening-{0}-{1}" -f $ComputerLabel, $stamp)
$results | Export-Csv -LiteralPath "$base.csv" -NoTypeInformation -Encoding UTF8
$counts = @('PASS', 'WARN', 'FAIL', 'SKIP' | ForEach-Object { $s = $_; [pscustomobject]@{ Status = $s; Checks = @($results | Where-Object Status -eq $s).Count } })
ConvertTo-TcHtmlReport -Title "Hardening baseline - $ComputerLabel ($Role) $stamp" -Now $Now -Section ([ordered]@{
        'Summary' = $counts
        'Checks'  = $results
    }) | Set-Content -LiteralPath "$base.html" -Encoding UTF8

foreach ($r in $results | Where-Object Status -ne 'PASS') { Write-Host ('{0,-5} {1,-55} {2}' -f $r.Status, $r.Target, $r.Detail) }
Write-Host ("{0} ({1}): {2} check(s) - {3} -> {4}.html" -f $ComputerLabel, $Role, $results.Count, (($counts | ForEach-Object { "$($_.Status) $($_.Checks)" }) -join ', '), $base)
$results
exit (Get-TcExitCode -Result $results)
