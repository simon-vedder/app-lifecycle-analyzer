function Export-AppCredentialReport {
  <#
  .SYNOPSIS
  Write the records to one self-contained HTML report.

  .DESCRIPTION
  One file, no external resources: search, filters, sortable columns, CSV export and the cleanup
  command for every finding. Nothing runs from the page.

  .PARAMETER InputObject
  Records from Get-AppCredential.

  .PARAMETER Path
  Where to write the report. Default: ./AppLifecycleAnalysis_<timestamp>.html.

  .PARAMETER TenantId
  Shown in the header. Default: the tenant of the current Graph session.

  .PARAMETER Open
  Open the report in the default browser after writing it.

  .EXAMPLE
  Get-AppCredential | Export-AppCredentialReport -Open

  .OUTPUTS
  System.IO.FileInfo

  .NOTES
  RequiredPermissions: None beyond what produced the records. The report holds app names, ids and
  notes from your tenant, so treat the file accordingly.
  #>
  [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
  [OutputType([System.IO.FileInfo])]
  param(
    [Parameter(ValueFromPipeline)]
    [AllowNull()]
    [PSTypeName('AppLifecycleAnalyzer.AppCredential')]
    [object[]]$InputObject,

    [Parameter()]
    [string]$Path = (Join-Path (Get-Location) ('AppLifecycleAnalysis_{0:yyyyMMdd_HHmmss}.html' -f (Get-Date))),

    [Parameter()]
    [string]$TenantId,

    [Parameter()]
    [switch]$Open
  )

  begin {
    $records = [System.Collections.Generic.List[object]]::new()
  }

  process {
    foreach ($item in @($InputObject)) { if ($null -ne $item) { $records.Add($item) } }
  }

  end {
    if (-not $TenantId) {
      $TenantId = [string](Get-PropertyOrDefault -InputObject (Get-MgContext -ErrorAction SilentlyContinue) -Name 'TenantId')
    }
    $html = ConvertTo-AppCredentialReportHtml -InputObject $records.ToArray() -TenantId $TenantId

    if (-not $PSCmdlet.ShouldProcess($Path, "Write HTML report with $($records.Count) app registration(s)")) { return }
    Set-Content -LiteralPath $Path -Value $html -Encoding utf8 -NoNewline
    $file = Get-Item -LiteralPath $Path
    if ($Open) { Invoke-Item -LiteralPath $file.FullName }
    return $file
  }
}
