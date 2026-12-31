#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

BeforeAll {
  $repoRoot = Split-Path -Path $PSScriptRoot -Parent
  Import-Module (Join-Path $repoRoot 'src' 'AppLifecycleAnalyzer' 'AppLifecycleAnalyzer.psd1') -Force -ErrorAction Stop

  # A tenant made of hashtables, the shape Invoke-MgGraphRequest returns. Dates are relative to now.
  function New-Tenant {
    $day = { param($Days) [datetime]::UtcNow.AddDays($Days).ToString('o') }
    $app = {
      param($Id, $Name, $Secrets = @(), $Certificates = @())
      @{ id = "obj-$Id"; appId = "app-$Id"; displayName = $Name; createdDateTime = (& $day -400)
        passwordCredentials = $Secrets; keyCredentials = $Certificates; notes = $null
      }
    }
    @{
      applications = @(
        (& $app 'expired' 'Expired </script><b>' @(
          @{ keyId = 'k-old'; displayName = 'old'; hint = 'abc'; endDateTime = (& $day -10) }
          @{ keyId = 'k-new'; displayName = 'new'; hint = 'def'; endDateTime = (& $day 300) }))
        (& $app 'soon' 'Soon' @() @(@{ keyId = 'c-1'; endDateTime = (& $day 10); customKeyIdentifier = 'AAECAwQFBgcICQoLDA0ODxAREhM=' }))
        (& $app 'fed' 'Federated __TENANT__')
        (& $app 'off' 'Switched off')
        (& $app 'orphan' 'No principal')
      )
      disabled     = @(@{ appId = 'app-off'; isDisabled = $true }, @{ appId = 'app-fed'; isDisabled = $false })
      principals   = @('expired', 'soon', 'fed', 'off' | ForEach-Object { @{ id = "sp-$_"; appId = "app-$_"; accountEnabled = $true } })
      report       = @(
        @{ appId = 'app-expired'; lastSignInActivity = @{ lastSignInDateTime = (& $day -200) }; delegatedClientSignInActivity = $null }
        @{ appId = 'app-soon'; lastSignInActivity = @{ lastSignInDateTime = (& $day -200) } }
        @{ appId = 'app-off'; lastSignInActivity = @{ lastSignInDateTime = (& $day -1) } }
      )
      log          = @(@{ appId = 'app-soon'; createdDateTime = (& $day -2) })
      federated    = @{ 'obj-fed' = @(@{ id = 'f-1'; name = 'gh'; issuer = 'https://issuer'; subject = 'repo:x' }) }
      failing      = @()
    }
  }

  # Everything goes through Invoke-MgGraphRequest, so this one mock is the whole tenant.
  $graph = {
    $path = ($Uri -replace '^https://graph\.microsoft\.com/', '') -replace '\?.*$', ''
    if ($path -in $Tenant.failing) { throw "403 $path" }
    switch -Regex ($path) {
      '^v1\.0/applications/(.+)/federatedIdentityCredentials$' { return @{ value = @($Tenant.federated[$Matches[1]]) } }
      '^v1\.0/applications$' {
        # Two pages, so that paging is part of every run.
        if ($Uri -match 'page=2') { return @{ value = @($Tenant.applications | Select-Object -Skip 2) } }
        return @{ value = @($Tenant.applications | Select-Object -First 2); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/applications?page=2' }
      }
      '^beta/applications$' { return @{ value = $Tenant.disabled } }
      '^v1\.0/servicePrincipals$' { return @{ value = $Tenant.principals } }
      '^beta/reports/' { return @{ value = $Tenant.report } }
      '^beta/auditLogs/signIns$' { return @{ value = $Tenant.log } }
      default { throw "Unexpected request: $Uri" }
    }
  }
}

Describe 'Get-AppCredential' {
  BeforeEach {
    $Tenant = New-Tenant
    Mock -ModuleName AppLifecycleAnalyzer Invoke-MgGraphRequest $graph
  }

  It 'returns one record per registration across pages' {
    @(Get-AppCredential).AppId | Should -Be 'app-expired', 'app-soon', 'app-fed', 'app-off', 'app-orphan'
  }

  It 'reads <App> as <Expiry> and <Activity>' -ForEach @(
    @{ App = 'app-expired'; Expiry = 'Expired'; Activity = 'Inactive' }
    @{ App = 'app-soon'; Expiry = 'Expiring soon'; Activity = 'Active' }
    @{ App = 'app-fed'; Expiry = 'No expiry'; Activity = 'No sign-ins recorded' }
    @{ App = 'app-off'; Expiry = 'No credentials'; Activity = 'Disabled' }
    @{ App = 'app-orphan'; Expiry = 'No credentials'; Activity = 'No service principal' }
  ) {
    $record = Get-AppCredential | Where-Object AppId -EQ $App
    $record.ExpiryStatus | Should -Be $Expiry
    $record.ActivityStatus | Should -Be $Activity
  }

  It 'counts only the expired credentials of an app as expired' {
    $record = Get-AppCredential | Where-Object AppId -EQ 'app-expired'
    $record.SecretCount | Should -Be 2
    $record.ExpiredSecretCount | Should -Be 1
    ($record.CredentialDetails | Where-Object Expired).KeyId | Should -Be 'k-old'
  }

  It 'shows a certificate by the thumbprint the portal shows' {
    $record = Get-AppCredential | Where-Object AppId -EQ 'app-soon'
    $record.CredentialDetails[0].Hint | Should -Be '000102030405060708090A0B0C0D0E0F10111213'
  }

  It 'applies the thresholds it was given' {
    $records = Get-AppCredential -InactiveDays 365 -ExpiryWarningDays 5
    ($records | Where-Object AppId -EQ 'app-soon').ExpiryStatus | Should -Be 'Valid'
    ($records | Where-Object AppId -EQ 'app-expired').ActivityStatus | Should -Be 'Active'
  }

  It 'says Unknown, not "No service principal", when principals cannot be read' {
    $Tenant.failing = @('v1.0/servicePrincipals')
    $records = Get-AppCredential -WarningVariable warnings -WarningAction SilentlyContinue
    ($records | Where-Object AppId -EQ 'app-orphan').ActivityStatus | Should -Be 'Unknown'
    "$warnings" | Should -Match 'service principals'
  }

  It 'keeps going without sign-in data and names the source as unavailable' {
    $Tenant.failing = @('beta/reports/servicePrincipalSignInActivities', 'beta/auditLogs/signIns')
    $records = @(Get-AppCredential -WarningAction SilentlyContinue)
    $records.Count | Should -Be 5
    $records[0].Audit.SignInSource | Should -Be 'unavailable'
  }

  It 'warns when federated credentials of an app cannot be read' {
    $Tenant.failing = @('v1.0/applications/obj-fed/federatedIdentityCredentials')
    $null = Get-AppCredential -WarningVariable warnings -WarningAction SilentlyContinue
    "$warnings" | Should -Match '1 app\(s\)'
  }

  It 'fails when the registrations themselves cannot be read' {
    $Tenant.failing = @('v1.0/applications')
    { Get-AppCredential } | Should -Throw '*403*'
  }

  It 'returns nothing for a tenant without registrations' {
    $Tenant.applications = @()
    @(Get-AppCredential).Count | Should -Be 0
  }
}

Describe 'Expiry and activity rules' {
  It '<Hours> hours from now is <Status> at <Days> days' -ForEach @(
    @{ Hours = -10; Status = 'Expired'; Days = -1 }
    @{ Hours = 10; Status = 'Expiring soon'; Days = 0 }
    @{ Hours = 24 * 30 + 1; Status = 'Expiring soon'; Days = 30 }
    @{ Hours = 24 * 31 + 1; Status = 'Valid'; Days = 31 }
  ) {
    InModuleScope AppLifecycleAnalyzer -Parameters $_ {
      $now = [datetime]::UtcNow
      $result = Resolve-ExpiryStatus -EndDate @($now.AddHours($Hours)) -FederatedCount 0 -WarningDays 30 -Now $now
      $result.Status | Should -Be $Status
      $result.Days | Should -Be $Days
    }
  }

  It 'puts strings, local and UTC dates on the same clock' {
    InModuleScope AppLifecycleAnalyzer {
      $utc = [datetime]::new(2026, 7, 1, 12, 0, 0, [DateTimeKind]::Utc)
      ConvertTo-UtcDateTime -Value '2026-07-01T12:00:00Z' | Should -Be $utc
      ConvertTo-UtcDateTime -Value '2026-07-01T14:00:00+02:00' | Should -Be $utc
      ConvertTo-UtcDateTime -Value $utc.ToLocalTime() | Should -Be $utc
      ConvertTo-UtcDateTime -Value $null | Should -BeNullOrEmpty
    }
  }
}

Describe 'Export-AppCredentialReport' {
  BeforeEach {
    $Tenant = New-Tenant
    Mock -ModuleName AppLifecycleAnalyzer Invoke-MgGraphRequest $graph
    $path = Join-Path $TestDrive 'report.html'
  }

  It 'writes a page whose data can be read back' {
    $file = Get-AppCredential | Export-AppCredentialReport -Path $path -TenantId 'contoso'
    $html = Get-Content -Path $file.FullName -Raw
    $data = [regex]::Match($html, '(?m)^const DATA = (.*);$').Groups[1].Value | ConvertFrom-Json
    $data.Count | Should -Be 5
    $data[0].displayName | Should -Be 'Expired </script><b>'
    $html | Should -Match 'Tenant: contoso'
  }

  It 'keeps tenant text from ending the script block or being taken for a placeholder' {
    $file = Get-AppCredential | Export-AppCredentialReport -Path $path -TenantId 'contoso'
    $html = Get-Content -Path $file.FullName -Raw
    [regex]::Matches($html, '</script>').Count | Should -Be 1
    $html | Should -Match 'Federated __TENANT__'
    $html.Replace('Federated __TENANT__', '') | Should -Not -Match '__[A-Z_]+__'
  }

  It 'names the thresholds the records were calculated with' {
    $file = Get-AppCredential -InactiveDays 45 -ExpiryWarningDays 7 | Export-AppCredentialReport -Path $path -TenantId 'contoso'
    $html = Get-Content -Path $file.FullName -Raw
    $html | Should -Match 'const INACTIVE_DAYS = 45;'
    $html | Should -Match 'const EXPIRY_WARNING_DAYS = 7;'
  }

  It 'writes valid data for <Count> record(s)' -ForEach @(@{ Count = 0 }, @{ Count = 1 }) {
    $records = @(Get-AppCredential | Select-Object -First $Count)
    $file = $records | Export-AppCredentialReport -Path $path -TenantId 'contoso'
    $json = [regex]::Match((Get-Content -Path $file.FullName -Raw), '(?m)^const DATA = (.*);$').Groups[1].Value
    $json | Should -Match '^\[.*\]$'
    @($json | ConvertFrom-Json).Count | Should -Be $Count
  }

  It 'keeps the CSV export from handing a formula to a spreadsheet' -Skip:(-not (Get-Command node -ErrorAction SilentlyContinue)) {
    $html = Get-Content -Path (Join-Path $repoRoot 'src' 'AppLifecycleAnalyzer' 'Resources' 'report.html') -Raw
    $function = [regex]::Match($html, '(?s)const escCsv = .*?\n  \};').Value
    $function | Should -Not -BeNullOrEmpty
    $output = ($function + ' console.log(["=1+1", " @x", "-a", "App \"1\"", -5, null].map(escCsv).join("|"))') | node -
    $output | Should -Be '"''=1+1"|"'' @x"|"''-a"|"App ""1"""|"-5"|'
  }

  It 'loads nothing from outside' {
    $file = Get-AppCredential | Export-AppCredentialReport -Path $path -TenantId 'contoso'
    (Get-Content -Path $file.FullName -Raw) -cmatch '(src=|<link|@import|url\(|fetch\()' | Should -BeFalse
  }
}

Describe 'Cleanup commands' {
  BeforeDiscovery {
    $cases = (Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot 'fixtures' 'cleanup-commands.psd1')).Cases
    $noGraph = -not (Get-Module -ListAvailable Microsoft.Graph.Applications)
  }

  BeforeAll {
    $fixture = Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot 'fixtures' 'cleanup-commands.psd1')
    function Invoke-Captured {
      param([string]$Command, [switch]$FailRead)
      $commandPath = Join-Path $TestDrive 'command.txt'
      $keysPath = Join-Path $TestDrive 'keys.json'
      Set-Content -Path $commandPath -Value $Command
      Set-Content -Path $keysPath -Value $fixture.KeyCredentials
      $output = @(pwsh -NoProfile -File (Join-Path $PSScriptRoot 'fixtures' 'Invoke-CapturedCommand.ps1') -CommandPath $commandPath -KeyCredentialsPath $keysPath -FailRead:$FailRead)
      $output[-1] | Should -Be 'DONE'
      @($output | Where-Object { $_ -like 'SENT *' } | ForEach-Object { $_.Substring(5) })
    }
  }

  It 'writes the text for <Name>' -ForEach $cases {
    InModuleScope AppLifecycleAnalyzer -Parameters $_ {
      Get-AppCredentialCleanupCommand -Type $Type -ObjectId 'aaaaaaaa-0000-0000-0000-000000000001' -KeyId $KeyId | Should -BeExactly ($Command -replace "`r`n", "`n")
    }
  }

  It 'sends exactly the expected request for <Name>' -ForEach $cases -Skip:$noGraph {
    Invoke-Captured -Command $Command | Should -BeExactly $Sends
  }

  It 'writes nothing when the certificates cannot be read' -Skip:$noGraph {
    Invoke-Captured -Command $fixture.Cases[2].Command -FailRead | Should -BeNullOrEmpty
  }

  It 'offers a command for expired credentials only' {
    $Tenant = New-Tenant
    Mock -ModuleName AppLifecycleAnalyzer Invoke-MgGraphRequest $graph
    $file = Get-AppCredential | Export-AppCredentialReport -Path (Join-Path $TestDrive 'cleanup.html') -TenantId 'contoso'
    $data = [regex]::Match((Get-Content -Path $file.FullName -Raw), '(?m)^const DATA = (.*);$').Groups[1].Value | ConvertFrom-Json
    $data[0].removeExpiredSecrets | Should -Match "'k-old'"
    $data[0].removeExpiredSecrets | Should -Not -Match "'k-new'"
    $data[0].removeExpiredCerts | Should -BeNullOrEmpty
    ($data[0].credentialDetails | Where-Object keyId -EQ 'k-old').removeCommand | Should -Match "'k-old'"
    ($data[0].credentialDetails | Where-Object keyId -EQ 'k-new').removeCommand | Should -BeNullOrEmpty
    $data[1].removeExpiredCerts | Should -BeNullOrEmpty
  }
}

