#Requires -Version 7.2

<#
.SYNOPSIS
    Build docs/sample-report.html by running the published script against a made-up tenant.

.DESCRIPTION
    Runs dist/Invoke-AppLifecycleAudit.ps1 itself, with Microsoft Graph replaced by the data below,
    so the sample shows what the download produces. No tenant is contacted. Dates are relative to
    today, ids are derived from the app names and stay the same between runs.

    Run it after changing the report, then render the images again (docs/images/README.md).

.PARAMETER OutputPath
    Where to write the report. Default: docs/sample-report.html.

.EXAMPLE
    ./tools/New-SampleReport.ps1

.NOTES
    Prerequisites: PowerShell 7.2 or later and the module Microsoft.Graph.Authentication, which the
    script loads even though nothing signs in.

    RequiredPermissions: None.
#>
[CmdletBinding()]
param(
  [Parameter()]
  [string]$OutputPath = (Join-Path $PSScriptRoot '..' 'docs' 'sample-report.html')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-SampleByte([string]$Seed) { [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes("sample:$Seed")) }
function Get-SampleId([string]$Seed) { [guid]::new([byte[]](Get-SampleByte $Seed)[0..15]).ToString() }
# Half a day off, so that a run at any hour rounds to the number written below.
function Get-SampleDate([int]$Days) { [datetime]::UtcNow.AddDays($Days + 0.5).ToString('o') }

$infra = @{ name = 'github-actions'; issuer = 'https://token.actions.githubusercontent.com'; subject = 'repo:contoso/infra:ref:refs/heads/main' }
$grafana = @{ name = 'grafana-aks'; issuer = 'https://oidc.prod-aks.azure.com/contoso/'; subject = 'system:serviceaccount:monitoring:grafana' }

# Expires and SignIn are days from today. SignIn $null: a service principal that never signed in.
$apps = @(
  @{ Name = 'contoso-api-connector'; Created = -588; SignIn = -3; Secrets = @(@{ Name = 'prod'; Expires = -41 }) }
  @{ Name = 'HR Sync Service'; Created = -768; SignIn = -140; Secrets = @(@{ Name = 'hr-sync'; Expires = 12 }) }
  @{ Name = 'Terraform OIDC'; Created = -468; SignIn = -5; Federated = @($infra) }
  @{ Name = 'Legacy Reporting App'; Created = -1068; SignIn = $null; Notes = 'Replaced by Power BI, owner left'
    Secrets = @(@{ Name = 'initial'; Expires = -220 }, @{ Name = 'renewed'; Expires = -15 }); Certificates = @(@{ Name = 'CN=reporting'; Expires = -60 })
  }
  @{ Name = 'Power BI Gateway'; Created = -668; SignIn = -20; Certificates = @(@{ Name = 'CN=pbi-gateway'; Expires = 180 }) }
  @{ Name = 'Old Migration Tool'; Created = -1268; SignIn = $null; Deactivated = $true; Secrets = @(@{ Name = 'migration'; Expires = -400 }) }
  @{ Name = 'Marketing Website'; Created = -268; SignIn = -1; Secrets = @(@{ Name = 'contact-form'; Expires = 320 }) }
  @{ Name = 'Backup Automation'; Created = -818; SignIn = -400; Secrets = @(@{ Name = 'runbook'; Expires = 40 })
    Certificates = @(@{ Name = 'CN=backup-2025'; Expires = -5 }, @{ Name = 'CN=backup-2026'; Expires = 360 })
  }
  @{ Name = 'Datadog Integration'; Created = -518; SignIn = -8; Secrets = @(@{ Name = 'datadog'; Expires = 25 }) }
  @{ Name = 'Dev Test App'; Created = -368; SignIn = $null }
  @{ Name = 'Grafana OIDC'; Created = -418; SignIn = -60; Federated = @($grafana) }
  @{ Name = 'SharePoint Bot'; Created = -688; SignIn = -220; Secrets = @(@{ Name = 'bot'; Expires = 5 }) }
  @{ Name = 'Mobile App Backend'; Created = -318; SignIn = -2; Secrets = @(@{ Name = 'backend'; Expires = 400 }); Certificates = @(@{ Name = 'CN=mobile-backend'; Expires = 400 }) }
  @{ Name = 'Old Vendor Integration'; Created = -1468; NoPrincipal = $true; Secrets = @(@{ Name = 'vendor'; Expires = -500 }) }
)

function ConvertTo-SampleCredential([hashtable]$App, [string]$Kind) {
  foreach ($item in @($App[$Kind])) {
    if (-not $item) { continue }
    $seed = "$($App.Name)/$($item.Name)"
    $credential = @{ keyId = Get-SampleId $seed; displayName = $item.Name; startDateTime = Get-SampleDate ($item.Expires - 365); endDateTime = Get-SampleDate $item.Expires }
    if ($Kind -eq 'Secrets') { $credential.hint = (Get-SampleId "$seed/hint").Substring(0, 3) }
    else { $credential.customKeyIdentifier = [convert]::ToBase64String([byte[]](Get-SampleByte "$seed/thumbprint")[0..19]) }
    $credential
  }
}

# One name the script does not use: PowerShell looks variables up through the callers, so a plain
# $federated here would be hidden by the script's own.
$sampleTenant = @{ Applications = @(); Flags = @(); Principals = @(); Activity = @(); Federated = @{} }
foreach ($app in $apps) {
  $appId = Get-SampleId "$($app.Name)/app"
  $objectId = Get-SampleId "$($app.Name)/object"
  $sampleTenant.Applications += @{
    id = $objectId; appId = $appId; displayName = $app.Name; createdDateTime = Get-SampleDate $app.Created
    signInAudience = 'AzureADMyOrg'; publisherDomain = 'contoso.com'; notes = $app['Notes']
    passwordCredentials = @(ConvertTo-SampleCredential $app 'Secrets'); keyCredentials = @(ConvertTo-SampleCredential $app 'Certificates')
  }
  $sampleTenant.Flags += @{ appId = $appId; isDisabled = [bool]$app['Deactivated'] }
  if (-not $app['NoPrincipal']) { $sampleTenant.Principals += @{ id = Get-SampleId "$($app.Name)/sp"; appId = $appId; accountEnabled = $true } }
  if ($app['SignIn']) { $sampleTenant.Activity += @{ appId = $appId; lastSignInActivity = @{ lastSignInDateTime = Get-SampleDate ($app.SignIn - 1) } } }
  $sampleTenant.Federated[$objectId] = @(foreach ($item in @($app['Federated'])) { if ($item) { @{ id = Get-SampleId "$($app.Name)/$($item.name)" } + $item } })
}

# Functions win over cmdlets of the same name, so the script below reaches these and never Graph.
function Get-MgContext {
  [CmdletBinding()] param()
  [pscustomobject]@{ TenantId = 'contoso.onmicrosoft.com (synthetic sample data)'; Account = 'you@contoso.com'; Scopes = @('Application.Read.All', 'AuditLog.Read.All', 'Directory.Read.All') }
}
function Connect-MgGraph { throw 'The sample must not sign in anywhere.' }
function Invoke-MgGraphRequest {
  [CmdletBinding()] param($Method, $Uri, $Headers, $OutputType)
  $null = $Method, $Headers, $OutputType
  $path = ($Uri -replace '^https://graph\.microsoft\.com/', '') -replace '\?.*$', ''
  switch -Regex ($path) {
    '^v1\.0/applications/(.+)/federatedIdentityCredentials$' { return @{ value = $sampleTenant.Federated[$Matches[1]] } }
    '^v1\.0/applications$' { return @{ value = $sampleTenant.Applications } }
    '^beta/applications$' { return @{ value = $sampleTenant.Flags } }
    '^v1\.0/servicePrincipals$' { return @{ value = $sampleTenant.Principals } }
    '^beta/reports/servicePrincipalSignInActivities$' { return @{ value = $sampleTenant.Activity } }
    '^beta/auditLogs/signIns$' { return @{ value = @() } }
    default { throw "The sample has no answer for $Uri" }
  }
}

& (Join-Path $PSScriptRoot '..' 'dist' 'Invoke-AppLifecycleAudit.ps1') -OutputPath $OutputPath -NoOpen
