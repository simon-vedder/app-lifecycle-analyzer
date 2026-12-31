function Get-GraphCollection {
  <#
  .SYNOPSIS
  GET a Graph collection and follow @odata.nextLink until the end.
  .DESCRIPTION
  The one place the module pages through Graph. Returns the items of every page's "value" array.
  Errors propagate; callers decide whether a failed endpoint is fatal (the registrations) or a
  warning (sign-in activity on a tenant without Entra ID P1).
  #>
  [CmdletBinding()]
  [OutputType([object[]])]
  param(
    [Parameter(Mandatory)]
    [string]$Uri,

    # Stop paging once this many items are read. 0 reads everything.
    [Parameter()]
    [int]$MaximumItem = 0
  )

  $items = [System.Collections.Generic.List[object]]::new()
  $next = $Uri
  while ($next) {
    $response = Invoke-MgGraphRequest -Method GET -Uri $next -ErrorAction Stop
    foreach ($item in @(Get-PropertyOrDefault -InputObject $response -Name 'value' -Default @())) {
      if ($null -ne $item) { $items.Add($item) }
    }
    $next = Get-PropertyOrDefault -InputObject $response -Name '@odata.nextLink'
    if ($MaximumItem -and $items.Count -ge $MaximumItem) {
      if ($next) { Write-Verbose "Stopped after $($items.Count) items: $Uri" }
      break
    }
  }
  return $items.ToArray()
}
