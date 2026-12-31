function ConvertTo-CertificateHint {
  <#
  .SYNOPSIS
  customKeyIdentifier as the thumbprint the portal shows.
  .DESCRIPTION
  Graph returns the identifier base64-encoded. For a 20 byte value that is the SHA-1 thumbprint.
  Anything else was set by whoever uploaded the certificate and is passed through.
  #>
  [CmdletBinding()]
  [OutputType([string])]
  param(
    [Parameter(Mandatory)]
    [AllowNull()]
    [AllowEmptyString()]
    [string]$Value
  )

  if (-not $Value) { return $null }
  $buffer = [byte[]]::new($Value.Length)
  $written = 0
  if ([Convert]::TryFromBase64String($Value, $buffer, [ref]$written) -and $written -eq 20) {
    return [Convert]::ToHexString($buffer, 0, 20)
  }
  return $Value
}
