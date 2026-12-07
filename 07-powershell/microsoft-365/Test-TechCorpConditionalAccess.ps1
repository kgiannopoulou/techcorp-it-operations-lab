<#
.SYNOPSIS
    Checks the TechCorp Conditional Access and Intune design without a tenant: design rules, a "what if" for every test sign-in, update rings.

.DESCRIPTION
    Milestone 7. Reads 05-microsoft-365/entra-id (policies, named locations,
    authentication methods, cloud groups, test sign-ins), cloud-admins.csv,
    employees.csv and intune/update-rings.csv, then
      1. checks the policy set against TechCorp's rules (break-glass excluded
         everywhere, MFA for everyone with no location exemption, legacy
         authentication blocked, phishing-resistant MFA for admins, SMS off),
      2. evaluates every row of ca-test-cases.csv with the TechCorp.Identity
         evaluator and compares requirement and outcome with the expected
         ones,
      3. checks the update rings against BR-16.
    -ExportPath writes one Microsoft Graph request body per policy (state
    report-only) for the lab-tenant deployment. -MarkdownPath writes the
    evidence report.

    This proves the design is consistent; it does not prove a tenant behaves
    like this - that needs the Entra What If tool and the sign-in logs of the
    lab tenant (05-microsoft-365/entra-id/README.md).

    Output: one Check/Target/Status/Detail row per check. Exit code 0 when
    every check passes, 2 when any fails.

.PARAMETER ExportPath
    Folder for the Graph JSON bodies (CA001-....json).

.PARAMETER MarkdownPath
    Evidence report (default: none).

.EXAMPLE
    ./07-powershell/microsoft-365/Test-TechCorpConditionalAccess.ps1 | Where-Object Status -ne 'PASS'

.EXAMPLE
    ./07-powershell/microsoft-365/Test-TechCorpConditionalAccess.ps1 -ExportPath ./output/ca -MarkdownPath ./16-reports/identity/conditional-access-what-if.md
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$ExportPath,
    [string]$MarkdownPath
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0

$root = Resolve-Path (Join-Path $PSScriptRoot '../..')
Import-Module (Join-Path $root '07-powershell/modules/TechCorp.Identity/TechCorp.Identity.psd1') -Force
function Import-RepoCsv([string]$RelativePath) { @(Import-Csv (Join-Path $root $RelativePath) -Encoding UTF8) }

$policyRows = Import-RepoCsv '05-microsoft-365/entra-id/conditional-access-policies.csv'
$policies = @(Import-TcCaPolicy -Row $policyRows)
$admins = Import-RepoCsv '05-microsoft-365/tenant/cloud-admins.csv'
$directory = New-TcIdentityDirectory -Employee (Import-RepoCsv '00-company-overview/data/employees.csv') -CloudAdmin $admins `
    -CloudGroup (Import-RepoCsv '05-microsoft-365/entra-id/cloud-groups.csv') -NamedLocation (Import-RepoCsv '05-microsoft-365/entra-id/named-locations.csv')
$cases = Import-RepoCsv '05-microsoft-365/entra-id/ca-test-cases.csv'
$rings = Import-RepoCsv '05-microsoft-365/intune/update-rings.csv'

# .NET file APIs need full paths (their current directory is not PowerShell's)
if ($ExportPath) { $ExportPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ExportPath) }
if ($MarkdownPath) { $MarkdownPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($MarkdownPath) }

$results = New-Object System.Collections.Generic.List[object]
foreach ($r in (Test-TcCaPolicyDesign -Policy $policies -Directory $directory -AuthMethod (Import-RepoCsv '05-microsoft-365/entra-id/authentication-methods.csv'))) { $results.Add($r) }

$evaluations = New-Object System.Collections.Generic.List[object]
foreach ($c in $cases) {
    $e = Get-TcCaSignInResult -Policy $policies -SignIn $c -Directory $directory
    $ok = $e.Requirements -eq $c.ExpectedRequirements -and $e.Access -eq $c.ExpectedAccess -and $e.IdentityType -eq $c.Persona
    $evaluations.Add([pscustomobject]@{ Case = $c; Result = $e; Ok = $ok })
    $detail = "{0}: {1} -> {2} (policies {3})" -f $c.Description, $e.Requirements, $e.Access, $(if ($e.Applied.Count) { $e.Applied -join ', ' } else { 'none' })
    if (-not $ok) { $detail += " - expected $($c.Persona) / $($c.ExpectedRequirements) -> $($c.ExpectedAccess)" }
    $results.Add([pscustomobject]@{ Check = 'CA what-if'; Target = $c.Id; Status = $(if ($ok) { 'PASS' } else { 'FAIL' }); Detail = $detail })
}
foreach ($p in $policies) {
    $hit = @($evaluations | Where-Object { $p.Id -in $_.Result.Applied }).Count
    $results.Add([pscustomobject]@{ Check = 'CA coverage'; Target = $p.Id; Status = $(if ($hit) { 'PASS' } else { 'FAIL' }); Detail = "applies in $hit test sign-in(s)" })
}
foreach ($r in (Test-TcUpdateRing -Ring $rings)) { $results.Add($r) }

if ($ExportPath) {
    if (-not (Test-Path -LiteralPath $ExportPath)) { New-Item -ItemType Directory -Path $ExportPath -Force | Out-Null }
    $adminRoles = @($admins | Where-Object Type -eq 'Admin' | ForEach-Object { $_.Roles.Split(';') }) + 'Global Administrator' | Sort-Object -Unique
    foreach ($p in $policies) {
        $json = ConvertTo-TcGraphCaPolicy -Policy $p -AdminRole $adminRoles | ConvertTo-Json -Depth 8
        [IO.File]::WriteAllText((Join-Path $ExportPath "$($p.Name).json"), $json + "`n")
    }
    $results.Add([pscustomobject]@{ Check = 'Graph export'; Target = $ExportPath; Status = 'PASS'; Detail = "$($policies.Count) policies, state report-only" })
}

