function ConvertTo-UtcDateTime {
  <#
  .SYNOPSIS
  A Graph timestamp as a UTC DateTime, or null.
  .DESCRIPTION
  Graph hands dates over as strings or as DateTime objects, depending on the SDK version.
  PowerShell compares two DateTime values by their ticks and ignores the time zone, so a UTC expiry
  next to a local "now" is off by the UTC offset. Everything is UTC before it is compared.
  #>
  [CmdletBinding()]
  [OutputType([datetime])]
  param(
    [Parameter(Mandatory)]
    [AllowNull()]
    [AllowEmptyString()]
    $Value
  )

  if ($null -eq $Value -or $Value -eq '') { return $null }
  if ($Value -is [datetimeoffset]) { return $Value.UtcDateTime }
  if ($Value -is [datetime]) {
    if ($Value.Kind -eq [DateTimeKind]::Unspecified) { return [datetime]::SpecifyKind($Value, [DateTimeKind]::Utc) }
    return $Value.ToUniversalTime()
  }
  $style = [System.Globalization.DateTimeStyles]'AssumeUniversal, AdjustToUniversal'
  return [datetime]::Parse([string]$Value, [cultureinfo]::InvariantCulture, $style)
}
