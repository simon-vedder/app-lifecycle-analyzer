# Runs one cleanup command with the real Graph cmdlets and prints the writes it would send.
# The pipeline step answers every request itself and never calls the next one, so nothing reaches
# the network. Runs in its own process, so the fake sign-in cannot replace a real session.
param(
  [Parameter(Mandatory)][string]$CommandPath,
  [Parameter(Mandatory)][string]$KeyCredentialsPath,
  [switch]$FailRead
)

$ErrorActionPreference = 'Continue'
Import-Module Microsoft.Graph.Authentication, Microsoft.Graph.Applications
Connect-MgGraph -AccessToken (ConvertTo-SecureString 'not-a-token' -AsPlainText -Force) -NoWelcome

$global:KeyCredentials = Get-Content -Path $KeyCredentialsPath -Raw
$global:FailRead = [bool]$FailRead
$global:Writes = [System.Collections.Generic.List[string]]::new()
$global:Answer = {
  param($Request, $Callback, $Next)
  $null = $Callback, $Next
  $response = [System.Net.Http.HttpResponseMessage]::new(204)
  if ($Request.Method.Method -eq 'GET') {
    $response.StatusCode = if ($global:FailRead) { 403 } else { 200 }
    $body = if ($global:FailRead) { '{"error":{"code":"Forbidden","message":"no"}}' } else { "{`"keyCredentials`":$global:KeyCredentials}" }
    $response.Content = [System.Net.Http.StringContent]::new($body, [System.Text.Encoding]::UTF8, 'application/json')
  }
  else {
    $text = if ($Request.Content) { $Request.Content.ReadAsStringAsync().Result -replace '\r?\n\s*' -replace '": ', '":' }
    $global:Writes.Add("$($Request.Method.Method) $($Request.RequestUri.AbsolutePath -replace '^/v1\.0') $text".TrimEnd())
  }
  $response.RequestMessage = $Request
  [System.Threading.Tasks.Task]::FromResult($response)
}
# A script block stored as a default value is run to get the value, so it takes one more around it.
$PSDefaultParameterValues['*-MgApplication*:HttpPipelinePrepend'] = { $global:Answer }
# Second lock: should the step above ever not apply, the request ends at a closed local port.
$PSDefaultParameterValues['*-MgApplication*:Proxy'] = 'http://127.0.0.1:9'

try { $null = . ([scriptblock]::Create((Get-Content -Path $CommandPath -Raw))) 2>&1 } catch { $null = $_ }
$global:Writes | ForEach-Object { "SENT $_" }
'DONE'
