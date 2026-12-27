# Run on Windows after building the x64 Flutter release. Never publishes files.
[CmdletBinding()]
param(
    [switch] $CheckOnly,
    [switch] $ForGitHubRelease,
    [switch] $Native,
    [string] $Compiler,
    [string] $RuntimeDir
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$release = Join-Path $project 'build\windows\x64\runner\Release'
$definition = Join-Path $PSScriptRoot 'windows_setup.iss'
$exe = Get-Item -LiteralPath (Join-Path $release 'DeadlockAtlas.exe')
$version = $exe.VersionInfo
$numeric = '{0}.{1}.{2}.{3}' -f $version.FileMajorPart, $version.FileMinorPart,
    $version.FileBuildPart, $version.FilePrivatePart
$declared = & (Join-Path $PSScriptRoot 'release_version.ps1')
if ([version]$numeric -ne $declared) {
    throw "Flutter Release $numeric does not match pubspec.yaml ($declared). Rebuild before packaging."
}

if (!$RuntimeDir) {
    $vswhere = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio\Installer\vswhere.exe'
    $runtime = & $vswhere -latest -products '*' -find 'VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT\msvcp140.dll' |
        Sort-Object { [version] (Get-Item -LiteralPath $_).VersionInfo.FileVersionRaw } -Descending |
        Select-Object -First 1
    if (!$runtime) { throw 'Supply the x64 Visual C++ redistributable directory with -RuntimeDir.' }
    $RuntimeDir = Split-Path -Parent $runtime
}
$RuntimeDir = (Resolve-Path -LiteralPath $RuntimeDir).Path

function Assert-PackageFile([string] $Path) {
    $file = Get-Item -LiteralPath $Path
    if ($file.PSIsContainer -or !$file.Length) { throw "Missing or empty package file: $Path" }
}

Assert-PackageFile (Join-Path $project 'windows\runner\resources\app_icon.ico')
foreach ($file in 'DeadlockAtlas.exe', 'flutter_windows.dll', 'dartjni.dll', 'sqlite3.dll',
    'url_launcher_windows_plugin.dll',
    'data\app.so', 'data\icudtl.dat', 'data\flutter_assets\AssetManifest.bin',
    'data\flutter_assets\LICENSE', 'data\flutter_assets\THIRD_PARTY_NOTICES.md',
    'data\flutter_assets\assets\wiki\atlas.sqlite') {
    Assert-PackageFile (Join-Path $release $file)
}
foreach ($file in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    Assert-PackageFile (Join-Path $RuntimeDir $file)
}

# Flutter bundles data recursively. Reject common private configuration and key files.
$private = Get-ChildItem -LiteralPath (Join-Path $release 'data') -File -Recurse -Force |
    Where-Object { $_.Name -match '^\.env($|\.)|^key\.properties$|\.(pfx|p12|p8|key|pem|jks|keystore|mobileprovision|provisionprofile)$' }
if ($private) { throw 'Remove private configuration or signing files from Flutter assets before packaging.' }

$guide = Join-Path $release 'data\flutter_assets\assets\wiki\atlas.sqlite'
$databases = @(Get-ChildItem -LiteralPath (Join-Path $release 'data') -File -Recurse -Force |
    Where-Object { $_.Name -match '\.(sqlite3?|db)(-wal|-shm|-journal)?$' })
if ($databases.Count -ne 1 -or $databases[0].FullName -ne $guide -or
    (Get-FileHash -LiteralPath $guide).Hash -ne (Get-FileHash -LiteralPath (Join-Path $project 'assets\wiki\atlas.sqlite')).Hash) {
    throw 'The only database in the release must be the current offline guide.'
}

Write-Output "Windows x64 package inputs ready: $($version.ProductName) $($version.ProductVersion) ($numeric)"
if (($Native -or $ForGitHubRelease) -and $Compiler) { throw 'The native build and Inno Setup are separate packaging channels.' }
if ($CheckOnly) { return }
if (!$Compiler) {
    $output = New-Item -ItemType Directory -Path (Join-Path $project 'build\installer') -Force
    $semver = '{0}.{1}.{2}' -f $version.FileMajorPart, $version.FileMinorPart, $version.FileBuildPart
    & (Join-Path $PSScriptRoot 'windows\build.ps1') -ReleaseDir $release -RuntimeDir $RuntimeDir -Version $semver -Output $output.FullName -ForGitHubRelease:$ForGitHubRelease
    Assert-PackageFile (Join-Path $output.FullName 'Deadlock-Atlas-Setup-x64.exe')
    if ($ForGitHubRelease) {
        Assert-PackageFile (Join-Path $output.FullName "Deadlock-Atlas-$semver-windows-x64.zip")
    }
    return
}

$iscc = Get-Command -Name $Compiler -CommandType Application
& $iscc.Source "--define=ReleaseDir=$release" "--define=RuntimeDir=$RuntimeDir" `
    "--define=DisplayVersion=$($version.ProductVersion)" "--define=NumericVersion=$numeric" $definition
if ($LASTEXITCODE -ne 0) { throw "Inno Setup compilation failed ($LASTEXITCODE)." }
$installer = Join-Path $project 'build\installer\Deadlock-Atlas-Setup-x64.exe'
Assert-PackageFile $installer
Write-Output "Installer: $installer"