if ($MarkdownPath) {
    $dir = Split-Path -Parent $MarkdownPath
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $fails = @($results | Where-Object Status -ne 'PASS').Count
    $md = New-Object System.Collections.Generic.List[string]
    $md.Add('# Conditional Access - What-If Evidence (simulated)')
    $md.Add('')
    $md.Add('| Field | Value |')
    $md.Add('|---|---|')
    $md.Add('| Document ID | M365-RPT-001 |')
    $md.Add('| Generated by | `07-powershell/microsoft-365/Test-TechCorpConditionalAccess.ps1` - do not edit by hand |')
    $md.Add("| Result | **$($results.Count - $fails) PASS / $fails FAIL** |")
    $md.Add('')
    $md.Add('The design in [05-microsoft-365/entra-id](../../05-microsoft-365/entra-id/README.md) evaluated by the')
    $md.Add('TechCorp.Identity model of Conditional Access. **Simulated, not tenant evidence:** it proves the')
    $md.Add('policy set is consistent and does what the design says for these sign-ins; the lab tenant''s')
    $md.Add('What If tool and sign-in logs are still to come.')
    $md.Add('')
    $md.Add('## Test sign-ins')
    $md.Add('')
    $md.Add('| Id | Sign-in | Identity | Policies applied | Requires | Result | Expected |')
    $md.Add('|---|---|---|---|---|---|---|')
    foreach ($e in $evaluations) {
        $applied = if ($e.Result.Applied.Count) { $e.Result.Applied -join ', ' } else { '-' }
        $mark = if ($e.Ok) { 'PASS' } else { 'FAIL' }
        $md.Add("| $($e.Case.Id) | $($e.Case.Description) | $($e.Result.IdentityType) | $applied | $($e.Result.Requirements) | $($e.Result.Access) | $($e.Case.ExpectedAccess) - $mark |")
    }
    $md.Add('')
    $md.Add('## Policy coverage and design rules')
    $md.Add('')
    $md.Add('| Check | Target | Status | Detail |')
    $md.Add('|---|---|---|---|')
    foreach ($r in ($results | Where-Object Check -ne 'CA what-if')) {
        $detail = $r.Detail.Replace('|', '/') -replace '([\w.-]+@[\w.-]+\.\w+)', '`$1`'   # addresses as code, not bare links (MD034)
        $md.Add("| $($r.Check) | $($r.Target) | $($r.Status) | $detail |")
    }
    [IO.File]::WriteAllText($MarkdownPath, ($md -join "`n") + "`n")
}

$results
$failed = @($results | Where-Object Status -ne 'PASS').Count
Write-Verbose ("{0} checks, {1} FAIL" -f $results.Count, $failed)
if ($failed) { $global:LASTEXITCODE = 2 } else { $global:LASTEXITCODE = 0 }
