function Get-AppCredentialSummary {
  <#
  .SYNOPSIS
  The counts on the report's cards and in the console, from one place.
  #>
  [CmdletBinding()]
  [OutputType([pscustomobject])]
  param(
    [Parameter(Mandatory)]
    [AllowNull()]
    [AllowEmptyCollection()]
    [object[]]$InputObject
  )

  $records = @($InputObject | Where-Object { $null -ne $_ })
  $expiredCredentials = 0
  foreach ($record in $records) { $expiredCredentials += $record.ExpiredCredCount }

  return [pscustomobject]@{
    Total              = $records.Count
    Expired            = @($records | Where-Object ExpiryStatus -EQ 'Expired').Count
    ExpiringSoon       = @($records | Where-Object ExpiryStatus -EQ 'Expiring soon').Count
    Inactive           = @($records | Where-Object ActivityStatus -EQ 'Inactive').Count
    Deactivated        = @($records | Where-Object IsDisabled).Count
    NoSignIn           = @($records | Where-Object ActivityStatus -EQ 'No sign-ins recorded').Count
    NoCredentials      = @($records | Where-Object ExpiryStatus -EQ 'No credentials').Count
    ExpiredCredentials = $expiredCredentials
  }
}