Describe 'Connect-AppLifecycleAnalyzer' {
  BeforeEach {
    $script:context = $null
    Mock -ModuleName AppLifecycleAnalyzer Get-MgContext { $script:context }
    Mock -ModuleName AppLifecycleAnalyzer Connect-MgGraph { $script:context = @{ TenantId = 'tenant-1'; Account = 'me'; Scopes = $Scopes } }
  }

  It 'asks for the three read scopes and nothing else' {
    $null = Connect-AppLifecycleAnalyzer
    Should -Invoke -ModuleName AppLifecycleAnalyzer Connect-MgGraph -Times 1 -Exactly -ParameterFilter {
      ($Scopes | Sort-Object) -join ' ' -eq 'Application.Read.All AuditLog.Read.All Directory.Read.All'
    }
  }

  It 'reuses a session that has the scopes, unless another tenant is asked for' {
    $null = Connect-AppLifecycleAnalyzer
    $null = Connect-AppLifecycleAnalyzer -TenantId 'tenant-1'
    Should -Invoke -ModuleName AppLifecycleAnalyzer Connect-MgGraph -Times 1 -Exactly
    $null = Connect-AppLifecycleAnalyzer -TenantId 'tenant-2'
    Should -Invoke -ModuleName AppLifecycleAnalyzer Connect-MgGraph -Times 2 -Exactly
  }
}

