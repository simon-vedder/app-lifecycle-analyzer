function Get-AppCredential {
  <#
  .SYNOPSIS
  Every app registration with its credentials, their expiry and the last sign-in.

  .DESCRIPTION
  One object per app registration. Its secrets, certificates and federated credentials are in
  CredentialDetails, the verdicts in ExpiryStatus and ActivityStatus. Reads Microsoft Graph and
  changes nothing.

  .PARAMETER InactiveDays
  Days without a sign-in before an app counts as inactive.

  .PARAMETER ExpiryWarningDays
  Days before a credential expires that it starts showing as expiring soon.

  .EXAMPLE
  Get-AppCredential | Where-Object ExpiryStatus -eq 'Expired'

  .EXAMPLE
  Get-AppCredential -InactiveDays 60 -ExpiryWarningDays 14 | Export-AppCredentialReport

  .OUTPUTS
  AppLifecycleAnalyzer.AppCredential

  .NOTES
  RequiredPermissions: The delegated Graph scopes Application.Read.All, Directory.Read.All and
  AuditLog.Read.All. Sign-in activity needs Entra ID P1 or P2; without it the function warns and
  continues.
  #>
  [CmdletBinding()]
  [OutputType('AppLifecycleAnalyzer.AppCredential')]
  param(
    [Parameter()]
    [ValidateRange(0, 3650)]
    [int]$InactiveDays = 90,

    [Parameter()]
    [ValidateRange(0, 3650)]
    [int]$ExpiryWarningDays = 30
  )

  $now = [datetime]::UtcNow
  $graph = 'https://graph.microsoft.com/v1.0'

  $select = 'id,appId,displayName,createdDateTime,signInAudience,passwordCredentials,keyCredentials,notes,publisherDomain'
  $applications = @(Get-GraphCollection -Uri "$graph/applications?`$select=$select&`$top=999")
  $deactivated = @(Get-DeactivatedAppId)

  $servicePrincipals = @{}
  $servicePrincipalsRead = $true
  try {
    foreach ($item in @(Get-GraphCollection -Uri "$graph/servicePrincipals?`$select=id,appId,accountEnabled&`$top=999")) {
      $appId = Get-PropertyOrDefault -InputObject $item -Name 'appId'
      if ($appId) { $servicePrincipals[$appId] = $item }
    }
  }
  catch {
    $servicePrincipalsRead = $false
    Write-Warning "Could not read service principals: $($_.Exception.Message). Apps without a sign-in show as Unknown."
  }

  $signIn = Get-ServicePrincipalSignIn -Now $now
  $audit = [pscustomobject]@{
    InactiveDays      = $InactiveDays
    ExpiryWarningDays = $ExpiryWarningDays
    SignInSource      = $signIn.Source
  }

  $unreadable = 0
  $index = 0
  foreach ($application in $applications) {
    $index++
    if ($index % 25 -eq 0) {
      Write-Progress -Activity 'Federated credentials' -Status "$index / $($applications.Count)" -PercentComplete (100 * $index / $applications.Count)
    }

    $federated = @()
    try {
      $federated = @(Get-GraphCollection -Uri "$graph/applications/$($application.id)/federatedIdentityCredentials")
    }
    catch {
      # One unreadable app must not stop the audit, but it must not pass as "has none" either.
      $unreadable++
      Write-Verbose "Federated credentials of $($application.id): $($_.Exception.Message)"
    }

    $servicePrincipal = $servicePrincipals[$application.appId]
    $state = if (-not $servicePrincipalsRead) { 'Unknown' } elseif ($servicePrincipal) { 'Present' } else { 'Missing' }
    Resolve-AppCredentialRecord -Application $application -FederatedCredential $federated -ServicePrincipal $servicePrincipal `
      -ServicePrincipalState $state -LastSignIn $signIn.ByAppId[$application.appId] `
      -Deactivated ($application.appId -in $deactivated) -Audit $audit -Now $now
  }
  Write-Progress -Activity 'Federated credentials' -Completed
  if ($unreadable) {
    Write-Warning "Could not read federated credentials for $unreadable app(s). The federated column is incomplete for those."
  }
}
