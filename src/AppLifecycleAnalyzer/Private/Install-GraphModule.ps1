function Install-GraphModule {
  <#
  .SYNOPSIS
  Make sure the one module the single-file script needs is there, asking before it installs.
  .DESCRIPTION
  The module form declares this dependency in its manifest. A downloaded script has no manifest.
  #>
  [CmdletBinding()]
  param(
    [Parameter()]
    [switch]$Force
  )

  $name = 'Microsoft.Graph.Authentication'
  if (-not (Get-Module -ListAvailable -Name $name)) {
    if (-not $Force) {
      $reply = Read-Host "The module $name is missing. Install it for the current user? [Y/n]"
      if ($reply -and $reply -notmatch '^(y|yes)$') {
        throw "Cannot continue without $name. Install it with: Install-Module $name -Scope CurrentUser"
      }
    }
    Install-Module -Name $name -Scope CurrentUser -Force -ErrorAction Stop
  }
  Import-Module -Name $name -ErrorAction Stop
}
