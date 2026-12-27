# Compile a single-file WPF entry point. No NuGet packages or XAML build tools.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Setup','Uninstall','VerifySetup')][string] $Entry,
    [Parameter(Mandatory)][string] $Version,
    [Parameter(Mandatory)][string] $Destination,
    [string] $Package
)
$ErrorActionPreference = 'Stop'
$framework = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$icon = Join-Path $project 'windows\runner\resources\app_icon.ico'
$versionFile = Join-Path (Split-Path -Parent $Destination) 'version.cs'
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw 'Expected a three-part MSI version.' }
('[assembly: System.Reflection.AssemblyVersion("{0}.0")]' -f $Version) |
    Set-Content -LiteralPath $versionFile -Encoding ascii
$target = if ($Entry -eq 'VerifySetup') { '/target:exe' } else { '/target:winexe' }
$arguments = @(
    '/nologo','/warnaserror+','/utf8output','/codepage:65001','/platform:x64','/optimize+',$target,
    "/out:$Destination","/main:$Entry","/win32icon:$icon","/win32manifest:$PSScriptRoot\Setup.manifest",
    "/resource:$PSScriptRoot\Setup.xaml,AtlasView",
    '/r:System.Xaml.dll',"/r:$framework\WPF\WindowsBase.dll",
    "/r:$framework\WPF\PresentationCore.dll","/r:$framework\WPF\PresentationFramework.dll",
    "/r:$framework\Accessibility.dll","$PSScriptRoot\ClientExit.cs","$PSScriptRoot\LegacyExit.cs",
    "$PSScriptRoot\InstallPlan.cs","$PSScriptRoot\SetupView.cs","$PSScriptRoot\SetupDialog.cs",$versionFile
)
if ($Entry -eq 'VerifySetup') {
    $arguments += '/define:VERIFY_SETUP',"$PSScriptRoot\VerifySetup.cs","$PSScriptRoot\Setup.cs"
}
if ($Entry -eq 'Setup') {
    if (!(Test-Path -LiteralPath $Package -PathType Leaf)) { throw 'Missing MSI package.' }
    $manifest = Join-Path (Split-Path -Parent $Package) 'payload-sha256.txt'
    $arguments += "/resource:$manifest,AtlasPayload","/resource:$Package,AtlasInstaller", "$PSScriptRoot\Setup.cs"
} else {
    $arguments += "$PSScriptRoot\Uninstall.cs","$PSScriptRoot\PersonalData.cs","$PSScriptRoot\WindowsRemoval.cs"
}
if ($Entry -ne 'Uninstall') {
    $arguments += '/r:Microsoft.CSharp.dll',"$PSScriptRoot\InstalledAtlas.cs","$PSScriptRoot\InstalledPayload.cs","$PSScriptRoot\Installer.cs","$PSScriptRoot\FolderPicker.cs","$PSScriptRoot\SetupLanguage.cs"
}
& (Join-Path $framework 'csc.exe') @arguments
if ($LASTEXITCODE -ne 0) { throw "Failed to compile $Entry." }
