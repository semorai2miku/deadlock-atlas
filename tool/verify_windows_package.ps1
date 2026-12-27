# Check locally built Setup (and optional GitHub Release ZIP) without installing or launching the app.
# Run on Windows after tool/package_windows.ps1 with trusted build inputs.
[CmdletBinding()]
param([switch] $ForGitHubRelease)
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$output = Join-Path $project 'build\installer'
$release = Join-Path $project 'build\windows\x64\runner\Release'
$exe = Get-Item -LiteralPath (Join-Path $release 'DeadlockAtlas.exe')
$version = $exe.VersionInfo
$semver = '{0}.{1}.{2}' -f $version.FileMajorPart, $version.FileMinorPart, $version.FileBuildPart
$prefix = "Deadlock-Atlas-$semver-windows-x64"
$zip = Join-Path $output "$prefix.zip"
$stage = New-Item -ItemType Directory -Path (Join-Path $output ('verify-' + [guid]::NewGuid().ToString('N')))
$msi = Join-Path $stage.FullName 'DeadlockAtlas.msi'
$setup = Join-Path $output 'Deadlock-Atlas-Setup-x64.exe'

& (Join-Path $PSScriptRoot 'windows\preview.ps1')
$wrapper = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($setup))
if ($wrapper.GetName().Version.ToString(3) -ne $semver) { throw 'Setup version mismatch.' }
$embedded = $wrapper.GetManifestResourceStream('AtlasInstaller')
if (!$embedded) { throw 'Setup does not contain an MSI.' }
try {
    $stream = [IO.File]::Open($msi, [IO.FileMode]::CreateNew)
    try { $embedded.CopyTo($stream) } finally { $stream.Dispose() }
} finally {
    $embedded.Dispose()
}

