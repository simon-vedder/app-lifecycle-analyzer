function Resolve-ActivityStatus {
  <#
  .SYNOPSIS
  Whether an app is in use.
  .DESCRIPTION
  Pure. A deactivated registration overrides every sign-in. ServicePrincipalState is Unknown when
  the service principals could not be read: "No service principal" would then be a wrong answer.
  #>
  [CmdletBinding()]
  [OutputType([pscustomobject])]
  param(
    [Parameter(Mandatory)]
    [bool]$Deactivated,

    [Parameter(Mandatory)]
    [AllowNull()]
    [Nullable[datetime]]$LastSignIn,

    [Parameter(Mandatory)]
    [ValidateSet('Present', 'Missing', 'Unknown')]
    [string]$ServicePrincipalState,

    [Parameter(Mandatory)]
    [int]$InactiveDays,

    [Parameter(Mandatory)]
    [datetime]$Now
  )

  if ($Deactivated) { return [pscustomobject]@{ Status = 'Disabled'; Days = $null } }
  if ($LastSignIn) {
    $days = [int][math]::Floor(($Now - $LastSignIn).TotalDays)
    $status = if ($days -gt $InactiveDays) { 'Inactive' } else { 'Active' }
    return [pscustomobject]@{ Status = $status; Days = $days }
  }
  $status = switch ($ServicePrincipalState) {
    'Present' { 'No sign-ins recorded' }
    'Missing' { 'No service principal' }
    default { 'Unknown' }
  }
  return [pscustomobject]@{ Status = $status; Days = $null }
}
