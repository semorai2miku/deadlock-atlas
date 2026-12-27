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

$uninstaller = Join-Path $output 'Deadlock-Atlas-Uninstall-x64.exe'
& (Join-Path $PSScriptRoot 'windows\preview.ps1')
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
# Both Settings and Control Panel must offer a single visible launcher that
# opens the retain-data choice. Check the MSI file references, not just names.
$appKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\dev.semorai.DeadlockAtlas'
$app = Read-InstallerColumns "SELECT ``Name``,``Value`` FROM ``Registry`` WHERE ``Key``='$appKey'"
$filesByKey = Read-InstallerColumns 'SELECT `File`,`FileName` FROM `File`'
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
$launcher = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($uninstaller))
$productMethod = $launcher.GetType('InstallPlan').GetMethod('ProductCode', [Reflection.BindingFlags]'NonPublic, Static')
if ($launcher.GetName().Version.ToString(3) -ne $semver -or
    $productMethod.Invoke($null, [object[]]@($semver)) -ne $properties.ProductCode) {
    throw 'Uninstaller product code does not match the MSI.'
}

# Windows Installer /a creates an administrative image in a new build folder.
$stage = New-Item -ItemType Directory -Path (Join-Path $output ('verify-' + [guid]::NewGuid().ToString('N')))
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
[IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $stage.FullName 'zip'))
$portable = Join-Path $stage.FullName 'zip\Deadlock Atlas'
$guide = Join-Path $portable 'data\flutter_assets\assets\wiki\atlas.sqlite'
if ((Get-FileHash -LiteralPath $guide).Hash -ne (Get-FileHash -LiteralPath (Join-Path $project 'assets\wiki\atlas.sqlite')).Hash) {
    throw 'The packaged offline catalog differs from its reviewed copy.'
}
# An omitted DLL can be missing from both installers and still pass a diff.
foreach ($dll in Get-ChildItem -LiteralPath $release -File -Filter '*.dll') {
    if (-not (Test-Path -LiteralPath (Join-Path $portable $dll.Name) -PathType Leaf)) {
        throw "Release library missing from the package: $($dll.Name)"
    }
}
$files = @(Get-ChildItem -LiteralPath $portable -Recurse -File)
$remove = Join-Path $installed 'Uninstall.exe'
if ((Test-Path -LiteralPath (Join-Path $portable 'Uninstall.exe')) -or
    (Get-FileHash -LiteralPath $remove).Hash -ne (Get-FileHash -LiteralPath $uninstaller).Hash) {
    throw 'The uninstaller must be present only in the installed copy.'
}
if (($files.Count + 1) -ne @(Get-ChildItem -LiteralPath $installed -Recurse -File).Count) {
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
Write-Output "Verified $semver, embedded MSI, uninstall target, shortcut features, $($files.Count) portable files and x64 runtime signatures."
Write-Output "Extracted files and log: $($stage.FullName)"
