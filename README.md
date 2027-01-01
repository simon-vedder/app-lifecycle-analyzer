# App Lifecycle Analyzer

![Every app registration in your tenant with its credentials, their expiry and when it was last used, in one HTML report](docs/images/hero.png)

![PowerShell](https://img.shields.io/badge/PowerShell-7%2B-5391FE?logo=powershell&logoColor=white)
![Microsoft Entra ID](https://img.shields.io/badge/Microsoft-Entra_ID-0078D4?logo=microsoftazure&logoColor=white)
![Access: read-only](https://img.shields.io/badge/access-read--only-16a34a)
![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)
![Last commit](https://img.shields.io/github/last-commit/simon-vedder/app-lifecycle-analyzer)
![CI](https://github.com/simon-vedder/app-lifecycle-analyzer/actions/workflows/ci.yml/badge.svg)

**Read-only lifecycle audit for Microsoft Entra ID app registrations — in one HTML report.**

Scans every app registration in your tenant and produces a single self-contained, interactive HTML
report: per app its secrets, certificates and federated credentials, their expiry, last sign-in
activity, and copy-only remediation commands for cleaning up what's expired or unused. Nothing is
changed in your tenant — the report *shows* you the fix command and lets you copy it; you run it in a
write-scoped session yourself.

![The App Lifecycle Analyzer report — per-app credential expiry, activity status and cleanup commands](docs/screenshot.png)

> ▶ **See a sample:** open [`docs/sample-report.html`](docs/sample-report.html)
> in a browser — a fully populated demo report built from synthetic app
> registrations (no tenant was accessed).

## What it surfaces

- **Credential expiry** — secrets and certificates that are expired or expiring soon, per app.
- **Federated credentials** — apps using workload identity federation instead of secrets.
- **Sign-in activity** — when the app / service principal was last used (needs Entra ID P1/P2).
- **Cleanup commands** — copy-only `Remove-MgApplicationPassword` / cert removal, keyId-targeted, plus
  bulk "remove all expired" — never executed by the tool.

## Usage

One file, nothing to clone:

```powershell
Invoke-WebRequest https://raw.githubusercontent.com/simon-vedder/app-lifecycle-analyzer/main/dist/Invoke-AppLifecycleAudit.ps1 -OutFile Invoke-AppLifecycleAudit.ps1
./Invoke-AppLifecycleAudit.ps1
```

It needs PowerShell 7.2 and the module `Microsoft.Graph.Authentication`, which it offers to install.

The report opens in your browser: search, filter (has secret / cert / federated / none), and sort by
credential exposure. Click an app for detail and copy the exact remediation command.

Every parameter, with the permissions and the examples, is in the
**[script reference](docs/commands/Invoke-AppLifecycleAudit.md)** — generated from the script's own
comment-based help, so it cannot drift from what you downloaded.

## Permissions

Read-only Microsoft Graph delegated scopes:
`Application.Read.All`, `Directory.Read.All`, `AuditLog.Read.All` (sign-in activity needs Entra ID P1/P2).

The script never asks for a write scope. To run a cleanup command from the report, sign in with
`Application.ReadWrite.All` yourself; the report shows the line. Those commands use the module
`Microsoft.Graph.Applications`.

## How it is built

`dist/Invoke-AppLifecycleAudit.ps1` is generated. Change the sources and rebuild:

| Path | What it is |
|---|---|
| `src/Invoke-AppLifecycleAudit.ps1` | help, parameters and main body of the script |
| `src/AppLifecycleAnalyzer/` | the module: `Connect-AppLifecycleAnalyzer`, `Get-AppCredential`, `Export-AppCredentialReport` |
| `tools/Build-StandaloneScript.ps1` | puts both into the one file in `dist/` |
| `tools/New-CommandReference.ps1` | writes the script reference from the help |
| `tools/New-SampleReport.ps1` | runs the script against a made-up tenant and writes the sample report |
| `tests/` | Pester tests against a synthetic tenant |

If you want the findings as objects, import the module from a clone:

```powershell
Import-Module ./src/AppLifecycleAnalyzer
Connect-AppLifecycleAnalyzer
Get-AppCredential | Where-Object ExpiryStatus -eq 'Expired'
```

`AppLifecycleAnalyzer.ps1` in the root is superseded. It stays for the blog post that links here and gets no
further changes. Use the file in `dist/`: two cleanup commands in the old report are wrong.

## Related

- **[Reference](docs/reference.md)** — every value the report can show, and what it means
- **[Tool page](https://simonvedder.com/tools/app-lifecycle-analyzer/)** — what it finds and why, with a sample report you can open.
- **[Least Privilege Studio](https://github.com/simon-vedder/least-privilege-studio)** — Azure RBAC least-privilege tooling.
- **[RiskyRolesAnalyzer](https://github.com/simon-vedder/risky-roles-analyzer)** — the same idea for privileged role assignments.
- Write-up: [App Lifecycle Analysis for Entra ID](https://simonvedder.com/app-lifecycle-analysis-for-entra-id/)

---
by [Simon Vedder](https://simonvedder.com)
