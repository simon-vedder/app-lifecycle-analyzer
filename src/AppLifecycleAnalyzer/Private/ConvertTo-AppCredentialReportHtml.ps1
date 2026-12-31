function ConvertTo-AppCredentialReportHtml {
  <#
  .SYNOPSIS
  Render the records into the self-contained HTML report.
  .DESCRIPTION
  Pure: records in, one HTML string out. The page lives in Resources/report.html with __NAME__
  placeholders. Nothing in the page calls out.
  #>
  [CmdletBinding()]
  [OutputType([string])]
  param(
    [Parameter()]
    [AllowNull()]
    [AllowEmptyCollection()]
    [object[]]$InputObject,

    [Parameter()]
    [AllowNull()]
    [AllowEmptyString()]
    [string]$TenantId,

    [Parameter()]
    [int]$InactiveDays = 90,

    [Parameter()]
    [int]$ExpiryWarningDays = 30,

    [Parameter()]
    [datetime]$GeneratedAt = (Get-Date)
  )

  $records = @($InputObject | Where-Object { $null -ne $_ })
  $source = 'none'
  if ($records.Count) {
    $InactiveDays = $records[0].Audit.InactiveDays
    $ExpiryWarningDays = $records[0].Audit.ExpiryWarningDays
    $source = $records[0].Audit.SignInSource
  }

  $formatDate = { param($Date) if ($Date) { $Date.ToString('o') } else { $null } }
  $rows = @(foreach ($record in $records) {
      $expired = @($record.CredentialDetails | Where-Object Expired)
      $expiredSecrets = @($expired | Where-Object Type -EQ 'Secret' | ForEach-Object KeyId)
      $expiredCertificates = @($expired | Where-Object Type -EQ 'Certificate' | ForEach-Object KeyId)
      [ordered]@{
        displayName        = $record.DisplayName
        appId              = $record.AppId
        objectId           = $record.ObjectId
        createdDateTime    = & $formatDate $record.CreatedDateTime
        signInAudience     = $record.SignInAudience
        publisherDomain    = $record.PublisherDomain
        notes              = $record.Notes
        secretCount        = $record.SecretCount
        certCount          = $record.CertCount
        fedCount           = $record.FedCount
        expiredSecretCount = $record.ExpiredSecretCount
        expiredCertCount   = $record.ExpiredCertCount
        expiredCredCount   = $record.ExpiredCredCount
        nextExpiry         = & $formatDate $record.NextExpiry
        daysToExpiry       = $record.DaysToExpiry
        expiryStatus       = $record.ExpiryStatus
        lastSignIn         = & $formatDate $record.LastSignIn
        daysSinceSignIn    = $record.DaysSinceSignIn
        activityStatus     = $record.ActivityStatus
        isDisabled         = $record.IsDisabled
        spAccountEnabled   = $record.SpAccountEnabled
        removeExpiredSecrets = Get-AppCredentialCleanupCommand -Type Secret -ObjectId $record.ObjectId -KeyId $expiredSecrets
        removeExpiredCerts = Get-AppCredentialCleanupCommand -Type Certificate -ObjectId $record.ObjectId -KeyId $expiredCertificates
        removeApp          = Get-AppCredentialCleanupCommand -Type Application -ObjectId $record.ObjectId
        credentialDetails  = @(foreach ($credential in $record.CredentialDetails) {
            [ordered]@{
              type      = $credential.Type
              name      = $credential.Name
              startDate = & $formatDate $credential.StartDate
              endDate   = & $formatDate $credential.EndDate
              hint      = $credential.Hint
              keyId     = $credential.KeyId
              expired   = $credential.Expired
              removeCommand = if ($credential.Expired) { Get-AppCredentialCleanupCommand -Type $credential.Type -ObjectId $record.ObjectId -KeyId $credential.KeyId }
            }
          })
      }
    })
  # A closing tag inside a JSON string would end the script block; escape the slash.
  $data = (ConvertTo-Json -InputObject $rows -Depth 6 -Compress).Replace('</', '<\/')

  $summary = Get-AppCredentialSummary -InputObject $records
  $values = [ordered]@{
    TENANT              = [System.Net.WebUtility]::HtmlEncode($TenantId)
    GENERATED           = $GeneratedAt.ToString('yyyy-MM-dd HH:mm:ss', [cultureinfo]::InvariantCulture)
    INACTIVE_DAYS       = $InactiveDays
    EXPIRY_WARNING_DAYS = $ExpiryWarningDays
    SIGN_IN_SOURCE      = [System.Net.WebUtility]::HtmlEncode($source)
    TOTAL_APPS          = $summary.Total
    EXPIRED_APPS        = $summary.Expired
    EXPIRING_APPS       = $summary.ExpiringSoon
    INACTIVE_APPS       = $summary.Inactive
    DEACTIVATED_APPS    = $summary.Deactivated
    NO_SIGN_IN_APPS     = $summary.NoSignIn
    NO_CREDENTIAL_APPS  = $summary.NoCredentials
    EXPIRED_CREDENTIALS = $summary.ExpiredCredentials
  }
  $html = Get-AppCredentialReportTemplate
  foreach ($name in $values.Keys) { $html = $html.Replace("__${name}__", [string]$values[$name]) }
  # Last, so that an app whose name looks like a placeholder is not rewritten.
  return $html.Replace('__DATA__', $data)
}
