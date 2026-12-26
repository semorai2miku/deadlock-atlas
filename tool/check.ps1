# Run from any directory with pwsh -File <path-to-client>/tool/check.ps1
[CmdletBinding()]
param([switch] $Offline)

$ErrorActionPreference = 'Stop'

function Invoke-LumaCheck {
    param(
        [string] $Command,
        [string[]] $Arguments
    )
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to run $Command $($Arguments -join ' ')"
    }
}

Push-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
try {
    $resolve = @('pub', 'get', '--enforce-lockfile')
    if ($Offline) { $resolve += '--offline' }
    Invoke-LumaCheck 'flutter' $resolve
    Invoke-LumaCheck 'dart' @('format', '--output=none', '--set-exit-if-changed', 'lib', 'test', 'tool')
    Invoke-LumaCheck 'flutter' @('analyze', '--no-pub', '--fatal-infos')
    Invoke-LumaCheck 'flutter' @('test', '--no-pub', '--reporter', 'expanded')
}
finally {
    Pop-Location
}
