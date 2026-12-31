@{
  RootModule           = 'AppLifecycleAnalyzer.psm1'
  ModuleVersion        = '2.0.0'
  CompatiblePSEditions = @('Core')
  GUID                 = 'ba0b7dd2-1b71-4d0e-a7bb-89e42b01638b'
  Author               = 'Simon Vedder'
  CompanyName          = 'Simon Vedder'
  Copyright            = '(c) 2026 Simon Vedder. MIT License.'
  Description          = 'Reads every Entra ID app registration with its credentials, their expiry and the last sign-in, and writes one HTML report.'
  PowerShellVersion    = '7.2'
  RequiredModules      = @(
    @{ ModuleName = 'Microsoft.Graph.Authentication'; ModuleVersion = '2.15.0' }
  )
  FunctionsToExport    = @(
    'Connect-AppLifecycleAnalyzer'
    'Export-AppCredentialReport'
    'Get-AppCredential'
  )
  CmdletsToExport      = @()
  VariablesToExport    = @()
  AliasesToExport      = @()
  PrivateData          = @{
    PSData = @{
      LicenseUri = 'https://github.com/simon-vedder/app-lifecycle-analyzer/blob/main/LICENSE'
      ProjectUri = 'https://github.com/simon-vedder/app-lifecycle-analyzer'
    }
  }
}
