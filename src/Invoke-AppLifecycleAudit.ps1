#Requires -Version 7.2

<#
.SYNOPSIS
    Every Entra ID app registration with its credentials, expiry and last sign-in, in one HTML report.

.DESCRIPTION
    A tenant collects app registrations the way a garage collects boxes. This reads all of them in
    one pass and writes a single self-contained HTML page you can hand to whoever owns the tenant.

    Per app: its client secrets, certificates and federated credentials with the exact date each
    one expires, when the app last signed in (combined from two Graph sources, because neither is
    complete on its own), and whether the app has been deactivated or has no service principal at
    all. Apps with no credentials and apps nobody has used in months are named rather than left for
    you to spot in a list.

    The report filters by activity, expiry and credential type, sorts on any column, and exports
    what you filtered to CSV. Every row carries the command that cleans it up - one expired secret
    by its keyId, every expired credential of an app, or the whole registration - and a detail view
    shows each credential with its own command.

    Read-only. It signs in with read scopes, reads, and writes a file. The cleanup commands are
    text for you to copy; the script never runs one.

.PARAMETER OutputPath
    Where to write the report. Default: ./AppLifecycleAnalysis_<timestamp>.html next to you.

.PARAMETER TenantId
    Tenant to sign in to. Without it the sign-in picks your home tenant.

.PARAMETER InactiveDays
    Days without a sign-in before an app counts as inactive.

.PARAMETER ExpiryWarningDays
    Days before a credential expires that it starts showing as expiring soon.

.PARAMETER AutoInstallModules
    Install the missing Graph module without asking first.

.PARAMETER NoOpen
    Do not open the report when it is written.

.NOTES
    Prerequisites: PowerShell 7.2 or later and the module Microsoft.Graph.Authentication. The script
    offers to install it for the current user when it is missing; -AutoInstallModules skips the
    question. The cleanup commands in the report also need Microsoft.Graph.Applications.

    RequiredPermissions: The delegated Graph scopes Application.Read.All, Directory.Read.All and
    AuditLog.Read.All, which you consent to at sign-in. Sign-in activity comes from AuditLog and
    needs Entra ID P1 or P2; without it the report still lists every app and its credentials.

    Writes: Nothing in the tenant. The script reads Graph and writes one HTML file. It never asks
    for a write scope, so the session it opens cannot run a cleanup command. The report shows the
    sign-in that can.

    License: MIT. https://github.com/simon-vedder/app-lifecycle-analyzer

.EXAMPLE
    # Sign in to your home tenant, read, write the report next to you and open it.
    ./Invoke-AppLifecycleAudit.ps1

.EXAMPLE
    # A stricter reading: inactive after 60 days, warn two weeks before a credential expires.
    ./Invoke-AppLifecycleAudit.ps1 -InactiveDays 60 -ExpiryWarningDays 14

.EXAMPLE
    # A named tenant and a path you choose, for a report you hand to someone.
    ./Invoke-AppLifecycleAudit.ps1 -TenantId 'contoso.onmicrosoft.com' -OutputPath './apps-q3.html' -NoOpen
#>
[CmdletBinding()]
param(
  [Parameter()]
  [string]$OutputPath,

  [Parameter()]
  [string]$TenantId,

  [Parameter()]
  [ValidateRange(0, 3650)]
  [int]$InactiveDays = 90,

  [Parameter()]
  [ValidateRange(0, 3650)]
  [int]$ExpiryWarningDays = 30,

  [Parameter()]
  [switch]$AutoInstallModules,

  [Parameter()]
  [switch]$NoOpen
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

#@@MODULE@@

Install-GraphModule -Force:$AutoInstallModules

$connect = @{}
if ($TenantId) { $connect.TenantId = $TenantId }
$session = Connect-AppLifecycleAnalyzer @connect
Write-Host "Tenant  $($session.TenantId)" -ForegroundColor Cyan
Write-Host "Account $($session.Account)" -ForegroundColor DarkGray
Write-Host 'Reading app registrations, service principals and sign-ins...' -ForegroundColor DarkGray

$records = @(Get-AppCredential -InactiveDays $InactiveDays -ExpiryWarningDays $ExpiryWarningDays)

$export = @{ TenantId = $session.TenantId; Open = -not $NoOpen }
if ($OutputPath) { $export.Path = $OutputPath }
$file = $records | Export-AppCredentialReport @export

$summary = Get-AppCredentialSummary -InputObject $records
Write-Host ''
Write-Host "$($summary.Total) app registration(s)" -ForegroundColor Cyan
Write-Host "  Expired credentials  $($summary.Expired)" -ForegroundColor $(if ($summary.Expired) { 'Red' } else { 'DarkGray' })
Write-Host "  Expiring soon        $($summary.ExpiringSoon)" -ForegroundColor $(if ($summary.ExpiringSoon) { 'Yellow' } else { 'DarkGray' })
Write-Host "  Inactive             $($summary.Inactive)" -ForegroundColor $(if ($summary.Inactive) { 'Yellow' } else { 'DarkGray' })
Write-Host "  Deactivated          $($summary.Deactivated)" -ForegroundColor DarkGray
Write-Host "  No sign-ins          $($summary.NoSignIn)" -ForegroundColor DarkGray
Write-Host "  No credentials       $($summary.NoCredentials)" -ForegroundColor DarkGray
Write-Host ''
Write-Host "Report: $($file.FullName)" -ForegroundColor Green
