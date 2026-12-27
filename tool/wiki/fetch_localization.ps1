# Match Wiki's internal keys to the game's Simplified Chinese labels and live attributes.
[CmdletBinding()]
param([string] $Output = (Join-Path $PSScriptRoot '..\..\build\wiki'))
$ErrorActionPreference = 'Stop'
$directory = (New-Item -ItemType Directory -Path $Output -Force).FullName
foreach ($name in 'heroes','items') {
    $url = "https://api.deadlock-api.com/v1/assets/$name" + '?language=schinese'
    if ($name -eq 'heroes') { $url += '&only_active=true' }
    $target = Join-Path $directory "$name.json"
    Invoke-WebRequest -Uri $url -OutFile $target -TimeoutSec 90 -UserAgent 'DeadlockAtlas/0.8.0 (offline reference)'
    Write-Output "$name $((Get-Item -LiteralPath $target).Length) bytes"
}
