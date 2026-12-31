function Get-AppCredentialCleanupCommand {
  <#
  .SYNOPSIS
  The Microsoft Graph PowerShell commands that remove credentials from one app, as text.
  .DESCRIPTION
  Pure. Nothing executes these strings; they are written for a person to read before running one.

  Secrets have their own delete call. Certificates do not: removeKey wants a proof signed with a
  certificate that is still valid, so the only general way is to write the list back without the
  ones to remove. That list replaces everything, which is why the command
  - reads and writes in one block that stops when the read fails, or an empty list would wipe the app
  - reads KeyCredentials on its own, the only form in which Graph returns the key of those it keeps
  - wraps the list in @(), because $null sends an empty body and removes nothing without an error

  Every command names the keyIds from the report, so it removes what the report showed.
  #>
  [CmdletBinding()]
  [OutputType([string])]
  param(
    [Parameter(Mandatory)]
    [ValidateSet('Secret', 'Certificate', 'Application')]
    [string]$Type,

    [Parameter(Mandatory)]
    [string]$ObjectId,

    [Parameter()]
    [AllowEmptyCollection()]
    [string[]]$KeyId = @()
  )

  $app = "'$($ObjectId.Replace("'", "''"))'"
  $keys = @($KeyId | ForEach-Object { "'$($_.Replace("'", "''"))'" })

  if ($Type -eq 'Application') {
    return "# Delete the app registration. It can be restored for 30 days.`nRemove-MgApplication -ApplicationId $app"
  }
  if (-not $keys.Count) { return $null }

  if ($Type -eq 'Secret') {
    $lines = @("# Remove $($keys.Count) secret(s)") + @($keys | ForEach-Object { "Remove-MgApplicationPassword -ApplicationId $app -KeyId $_" })
    return $lines -join "`n"
  }

  return @(
    "# Remove $($keys.Count) certificate(s) and keep the others"
    '& {'
    "  `$app = Get-MgApplication -ApplicationId $app -Property KeyCredentials -ErrorAction Stop"
    "  `$keep = @(`$app.KeyCredentials | Where-Object KeyId -NotIn $($keys -join ', '))"
    "  Update-MgApplication -ApplicationId $app -KeyCredentials `$keep"
    '}'
  ) -join "`n"
}
