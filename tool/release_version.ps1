# Read pubspec.yaml by default. Only an explicit -Next advances the patch and build.
[CmdletBinding(SupportsShouldProcess)]
param([switch] $Next)

$ErrorActionPreference = 'Stop'
$file = Join-Path (Split-Path -Parent $PSScriptRoot) 'pubspec.yaml'
$source = [IO.File]::ReadAllText($file)
$line = [regex] '(?m)^version:[ \t]*(\d+)\.(\d+)\.(\d+)\+(\d+)(?=\r?$)'
$versions = $line.Matches($source)
if ($versions.Count -ne 1) { throw 'Expected one version of the form major.minor.patch+build in pubspec.yaml.' }
$groups = $versions[0].Groups
$current = [version]::new([int]$groups[1].Value, [int]$groups[2].Value, [int]$groups[3].Value, [int]$groups[4].Value)
if (!$Next) { return $current }
# Windows stores each part of the file version in a 16-bit integer.
if ($current.Build -ge 65535 -or $current.Revision -ge 65535) { throw 'Windows version field is full.' }
$nextVersion = [version]::new($current.Major, $current.Minor, ($current.Build + 1), ($current.Revision + 1))
$text = "$($nextVersion.ToString(3))+$($nextVersion.Revision)"
if ($PSCmdlet.ShouldProcess($file, "Set version to $text")) {
    [IO.File]::WriteAllText($file, $line.Replace($source, "version: $text"))
    return $nextVersion
}
