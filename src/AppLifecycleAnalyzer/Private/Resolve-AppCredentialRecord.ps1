function Resolve-AppCredentialRecord {
  <#
  .SYNOPSIS
  One app registration as the object the report shows.
  .DESCRIPTION
  Pure: Graph data in, one typed object out, no calls. Every rule about expiry and activity is
  reached from here, which is what the tests run against.
  #>
  [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingPlainTextForPassword', 'FederatedCredential',
    Justification = 'Issuer and subject of a federated credential. There is no secret in it.')]
  [CmdletBinding()]
  [OutputType('AppLifecycleAnalyzer.AppCredential')]
  param(
    [Parameter(Mandatory)]
    $Application,

    [Parameter()]
    [AllowNull()]
    [AllowEmptyCollection()]
    [object[]]$FederatedCredential = @(),

    [Parameter()]
    [AllowNull()]
    $ServicePrincipal,

    [Parameter()]
    [ValidateSet('Present', 'Missing', 'Unknown')]
    [string]$ServicePrincipalState = 'Unknown',

    [Parameter()]
    [AllowNull()]
    [Nullable[datetime]]$LastSignIn,

    [Parameter()]
    [bool]$Deactivated,

    # Thresholds and sign-in source of the run. Travels with every record so that a report cannot
    # name other limits than the ones the statuses were calculated with.
    [Parameter(Mandatory)]
    [pscustomobject]$Audit,

    [Parameter()]
    [datetime]$Now = [datetime]::UtcNow
  )

  $Now = ConvertTo-UtcDateTime -Value $Now
  $credentials = [System.Collections.Generic.List[object]]::new()

  foreach ($kind in @(@{ Type = 'Secret'; Property = 'passwordCredentials' }, @{ Type = 'Certificate'; Property = 'keyCredentials' })) {
    foreach ($credential in @(Get-PropertyOrDefault -InputObject $Application -Name $kind.Property -Default @())) {
      if ($null -eq $credential) { continue }
      $end = ConvertTo-UtcDateTime -Value (Get-PropertyOrDefault -InputObject $credential -Name 'endDateTime')
      $hint = if ($kind.Type -eq 'Secret') { Get-PropertyOrDefault -InputObject $credential -Name 'hint' }
      else { ConvertTo-CertificateHint -Value (Get-PropertyOrDefault -InputObject $credential -Name 'customKeyIdentifier') }
      $credentials.Add([pscustomobject]@{
          Type      = $kind.Type
          Name      = Get-PropertyOrDefault -InputObject $credential -Name 'displayName'
          StartDate = ConvertTo-UtcDateTime -Value (Get-PropertyOrDefault -InputObject $credential -Name 'startDateTime')
          EndDate   = $end
          Hint      = $hint
          KeyId     = Get-PropertyOrDefault -InputObject $credential -Name 'keyId'
          Expired   = [bool]($end -and $end -lt $Now)
        })
    }
  }
  foreach ($credential in @($FederatedCredential)) {
    if ($null -eq $credential) { continue }
    $issuer = Get-PropertyOrDefault -InputObject $credential -Name 'issuer'
    $subject = Get-PropertyOrDefault -InputObject $credential -Name 'subject'
    $credentials.Add([pscustomobject]@{
        Type      = 'Federated'
        Name      = Get-PropertyOrDefault -InputObject $credential -Name 'name'
        StartDate = $null
        EndDate   = $null
        Hint      = "$issuer | $subject"
        KeyId     = Get-PropertyOrDefault -InputObject $credential -Name 'id'
        Expired   = $false
      })
  }

  $secrets = @($credentials | Where-Object Type -EQ 'Secret')
  $certificates = @($credentials | Where-Object Type -EQ 'Certificate')
  $federated = @($credentials | Where-Object Type -EQ 'Federated')
  $expiredSecrets = @($secrets | Where-Object Expired).Count
  $expiredCertificates = @($certificates | Where-Object Expired).Count

  $expiry = Resolve-ExpiryStatus -EndDate @($credentials | ForEach-Object EndDate) -FederatedCount $federated.Count -WarningDays $Audit.ExpiryWarningDays -Now $Now
  $activity = Resolve-ActivityStatus -Deactivated $Deactivated -LastSignIn $LastSignIn -ServicePrincipalState $ServicePrincipalState -InactiveDays $Audit.InactiveDays -Now $Now

  return [pscustomobject]@{
    PSTypeName         = 'AppLifecycleAnalyzer.AppCredential'
    DisplayName        = Get-PropertyOrDefault -InputObject $Application -Name 'displayName'
    AppId              = Get-PropertyOrDefault -InputObject $Application -Name 'appId'
    ObjectId           = Get-PropertyOrDefault -InputObject $Application -Name 'id'
    CreatedDateTime    = ConvertTo-UtcDateTime -Value (Get-PropertyOrDefault -InputObject $Application -Name 'createdDateTime')
    SignInAudience     = Get-PropertyOrDefault -InputObject $Application -Name 'signInAudience'
    PublisherDomain    = Get-PropertyOrDefault -InputObject $Application -Name 'publisherDomain'
    Notes              = Get-PropertyOrDefault -InputObject $Application -Name 'notes'
    SecretCount        = $secrets.Count
    CertCount          = $certificates.Count
    FedCount           = $federated.Count
    ExpiredSecretCount = $expiredSecrets
    ExpiredCertCount   = $expiredCertificates
    ExpiredCredCount   = $expiredSecrets + $expiredCertificates
    NextExpiry         = $expiry.NextExpiry
    DaysToExpiry       = $expiry.Days
    ExpiryStatus       = $expiry.Status
    LastSignIn         = $LastSignIn
    DaysSinceSignIn    = $activity.Days
    ActivityStatus     = $activity.Status
    IsDisabled         = $Deactivated
    SpAccountEnabled   = Get-PropertyOrDefault -InputObject $ServicePrincipal -Name 'accountEnabled'
    CredentialDetails  = $credentials.ToArray()
    Audit              = $Audit
  }
}
