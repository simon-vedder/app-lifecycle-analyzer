function Connect-AppLifecycleAnalyzer {
  <#
  .SYNOPSIS
  Sign in to Microsoft Graph with the read scopes the audit needs.

  .DESCRIPTION
  Requests Application.Read.All, Directory.Read.All and AuditLog.Read.All, and never a write scope.
  A session that already carries them for the requested tenant is reused.

  .PARAMETER TenantId
  Tenant to sign in to. Without it the sign-in picks your home tenant.

  .EXAMPLE
  Connect-AppLifecycleAnalyzer

  .EXAMPLE
  Connect-AppLifecycleAnalyzer -TenantId 'contoso.onmicrosoft.com'

  .OUTPUTS
  System.Management.Automation.PSCustomObject with TenantId and Account.

  .NOTES
  RequiredPermissions: The delegated Graph scopes Application.Read.All, Directory.Read.All and
  AuditLog.Read.All, consented to at sign-in.
  #>
  [CmdletBinding()]
  [OutputType([pscustomobject])]
  param(
    [Parameter()]
    [string]$TenantId
  )

  $scopes = @('Application.Read.All', 'AuditLog.Read.All', 'Directory.Read.All')
  $context = Get-MgContext -ErrorAction SilentlyContinue
  $granted = @(Get-PropertyOrDefault -InputObject $context -Name 'Scopes' -Default @())
  $missing = @($scopes | Where-Object { $_ -notin $granted })
  $otherTenant = $TenantId -and (Get-PropertyOrDefault -InputObject $context -Name 'TenantId') -ne $TenantId

  if (-not $context -or $missing.Count -or $otherTenant) {
    $connect = @{ Scopes = $scopes; NoWelcome = $true; ErrorAction = 'Stop' }
    if ($TenantId) { $connect.TenantId = $TenantId }
    $null = Connect-MgGraph @connect
    $context = Get-MgContext -ErrorAction Stop
    if (-not $context) { throw 'Failed to connect to Microsoft Graph.' }
  }

  return [pscustomobject]@{
    TenantId = Get-PropertyOrDefault -InputObject $context -Name 'TenantId'
    Account  = Get-PropertyOrDefault -InputObject $context -Name 'Account'
  }
}