Describe 'The standalone script' {
  BeforeAll {
    $scriptPath = Join-Path $repoRoot 'dist' 'Invoke-AppLifecycleAudit.ps1'
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$null)
    $calls = @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true))
    $names = @($calls | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Sort-Object -Unique)
    $defined = @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true).Name)
  }

  It 'matches the module sources' {
    { & (Join-Path $repoRoot 'tools' 'Build-StandaloneScript.ps1') -Check } | Should -Not -Throw
  }

  It 'calls no command that it neither defines nor can rely on' {
    $known = $defined + @('Get-MgContext', 'Connect-MgGraph', 'Invoke-MgGraphRequest')
    foreach ($name in $names | Where-Object { $_ -notin $known }) {
      (Get-Command -Name $name -ErrorAction SilentlyContinue).Source | Should -Match '^(Microsoft\.PowerShell\.|PowerShellGet)' -Because "$name has to exist on a fresh machine"
    }
  }

  It 'never writes to Graph and never asks for a write scope' {
    $names | Where-Object { $_ -match '^(Remove|Update|New|Set|Add)-Mg' } | Should -BeNullOrEmpty
    foreach ($call in $calls | Where-Object { $_.GetCommandName() -eq 'Invoke-MgGraphRequest' }) { $call.Extent.Text | Should -Match '-Method GET' }
    $scopes = @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $args[0].Value -match '^\w+\.ReadWrite\.' }, $true))
    $scopes | Should -BeNullOrEmpty
  }
}
