function Get-DeactivatedAppId {
  <#
  .SYNOPSIS
  The appIds of registrations that carry the portal's "deactivated" flag.
  .DESCRIPTION
  isDisabled is only exposed on the beta endpoint. When it cannot be read the audit continues
  without it and says so.
  #>
  [CmdletBinding()]
  [OutputType([string[]])]
  param()

  try {
    $registrations = @(Get-GraphCollection -Uri 'https://graph.microsoft.com/beta/applications?$select=appId,isDisabled&$top=999')
  }
  catch {
    Write-Warning "Could not read the deactivated flag: $($_.Exception.Message). No app will show as deactivated."
    return
  }
  foreach ($registration in $registrations) {
    if (Get-PropertyOrDefault -InputObject $registration -Name 'isDisabled') {
      [string](Get-PropertyOrDefault -InputObject $registration -Name 'appId')
    }
  }
}