# Validate machine registration and removal in read-only mode.
$installer = New-Object -ComObject WindowsInstaller.Installer
$database = $installer.OpenDatabase($msi, 0)
function Read-InstallerColumns([string] $Query) {
    $result = @{}
    $view = $database.OpenView($Query)
    try {
        [void]$view.Execute()
        while ($row = $view.Fetch()) {
            $result[$row.StringData(1)] = $row.StringData(2)
        }
    } finally { [void]$view.Close() }
    return $result
}
$properties = Read-InstallerColumns 'SELECT `Property`,`Value` FROM `Property`'
$folders = Read-InstallerColumns 'SELECT `Directory`,`Directory_Parent` FROM `Directory`'
$features = Read-InstallerColumns 'SELECT `Feature`,`Level` FROM `Feature`'
$links = Read-InstallerColumns 'SELECT `Component_`,`Directory_` FROM `Shortcut`'
$steps = Read-InstallerColumns 'SELECT `Action`,`Sequence` FROM `InstallExecuteSequence`'
$registry = Read-InstallerColumns 'SELECT `Registry`,`Root` FROM `Registry`'
if ($properties.ALLUSERS -ne '1' -or $folders.ATLAS -ne 'ProgramFiles64Folder' -or
    $properties.ProductVersion -ne $semver -or $properties.ARPNOREMOVE -or $properties.ARPSYSTEMCOMPONENT -ne '1') {
    throw 'Invalid machine installation or uninstall registration.'
}
$config = Read-InstallerColumns "SELECT ``Name``,``Value`` FROM ``Registry`` WHERE ``Key``='Software\dev.semorai\Deadlock Atlas'"
if ($properties.ATLASLANG -ne 'zh' -or 'ATLASLANG' -notin ($properties.SecureCustomProperties -split ';') -or
    $config.Language -ne '[ATLASLANG]' -or $config.InstallDir -ne '[ATLAS]' -or
    $registry.ApplicationLanguage -ne '2' -or !$wrapper.GetType('SetupLanguage')) {
    throw 'Missing setup language selector or installation-scoped language property.'
}
# Both Settings and Control Panel must offer a single visible launcher that
# opens the retain-data choice. Check the MSI file references, not just names.
$appKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\dev.semorai.DeadlockAtlas'
$app = Read-InstallerColumns "SELECT ``Name``,``Value`` FROM ``Registry`` WHERE ``Key``='$appKey'"
$filesByKey = Read-InstallerColumns 'SELECT `File`,`FileName` FROM `File`'
$fileVersions = Read-InstallerColumns 'SELECT `File`,`Version` FROM `File`'
$targets = Read-InstallerColumns 'SELECT `Component_`,`Target` FROM `Shortcut`'
if ($properties.REINSTALLMODE -ne 'amus' -or 'ARPINSTALLLOCATION' -notin ($properties.SecureCustomProperties -split ';') -or
    [int]$steps.RemoveExistingProducts -le [int]$steps.InstallInitialize -or
    [int]$steps.RemoveExistingProducts -ge [int]$steps.InstallFiles -or
    $targets.DesktopLink -ne '[ATLAS]DeadlockAtlas.exe' -or $targets.StartLink -ne '[ATLAS]DeadlockAtlas.exe') {
    throw 'Incorrect in-place upgrade sequence, overwrite policy or shortcut target.'
}
foreach ($key in $filesByKey.Keys) {
    $name = ($filesByKey[$key] -split '\|')[-1]
    if ($name -notin 'DeadlockAtlas.exe','Uninstall.exe','msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll') { continue }
    if ($fileVersions[$key] -notmatch '^\d+\.\d+\.\d+\.\d+$') { throw "Missing MSI file version for $name." }
}
$programFile = @($filesByKey.Keys | Where-Object { $filesByKey[$_] -like '*|DeadlockAtlas.exe' })
$launcherFile = @($filesByKey.Keys | Where-Object { $filesByKey[$_] -like '*|Uninstall.exe' })
if ($programFile.Count -ne 1 -or $launcherFile.Count -ne 1 -or
    $app.DisplayName -ne 'Deadlock Atlas' -or $app.DisplayVersion -ne '[ProductVersion]' -or
    $app.SystemComponent -or $app.WindowsInstaller -or $app.NoRemove -or $app.QuietUninstallString -or
    $app.DisplayIcon -ne ('"[#{0}]",0' -f $programFile[0]) -or
    $app.UninstallString -ne ('"[#{0}]"' -f $launcherFile[0])) {
    throw 'Windows Apps must open the same visible uninstaller with personal data choices.'
}
if ($features.Main -ne '1' -or $features.DesktopLink -ne '2' -or $features.StartLink -ne '2' -or
    $links.DesktopLink -ne 'DesktopFolder' -or $links.StartLink -ne 'ProgramMenuFolder' -or
    $registry.ApplicationFolder -ne '2' -or @($registry.Values | Where-Object { $_ -ne '2' }).Count) {
    throw 'Invalid shortcuts or machine registry components.'
}
foreach ($step in 'RemoveShortcuts','RemoveFiles','RemoveFolders','RemoveRegistryValues','UnpublishFeatures','RegisterProduct') {
    if (!$steps[$step]) { throw "Missing installer action: $step" }
}
# Windows Installer /a creates an administrative image in a new build folder.
$admin = New-Item -ItemType Directory -Path (Join-Path $stage.FullName '解包 验证')
$log = Join-Path $stage.FullName 'admin.log'
$arguments = @('/a', ('"{0}"' -f $msi), '/qn', '/norestart',
    ('TARGETDIR="{0}"' -f $admin.FullName), '/L*v', ('"{0}"' -f $log))
