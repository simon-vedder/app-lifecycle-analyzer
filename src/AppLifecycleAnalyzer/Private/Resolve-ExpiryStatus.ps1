function Resolve-ExpiryStatus {
  <#
  .SYNOPSIS
  Expiry status of one app from the end dates of its secrets and certificates.
  .DESCRIPTION
  Pure. The earliest end date decides, so one expired credential marks the app as expired even when
  a newer one is still valid.
  #>
  [CmdletBinding()]
  [OutputType([pscustomobject])]
  param(
    [Parameter(Mandatory)]
    [AllowNull()]
    [AllowEmptyCollection()]
    [object[]]$EndDate,

    [Parameter(Mandatory)]
    [int]$FederatedCount,

    [Parameter(Mandatory)]
    [int]$WarningDays,

    [Parameter(Mandatory)]
    [datetime]$Now
  )

  $next = @($EndDate | Where-Object { $_ } | Sort-Object) | Select-Object -First 1
  if (-not $next) {
    $status = if ($FederatedCount -gt 0) { 'No expiry' } else { 'No credentials' }
    return [pscustomobject]@{ Status = $status; NextExpiry = $null; Days = $null }
  }

  # Floor, not round: a secret that ran out ten hours ago is -1 days, never 0 and "expiring soon".
  $days = [int][math]::Floor(($next - $Now).TotalDays)
  $status = if ($days -lt 0) { 'Expired' } elseif ($days -le $WarningDays) { 'Expiring soon' } else { 'Valid' }
  return [pscustomobject]@{ Status = $status; NextExpiry = $next; Days = $days }
}
