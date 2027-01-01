<#
.SYNOPSIS
Generate the script reference under docs/commands from the script's own help.

.DESCRIPTION
The reference is generated, never hand-edited: the comment-based help at the top of the script
people download is the single source, so the documentation cannot drift from it.
Run it after changing the help or the parameters, and commit the result.

This tool is one file, so there is one page. Get-Help on a .ps1 returns the same shape as for a
function, which is why this reads like the generator in the module-shaped tools.

The pages under simonvedder.com/tools are built from docs/commands by the site's own sync, not by
this script: run `npm run tools:commands` in the site repository after committing the result.

.PARAMETER ScriptPath
The script to document. Default: dist/Invoke-AppLifecycleAudit.ps1.

.PARAMETER Check
Generate into memory and compare against docs/commands. Exits non-zero on a difference instead of
writing anything.

.EXAMPLE
./tools/New-CommandReference.ps1

.EXAMPLE
./tools/New-CommandReference.ps1 -Check
#>
[CmdletBinding()]
param(
  [Parameter()]
  [string]$ScriptPath = (Join-Path $PSScriptRoot '..' 'dist' 'Invoke-AppLifecycleAudit.ps1'),

  [Parameter()]
  [switch]$Check
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not (Test-Path -Path $ScriptPath)) { throw "No script at $ScriptPath." }

$common = @(
  'Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ProgressAction',
  'ErrorVariable', 'WarningVariable', 'InformationVariable', 'OutVariable', 'OutBuffer',
  'PipelineVariable', 'WhatIf', 'Confirm'
)

function Format-HelpText {
  # Help text arrives as an array of objects with a Text property, or as plain strings.
  param([Parameter()][AllowNull()]$Text)
  $parts = @($Text | ForEach-Object { if ($null -eq $_) { '' } elseif ($_ -is [string]) { $_ } else { [string]$_.Text } })
  $joined = ($parts -join "`n").Trim()
  return ($joined -replace "`r`n", "`n")
}

function Format-Cell {
  # One table cell: no line breaks, no unescaped pipes.
  param([Parameter()][AllowNull()][string]$Text)
  if (-not $Text) { return '' }
  return (($Text -replace '\s*\n\s*', ' ') -replace '\|', '\|').Trim()
}

# An undocumented parameter and a missing example both render as a hole on the published page -
# an empty table cell, or a code block with nothing in it. Neither breaks the build, so both stay
# broken until somebody reads the site. Collected here and reported at the end instead.
$gaps = [System.Collections.Generic.List[string]]::new()

$item = Get-Item -Path $ScriptPath
$name = $item.Name
$help = Get-Help -Name $item.FullName -Full
$lines = [System.Collections.Generic.List[string]]::new()

$lines.Add("# $name")
$lines.Add('')
$synopsis = Format-HelpText $help.Synopsis
if ($synopsis) { $lines.Add("> $synopsis"); $lines.Add('') }

$description = Format-HelpText $help.Description
if ($description) { $lines.Add($description); $lines.Add('') }

$lines.Add('## Syntax')
$lines.Add('')
$lines.Add('```powershell')
# Get-Command -Syntax renders the parameter sets as text; the help object does not. A script's
# syntax carries the absolute path it was read from, and an alias line. Neither means anything to
# a reader, so both are reduced to how the file is actually called.
foreach ($set in @((Get-Command -Name $item.FullName -Syntax) -split "`r?`n")) {
  $text = $set.Trim()
  if ($text -match '\(alias\)') { continue }
  $text = $text.Replace($item.FullName, "./$name")
  if ($text) { $lines.Add($text); $lines.Add('') }
}
while ($lines.Count -and $lines[$lines.Count - 1] -eq '') { $lines.RemoveAt($lines.Count - 1) }
$lines.Add('```')
$lines.Add('')

$notes = Format-HelpText $help.alertSet.alert
if ($notes -notmatch 'RequiredPermissions\s*:') { $gaps.Add("$name`: no RequiredPermissions in .NOTES") }
if ($notes) {
  $lines.Add('## Requirements and notes')
  $lines.Add('')
  $lines.Add($notes)
  $lines.Add('')
}

$parameters = @($help.parameters.parameter | Where-Object { $_.name -notin $common })
$lines.Add('## Parameters')
$lines.Add('')
if ($parameters.Count) {
  $lines.Add('| Name | Type | Required | Pipeline | Default | Description |')
  $lines.Add('|---|---|---|---|---|---|')
  foreach ($parameter in $parameters) {
    $type = [string]$parameter.type.name
    $required = if ("$($parameter.required)" -eq 'true') { 'yes' } else { 'no' }
    $pipeline = if ("$($parameter.pipelineInput)" -like '*true*') { 'yes' } else { 'no' }
    $default = Format-Cell ([string]$parameter.defaultValue)
    if ($default -in '', 'None', 'False') { $default = '' }
    $text = Format-Cell (Format-HelpText $parameter.description)
    if (-not $text) { $gaps.Add("$name -$($parameter.name): no description") }
    $lines.Add("| ``-$($parameter.name)`` | $type | $required | $pipeline | $default | $text |")
  }
}
else {
  $lines.Add('This script takes no parameters of its own.')
}
$lines.Add('')

$examples = @($help.examples.example | Where-Object { $_ -and (Format-HelpText $_.code) })
if (-not $examples.Count) { $gaps.Add("$name`: no examples") }
if ($examples.Count) {
  $lines.Add('## Examples')
  $lines.Add('')
  $index = 0
  foreach ($example in $examples) {
    $index++
    $code = ((Format-HelpText $example.code) -replace '^PS>\s*', '').Trim()
    $remark = Format-HelpText $example.remarks
    $lines.Add("### Example $index")
    $lines.Add('')
    $lines.Add('```powershell')
    $lines.Add($code)
    $lines.Add('```')
    if ($remark) { $lines.Add(''); $lines.Add($remark) }
    $lines.Add('')
  }
}

$lines.Add('---')
$lines.Add('')
$lines.Add('[README](../../README.md) | [Tool page](https://simonvedder.com/tools/app-lifecycle-analyzer/)')
$lines.Add('')
$source = if ($item.Directory.Name -eq 'dist') { "``src/$name``" } else { 'the script' }
$lines.Add("*Generated from the comment-based help by ``tools/New-CommandReference.ps1``. Edit the help in $source, not this file.*")

$page = ($lines -join "`n").TrimEnd() + "`n"

$fileName = "$($item.BaseName).md"
$target = Join-Path $repoRoot 'docs' 'commands'
$targetFile = Join-Path $target $fileName

if ($gaps.Count) {
  Write-Warning "The published reference would have $($gaps.Count) hole(s):"
  $gaps | ForEach-Object { Write-Warning "  $_" }
}

if ($Check) {
  if ($gaps.Count) {
    throw "The help has $($gaps.Count) undocumented spot(s). Fix the comment-based help, run ./tools/New-CommandReference.ps1 and commit the result."
  }
  if (-not (Test-Path -Path $targetFile)) {
    throw "Missing docs/commands/$fileName. Run ./tools/New-CommandReference.ps1 and commit the result."
  }
  $current = (Get-Content -Path $targetFile -Raw) -replace "`r`n", "`n"
  if ($current -ne $page) {
    throw "docs/commands/$fileName is out of date. Run ./tools/New-CommandReference.ps1 and commit the result."
  }
  "The script reference matches the help of $name."
  return
}

$null = New-Item -ItemType Directory -Path $target -Force
Set-Content -Path $targetFile -Value $page -Encoding utf8 -NoNewline
"Wrote docs/commands/$fileName from the help of $name."
