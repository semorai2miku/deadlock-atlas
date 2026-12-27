# Create a signing identity once, outside the checkout. Store the password with
# Windows DPAPI for this user. Never silently replace a lost key on an upgrade.
[CmdletBinding()]
param([switch] $Initialize)
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'Set the Android signing environment directly on non-Windows hosts.' }
$signingHome = Join-Path $env:USERPROFILE '.android\deadlock-atlas'
$identity = Join-Path $signingHome 'release.p12'
$credential = Join-Path $signingHome 'release.dpapi'
if ($Initialize) {
    if (Test-Path -LiteralPath $signingHome) { throw 'Signing folder already exists. Restore the original signing key instead.' }
    $keytool = (Get-Command keytool.exe -ErrorAction Stop).Source
    $folder = New-Item -ItemType Directory -Path $signingHome
    $acl = Get-Acl -LiteralPath $folder.FullName
    $acl.SetAccessRuleProtection($true, $false)
    $owner = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl.SetAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
        $owner, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow'))
    Set-Acl -LiteralPath $folder.FullName -AclObject $acl
    $random = [byte[]]::new(32)
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($random) } finally { $rng.Dispose() }
    $env:ATLAS_KEY_PASSWORD = [Convert]::ToBase64String($random)
    try {
        ConvertTo-SecureString $env:ATLAS_KEY_PASSWORD -AsPlainText -Force |
            ConvertFrom-SecureString | Set-Content -LiteralPath $credential -Encoding ascii
        & $keytool -genkeypair -keystore $identity -storetype PKCS12 -alias atlas -keyalg RSA -keysize 3072 -validity 14600 -dname 'CN=Deadlock Atlas, O=semorai2miku' -storepass:env ATLAS_KEY_PASSWORD
        if ($LASTEXITCODE) { throw 'Android signing key generation failed.' }
    } finally {
        $env:ATLAS_KEY_PASSWORD = $null
        [Array]::Clear($random, 0, $random.Length)
    }
    Write-Output 'Created Android signing identity. Keep a secure backup of the key and password.'
    return
}
if (!(Test-Path -LiteralPath $identity -PathType Leaf) -or !(Test-Path -LiteralPath $credential -PathType Leaf)) {
    throw 'Restore the existing Android signing identity before building this release.'
}
$password = Get-Content -LiteralPath $credential | ConvertTo-SecureString
$env:ATLAS_KEYSTORE = $identity
$env:ATLAS_KEY_PASSWORD = [Net.NetworkCredential]::new('', $password).Password
$env:ATLAS_KEY_ALIAS = 'atlas'
