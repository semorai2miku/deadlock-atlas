# Check locally built MSI + ZIP payloads without installing or launching the app.
# Run on Windows after tool/package_windows.ps1 with trusted build inputs.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$output = Join-Path $project 'build\installer'
$release = Join-Path $project 'build\windows\x64\runner\Release'
$exe = Get-Item -LiteralPath (Join-Path $release 'DeadlockAtlas.exe')
$version = $exe.VersionInfo
$semver = '{0}.{1}.{2}' -f $version.FileMajorPart, $version.FileMinorPart, $version.FileBuildPart
$prefix = "Deadlock-Atlas-$semver-windows-x64"
$zip = Join-Path $output "$prefix.zip"
$msi = Join-Path $output "$prefix.msi"
$setup = Join-Path $output 'Deadlock-Atlas-Setup-x64.exe'

$wrapper = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($setup))
if ($wrapper.GetName().Version.ToString(3) -ne $semver) { throw 'Setup version mismatch.' }
$embedded = $wrapper.GetManifestResourceStream('AtlasInstaller')
if (!$embedded) { throw 'Setup does not contain an MSI.' }
try {
    if ((Get-FileHash -InputStream $embedded).Hash -ne (Get-FileHash -LiteralPath $msi).Hash) {
        throw 'The embedded MSI differs from the build output.'
    }
} finally {
    $embedded.Dispose()
}

# Windows Installer /a creates an administrative image in a new build folder.
$stage = New-Item -ItemType Directory -Path (Join-Path $output ('verify-' + [guid]::NewGuid().ToString('N')))
$admin = New-Item -ItemType Directory -Path (Join-Path $stage.FullName 'extracted')
$log = Join-Path $stage.FullName 'admin.log'
$arguments = @('/a', ('"{0}"' -f $msi), '/qn', '/norestart',
    ('TARGETDIR="{0}"' -f $admin.FullName), '/L*v', ('"{0}"' -f $log))
$process = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\msiexec.exe') -ArgumentList $arguments `
    -WindowStyle Hidden -Wait -PassThru
if ($process.ExitCode) { throw "MSI extraction failed ($($process.ExitCode)). Inspect $log." }
$apps = @(Get-ChildItem -LiteralPath $admin.FullName -Filter 'DeadlockAtlas.exe' -Recurse -File)
if ($apps.Count -ne 1) { throw 'Expected exactly one app in the MSI.' }
$installed = $apps[0].DirectoryName
[IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $stage.FullName 'zip'))
$portable = Join-Path $stage.FullName 'zip\Deadlock Atlas'
# An omitted DLL can be missing from both installers and still pass a diff.
foreach ($dll in Get-ChildItem -LiteralPath $release -File -Filter '*.dll') {
    if (-not (Test-Path -LiteralPath (Join-Path $portable $dll.Name) -PathType Leaf)) {
        throw "Release library missing from the package: $($dll.Name)"
    }
}
$files = @(Get-ChildItem -LiteralPath $portable -Recurse -File)
if ($files.Count -ne @(Get-ChildItem -LiteralPath $installed -Recurse -File).Count) {
    throw 'The packages have different file counts.'
}
$runtime = 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'
foreach ($file in $files) {
    $relative = $file.FullName.Substring($portable.Length + 1)
    $hash = (Get-FileHash -LiteralPath $file.FullName).Hash
    if ((Get-FileHash -LiteralPath (Join-Path $installed $relative)).Hash -ne $hash) {
        throw "MSI and ZIP differ for $relative."
    }
    if ($relative -notin $runtime -and (Get-FileHash -LiteralPath (Join-Path $release $relative)).Hash -ne $hash) {
        throw "The packaged $relative differs from the Flutter release."
    }
}
foreach ($name in $runtime) {
    if ((Get-AuthenticodeSignature -LiteralPath (Join-Path $portable $name)).Status -ne 'Valid') {
        throw "Invalid runtime signature for $name."
    }
}
Write-Output "Verified $semver, the embedded MSI, $($files.Count) files and x64 runtime signatures."
Write-Output "Extracted files and log: $($stage.FullName)"
