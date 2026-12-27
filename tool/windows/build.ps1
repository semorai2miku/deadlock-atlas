# Offline build using only the Windows SDK and .NET Framework available on Windows.
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$ReleaseDir,
    [Parameter(Mandatory)] [string]$RuntimeDir,
    [Parameter(Mandatory)] [string]$Version,
    [Parameter(Mandatory)] [string]$Output,
    [switch]$ForGitHubRelease
)
$ErrorActionPreference='Stop'
$compiler=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$icon=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\windows\runner\resources\app_icon.ico')).Path
$stage=New-Item -ItemType Directory -Path (Join-Path $Output ('work-' + [guid]::NewGuid().ToString('N')))
$payload=New-Item -ItemType Directory -Path (Join-Path $stage.FullName 'Deadlock Atlas')
foreach($file in @('DeadlockAtlas.exe','flutter_windows.dll','dartjni.dll','sqlite3.dll',
    'url_launcher_windows_plugin.dll','data')) {
    Copy-Item -LiteralPath (Join-Path $ReleaseDir $file) -Destination $payload.FullName -Recurse
}
foreach($file in @('msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll')) {
    Copy-Item -LiteralPath (Join-Path $RuntimeDir $file) -Destination $payload.FullName
}
Push-Location -LiteralPath $stage.FullName
try {
    # Only the registered copy gets an uninstaller, right next to the app.
    if ($ForGitHubRelease) {
        [IO.Compression.ZipFile]::CreateFromDirectory($payload.FullName,(Join-Path $stage.FullName 'portable.zip'),[IO.Compression.CompressionLevel]::Optimal,$true)
    }
    & (Join-Path $PSScriptRoot 'compile.ps1') -Entry Uninstall -Version $Version -Destination (Join-Path $stage.FullName 'Uninstall.exe')
    Copy-Item -LiteralPath .\Uninstall.exe -Destination $payload.FullName
    $relative=@(Get-ChildItem -Path $payload.FullName -File -Recurse | Sort-Object FullName | ForEach-Object {
        $_.FullName.Substring($payload.FullName.Length+1)
    })
    $relative | Set-Content -LiteralPath payload.txt -Encoding utf8
    $relative | ForEach-Object {
        $hash = Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $payload.FullName $_)
        '{0}  {1}' -f $hash.Hash, $_
    } | Set-Content -LiteralPath payload-sha256.txt -Encoding utf8
    $ddf=@('.OPTION EXPLICIT','.Set CabinetNameTemplate=payload.cab','.Set DiskDirectory1=.',
        '.Set Cabinet=on','.Set Compress=on','.Set CompressionType=LZX','.Set CompressionMemory=20',
        '.Set MaxDiskSize=0','.Set MaxCabinetSize=0','.Set MaxDiskFileCount=0')
    for ($i=0; $i -lt $relative.Count; $i++) {
        if($relative[$i] -notmatch '^[ a-zA-Z0-9_.\\-]+$'){throw "Unsupported cabinet name: $($relative[$i])"}
        $ddf += ('"Deadlock Atlas\{0}" F{1:D5}' -f $relative[$i],($i+1))
    }
    $ddf | Set-Content -LiteralPath files.ddf -Encoding ascii
    & "$env:WINDIR\System32\makecab.exe" /F files.ddf | Out-File -FilePath makecab.log -Encoding utf8
    if($LASTEXITCODE -ne 0){Get-Content makecab.log -Tail 10; throw 'Cabinet creation failed'}
    & $compiler /nologo /codepage:65001 /target:exe /platform:x64 /out:Package.exe /r:Microsoft.CSharp.dll (Join-Path $PSScriptRoot 'Package.cs') (Join-Path $PSScriptRoot 'InstallPlan.cs')
    if($LASTEXITCODE -ne 0){throw 'Failed to build the MSI authoring tool'}
    & .\Package.exe $Version $icon $payload.FullName
    if($LASTEXITCODE -ne 0){throw 'Failed to create MSI'}
    & (Join-Path $PSScriptRoot 'compile.ps1') -Entry Setup -Version $Version -Destination (Join-Path $stage.FullName 'Setup.exe') -Package (Join-Path $stage.FullName 'DeadlockAtlas.msi')
    if ($ForGitHubRelease) {
        Copy-Item -LiteralPath .\portable.zip -Destination (Join-Path $Output "Deadlock-Atlas-$Version-windows-x64.zip")
        Write-Output "Prepared Windows archive for GitHub Release."
    }
    Copy-Item -LiteralPath .\Setup.exe -Destination (Join-Path $Output 'Deadlock-Atlas-Setup-x64.exe')
    Write-Output "Prepared Setup with $($relative.Count) files including Uninstall.exe in $Output"
} finally { Pop-Location }
