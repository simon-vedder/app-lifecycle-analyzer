function Get-ServicePrincipalSignIn {
  <#
  .SYNOPSIS
  The latest sign-in per appId, and which source it came from.
  .DESCRIPTION
  Two Graph sources, because neither is complete. The activity report covers a long history but
  lags by hours. The sign-in log is fresh but short, so the last seven days are laid over the
  report and the later timestamp wins. Both need AuditLog.Read.All and Entra ID P1 or P2.
  #>
  [CmdletBinding()]
  [OutputType([pscustomobject])]
  param(
    [Parameter()]
    [datetime]$Now = [datetime]::UtcNow
  )

  $latest = @{}
  $reportRead = $false
  $logRead = $false

  try {
    $flows = @(
      'lastSignInActivity'
      'applicationAuthenticationClientSignInActivity'
      'applicationAuthenticationResourceSignInActivity'
      'delegatedClientSignInActivity'
      'delegatedResourceSignInActivity'
    )
    foreach ($entry in @(Get-GraphCollection -Uri 'https://graph.microsoft.com/beta/reports/servicePrincipalSignInActivities?$top=999')) {
      $appId = Get-PropertyOrDefault -InputObject $entry -Name 'appId'
      if (-not $appId) { continue }
      foreach ($flow in $flows) {
        $activity = Get-PropertyOrDefault -InputObject $entry -Name $flow
        $when = ConvertTo-UtcDateTime -Value (Get-PropertyOrDefault -InputObject $activity -Name 'lastSignInDateTime')
        if ($when -and (-not $latest.ContainsKey($appId) -or $latest[$appId] -lt $when)) { $latest[$appId] = $when }
      }
    }
    $reportRead = $true
  }
  catch {
    Write-Warning "Sign-in activity report unavailable: $($_.Exception.Message)"
  }

  try {
    $since = (ConvertTo-UtcDateTime -Value $Now).AddDays(-7).ToString('yyyy-MM-ddTHH:mm:ssZ', [cultureinfo]::InvariantCulture)
    $filter = [uri]::EscapeDataString("createdDateTime ge $since and signInEventTypes/any(t:t eq 'servicePrincipal')")
    $uri = "https://graph.microsoft.com/beta/auditLogs/signIns?`$filter=$filter&`$top=1000"
    foreach ($entry in @(Get-GraphCollection -Uri $uri -MaximumItem 50000)) {
      $appId = Get-PropertyOrDefault -InputObject $entry -Name 'appId'
      if (-not $appId) { continue }
      $when = ConvertTo-UtcDateTime -Value (Get-PropertyOrDefault -InputObject $entry -Name 'createdDateTime')
      if ($when -and (-not $latest.ContainsKey($appId) -or $latest[$appId] -lt $when)) { $latest[$appId] = $when }
    }
    $logRead = $true
  }
  catch {
    Write-Warning "Sign-in log unavailable: $($_.Exception.Message)"
  }

  if (-not $reportRead -and -not $logRead) {
    Write-Warning 'No sign-in source could be read, so the activity column says nothing. It needs Entra ID P1 or P2 and AuditLog.Read.All.'
  }

  $source = if ($reportRead -and $logRead) { 'reports + auditLogs (combined)' }
  elseif ($reportRead) { 'reports only (auditLogs failed)' }
  elseif ($logRead) { 'auditLogs/signIns (last 7 days)' }
  else { 'unavailable' }

  return [pscustomobject]@{ ByAppId = $latest; Source = $source }
}
