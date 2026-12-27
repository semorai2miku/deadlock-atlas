# Render WPF in memory. No installation, updates or registry changes.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$output = (New-Item -ItemType Directory -Path (Join-Path $root 'build\installer\previews') -Force).FullName
$pubspec = Get-Content -Raw -LiteralPath (Join-Path $root 'pubspec.yaml')
if ($pubspec -notmatch '(?m)^version:\s*(\d+\.\d+\.\d+)') { throw 'Missing version' }
$verify = Join-Path $output 'VerifySetup.exe'
& (Join-Path $PSScriptRoot 'compile.ps1') -Entry VerifySetup -Version $Matches[1] -Destination $verify
& $verify $output
if ($LASTEXITCODE -ne 0) { throw 'Setup preview failed.' }
