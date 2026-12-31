# Reference: what the report says

Every value the report can show, and what it means. The script holds no state of its own, so
this is the whole vocabulary.

## Where the state lives

**Nowhere.** One run is one point in time. Nothing is written into the tenant, no tag is set, and
there is no file the next run reads. The deliverable is one self-contained HTML file with no
external resources, so it works offline and can be sent to the person who owns the app.

## ExpiryStatus

About the credentials of one app registration, measured against `-ExpiryWarningDays`, 30 by
default.

| Value | Meaning |
|---|---|
| `Valid` | the next credential to expire is further out than the warning window |
| `Expiring soon` | at least one credential expires inside the window |
| `Expired` | at least one credential has already expired |
| `No expiry` | the registration has only federated credentials, which do not expire |
| `No credentials` | the registration has no secret, no certificate and no federated credential |

The earliest end date decides: one expired secret marks the app `Expired` even when a newer one is
still valid. Days are rounded down, so a secret that ran out this morning is at -1.

## ActivityStatus

Whether the app is in use, measured against `-InactiveDays`, 90 by default. Read from the report
endpoint with the recent sign-in logs laid over it, because neither source is complete on its
own. Needs Entra ID P1 or P2.

| Value | Meaning |
|---|---|
| `Disabled` | the service principal carries the deactivated flag. The strongest signal, and it overrides the rest |
| `Active` | last sign-in inside the window |
| `Inactive` | last sign-in outside the window |
| `No sign-ins recorded` | a service principal exists but has never signed in, or the tenant has no licence for the data |
| `No service principal` | a registration nobody ever consented to. It cannot sign in because there is nothing to sign in |
| `Unknown` | the service principals could not be read, so there is no honest answer |

`No sign-ins recorded` and `No service principal` are named rather than left blank on purpose.
A blank cell reads as "fine" and neither of these is.

## The cleanup commands

Every row carries the command that would remove what it found, with the `keyId`s from the report
filled in, so it removes what you saw and nothing that expired since.

| Finding | Command | Why this one |
|---|---|---|
| secret | `Remove-MgApplicationPassword`, one line per secret | Graph has a call for it |
| certificate | `Get-MgApplication`, then `Update-MgApplication -KeyCredentials` with the ones to keep | `Remove-MgApplicationKey` wants a proof signed with a certificate that is still valid |
| whole app | `Remove-MgApplication` | the app can be restored for 30 days |

They need the module `Microsoft.Graph.Applications`, the delegated scope `Application.ReadWrite.All`,
and an account that owns the app or holds Cloud Application Administrator.

**The script never runs one.** In the session it opens it could not: the scopes it asks for do not
permit a write, and there is no switch that changes that. To run a command, sign in with
`Application.ReadWrite.All` yourself.

## What it reads

Three delegated Microsoft Graph scopes, and nothing in Azure:

| Scope | For |
|---|---|
| `Application.Read.All` | registrations, their secrets, certificates and federated credentials |
| `Directory.Read.All` | service principals and the deactivated flag |
| `AuditLog.Read.All` | sign-in activity |

## What it never does

- write anything to the tenant, or ask for a scope that could
- execute a cleanup command
- store findings between runs
- call anything but Microsoft Graph