$lock = [IO.File]::OpenRead($msi)
try {
    $process = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\msiexec.exe') -ArgumentList $arguments `
        -WindowStyle Hidden -Wait -PassThru
} finally { $lock.Dispose() }
if ($process.ExitCode) { throw "MSI extraction failed ($($process.ExitCode)). Inspect $log." }
$apps = @(Get-ChildItem -LiteralPath $admin.FullName -Filter 'DeadlockAtlas.exe' -Recurse -File)
if ($apps.Count -ne 1) { throw 'Expected exactly one app in the MSI.' }
$installed = $apps[0].DirectoryName
$reader = [IO.StreamReader]::new($wrapper.GetManifestResourceStream('AtlasPayload'))
try { $manifest = [string[]]($reader.ReadToEnd().TrimEnd() -split '\r?\n') } finally { $reader.Dispose() }
$checker = $wrapper.GetType('InstalledPayload').GetMethod('CheckFiles', [Reflection.BindingFlags]'NonPublic, Static')
if ($manifest.Count -ne $filesByKey.Count -or $checker.Invoke($null, @($installed, $manifest))) {
    throw 'Installed payload check does not match the administrative image.'
}
# Simulate an old directory containing unversioned DLLs and stale data, with the main binaries missing.
$damaged = (New-Item -ItemType Directory -Path (Join-Path $stage.FullName '旧版 缺失文件')).FullName
$versioned = 'DeadlockAtlas.exe','Uninstall.exe','msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll'
foreach ($entry in $manifest) {
    $relative = $entry.Substring(66)
    if ($relative -in $versioned) { continue }
    $to = Join-Path $damaged $relative
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
    Copy-Item -LiteralPath (Join-Path $installed $relative) -Destination $to
}
if ($checker.Invoke($null, @($damaged, $manifest)) -notin $versioned) {
    throw 'Setup accepted a broken installation.'
}
foreach ($entry in $versioned) {
    $source = Join-Path $installed $entry
    $fileVersion = (Get-Item -LiteralPath $source).VersionInfo
    $key = @($filesByKey.Keys | Where-Object { $filesByKey[$_] -like "*|$entry" })[0]
    $expected = '{0}.{1}.{2}.{3}' -f $fileVersion.FileMajorPart,$fileVersion.FileMinorPart,$fileVersion.FileBuildPart,$fileVersion.FilePrivatePart
    if ($fileVersions[$key] -ne $expected) { throw "File version mismatch for $entry." }
    Copy-Item -LiteralPath $source -Destination (Join-Path $damaged $entry)
}
if ($checker.Invoke($null, @($damaged, $manifest))) { throw 'Restored payload was rejected.' }
[IO.File]::AppendAllText((Join-Path $damaged 'DeadlockAtlas.exe'), 'test')
if ($checker.Invoke($null, @($damaged, $manifest)) -ne 'DeadlockAtlas.exe') { throw 'Accepted an altered executable.' }
Write-Output 'Verified recovery checks for missing or modified application files.'
$uninstaller = Join-Path $installed 'Uninstall.exe'
$launcher = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($uninstaller))
$productMethod = $launcher.GetType('InstallPlan').GetMethod('ProductCode', [Reflection.BindingFlags]'NonPublic, Static')
if ($launcher.GetName().Version.ToString(3) -ne $semver -or
    $productMethod.Invoke($null, [object[]]@($semver)) -ne $properties.ProductCode) {
    throw 'Uninstaller product code does not match the MSI.'
}

$guide = Join-Path $installed 'data\flutter_assets\assets\wiki\atlas.sqlite'
if ((Get-FileHash -LiteralPath $guide).Hash -ne (Get-FileHash -LiteralPath (Join-Path $project 'assets\wiki\atlas.sqlite')).Hash) {
    throw 'The packaged offline catalog differs from its reviewed copy.'
}
foreach ($notice in 'LICENSE', 'THIRD_PARTY_NOTICES.md') {
    $included = Join-Path $installed "data\flutter_assets\$notice"
    if ((Get-FileHash -LiteralPath $included).Hash -ne (Get-FileHash -LiteralPath (Join-Path $project $notice)).Hash) {
        throw "License or attribution mismatch: $notice"
    }
}
$runtime = 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'
$files = @($exe) + @(Get-ChildItem -LiteralPath $release -Filter '*.dll' -File |
    Where-Object { $_.Name -notin $runtime }) + @(Get-ChildItem -LiteralPath (Join-Path $release 'data') -Recurse -File)
foreach ($file in $files) {
    $relative = $file.FullName.Substring($release.Length + 1)
    if ((Get-FileHash -LiteralPath (Join-Path $installed $relative)).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
        throw "The packaged $relative differs from the Flutter release."
    }
}
foreach ($name in $runtime) {
    if ((Get-AuthenticodeSignature -LiteralPath (Join-Path $installed $name)).Status -ne 'Valid') {
        throw "Invalid runtime signature for $name."
    }
}
$payload = @(Get-ChildItem -LiteralPath $installed -Recurse -File)
if ($payload.Count -ne ($files.Count + $runtime.Count + 1)) { throw 'Unexpected files in Setup.' }
if ($ForGitHubRelease) {
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $stage.FullName 'zip'))
    $portable = Join-Path $stage.FullName 'zip\Deadlock Atlas'
    if (@(Get-ChildItem -LiteralPath $portable -Recurse -File).Count -ne ($payload.Count - 1)) {
        throw 'The ZIP should contain all installed files except Uninstall.exe.'
    }
    foreach ($file in $payload) {
        if ($file.FullName -eq $uninstaller) { continue }
        $relative = $file.FullName.Substring($installed.Length + 1)
        if ((Get-FileHash -LiteralPath (Join-Path $portable $relative)).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
            throw "Setup and ZIP differ for $relative."
        }
    }
    Write-Output "Verified GitHub Release ZIP."
}
Write-Output "Verified Setup $semver, embedded MSI, adjacent Uninstall.exe, shortcut features, $($payload.Count) files and x64 runtime signatures."
Write-Output "Extracted files and log: $($stage.FullName)"
