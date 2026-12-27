# Run after flutter build windows --profile --no-pub -t tool/measure_windows.dart.
# Work exclusively on a private copy of the in-memory test app. Never call MSI.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$profile = Join-Path $project 'build\windows\x64\runner\Profile'
$report = Join-Path $project 'build\windows-frame-times.json'
$run = Join-Path $project ('build\installer\exit-test-' + [guid]::NewGuid().ToString('N'))
$client = Join-Path $run 'client'
New-Item -ItemType Directory -Path $run | Out-Null
Copy-Item -LiteralPath $profile -Destination $client -Recurse
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$verify = Join-Path $run 'CheckExit.exe'
& $compiler /nologo /warnaserror+ /codepage:65001 /r:Accessibility.dll /platform:x64 /target:exe "/out:$verify" `
    "$PSScriptRoot\VerifyClientExit.cs" "$PSScriptRoot\ClientExit.cs" `
    "$PSScriptRoot\LegacyExit.cs" "$PSScriptRoot\InstallPlan.cs"
if ($LASTEXITCODE -ne 0) { throw 'CheckExit build failed' }

$standby = Join-Path $run 'standby'
New-Item -ItemType Directory -Path $standby | Out-Null
& $compiler /nologo /warnaserror+ /codepage:65001 /r:Accessibility.dll /platform:x64 /target:exe "/out:$standby\DeadlockAtlas.exe" `
    "$PSScriptRoot\VerifyClientExit.cs" "$PSScriptRoot\ClientExit.cs" `
    "$PSScriptRoot\LegacyExit.cs" "$PSScriptRoot\InstallPlan.cs"
if ($LASTEXITCODE -ne 0) { throw 'Standby fixture build failed' }
& $verify unresponsive
if ($LASTEXITCODE -ne 0) { throw "Unresponsive client check failed ($LASTEXITCODE)" }

$before = $env:ATLAS_WINDOW_PROBE
try {
    foreach ($mode in 'maintenance','maintenance-tray','maintenance-tray-en','maintenance-tray-remove') {
        $env:ATLAS_WINDOW_PROBE = $mode
        $app = Start-Process -FilePath (Join-Path $client 'DeadlockAtlas.exe') -WorkingDirectory $project -WindowStyle Hidden -PassThru
        $null = $app.Handle
        $deadline = [DateTime]::UtcNow.AddSeconds(18)
        do {
            Start-Sleep -Milliseconds 120
            if ($app.HasExited -or [DateTime]::UtcNow -gt $deadline) {
                throw "Build tool/measure_windows.dart in Profile first. No test marker for $mode."
            }
            $status = $null
            if (Test-Path -LiteralPath $report) {
                try { $status = Get-Content -LiteralPath $report -Raw | ConvertFrom-Json } catch { }
            }
        } until ($status.process -eq $app.Id -and $status.awaitingExit -eq $mode)
        if ($mode.EndsWith('-remove')) { & $verify $app.Id remove } else { & $verify $app.Id }
        if ($LASTEXITCODE -ne 0 -or !$app.WaitForExit(5000) -or $app.ExitCode -ne 0) {
            throw "$mode shutdown failed. CheckExit $LASTEXITCODE, application $($app.ExitCode)"
        }
        Write-Output "Verified $mode, unrelated directory ignored. Exit $($app.ExitCode)."
    }
} finally {
    $env:ATLAS_WINDOW_PROBE = $before
}
