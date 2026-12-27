# Build and verify the single APK distributed on GitHub. No device is required.
[CmdletBinding()]
param([switch] $VerifyOnly)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$current = & (Join-Path $PSScriptRoot 'release_version.ps1')
$name = $current.ToString(3)
$versionCode = $current.Revision
$fileName = "Deadlock-Atlas-$name-android.apk"
$destination = Join-Path $root "build/installer/$fileName"
$sdk = $env:ANDROID_HOME
if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
if (!$sdk) { throw 'Set ANDROID_HOME to the Android SDK.' }
$tools = Get-ChildItem -LiteralPath (Join-Path $sdk 'build-tools') -Directory |
    Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
    Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (!$tools -or [version]$tools.Name -lt [version]'35.0.0') { throw 'Android build-tools 35 or later required.' }

$apk = $destination
if (!$VerifyOnly) {
    Push-Location -LiteralPath $root
    $local = !$env:ATLAS_KEYSTORE
    try {
        if ($local) { & (Join-Path $PSScriptRoot 'android_signing.ps1') }
        if (!$env:ATLAS_KEY_PASSWORD) { throw 'Missing signing password.' }
        & flutter build apk --release --no-pub
        if ($LASTEXITCODE) { throw 'Android build failed.' }
    } finally {
        if ($local) {
            $env:ATLAS_KEY_PASSWORD = $null
            $env:ATLAS_KEYSTORE = $null
            $env:ATLAS_KEY_ALIAS = $null
        }
        Pop-Location
    }
    $apk = Join-Path $root 'build/app/outputs/flutter-apk/app-release.apk'
}
if (!(Test-Path -LiteralPath $apk -PathType Leaf)) { throw "Missing $apk." }

$signature = & (Join-Path $tools.FullName 'apksigner.bat') verify --verbose --print-certs $apk
if ($LASTEXITCODE) { throw 'Android signature verification failed.' }
# Android only accepts in-place updates made with this signing identity.
$expected = '35d1866df7fe3ca578aee7e9c10ffbcd7a69b76590d00ef2981e83c37bb3e784'
$certificates = @($signature | Select-String -Pattern 'certificate SHA-256 digest: ([a-f0-9]{64})' |
    ForEach-Object { $_.Matches[0].Groups[1].Value } | Sort-Object -Unique)
if ($certificates.Count -ne 1 -or $certificates[0] -ne $expected) {
    throw 'The signing certificate changed. Do not distribute this APK as an update.'
}
$manifest = & (Join-Path $tools.FullName 'aapt.exe') dump badging $apk
if ($LASTEXITCODE -or !$manifest[0].StartsWith("package: name='dev.semorai.deadlockatlas' versionCode='$versionCode' versionName='$name'")) {
    throw 'Unexpected application ID or version. Check pubspec.yaml and the Gradle release settings.'
}
if ($manifest -match '^application-debuggable|android.permission.REQUEST_INSTALL_PACKAGES') {
    throw 'Release must not be debuggable or request permission to install packages.'
}
foreach ($abi in 'arm64-v8a','armeabi-v7a','x86_64') {
    if (!($manifest -match "^native-code: .*'$abi'")) { throw "Missing CPU architecture $abi." }
}
& (Join-Path $tools.FullName 'zipalign.exe') -c -P 16 4 $apk
if ($LASTEXITCODE) { throw 'Android alignment verification failed.' }
if (!$VerifyOnly) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
    Copy-Item -LiteralPath $apk -Destination $destination
}
Write-Output "Verified $fileName (versionCode $versionCode), signing identity, ABIs and 16 KB alignment."
