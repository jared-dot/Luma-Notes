# Run on a trusted Windows 10/11 publisher machine, never inside the application.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Create','Sign','Verify')][string]$Action,
    [string]$KeyPath = (Join-Path $env:USERPROFILE 'Luma-Notes-offline.pfx'),
    [string]$ReleaseDirectory
)
$ErrorActionPreference = 'Stop'
$public = Join-Path $PSScriptRoot 'publisher.xml'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$KeyPath = [IO.Path]::GetFullPath($KeyPath)
if ($KeyPath.StartsWith($root + '\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Keep the encrypted private key outside this repository.'
}
if ($Action -eq 'Create') {
    if ((Test-Path -LiteralPath $KeyPath) -or (Select-String -LiteralPath $public -SimpleMatch '<RSAKeyValue>')) {
        throw 'A key already exists. Refusing to replace it.'
    }
    $password = Read-Host 'New backup password (at least 16 characters)' -AsSecureString
    if ($password.Length -lt 16) {throw 'Use a longer password.'}
    $cert = New-SelfSignedCertificate -Type Custom -Subject 'CN=Luma Notes Release Manifest' -KeyAlgorithm RSA -KeyLength 4096 -HashAlgorithm SHA256 -KeyUsage DigitalSignature -KeyExportPolicy Exportable -CertStoreLocation Cert:\CurrentUser\My -NotAfter (Get-Date).AddYears(10)
    try {
        Export-PfxCertificate -Cert $cert -FilePath $KeyPath -NoClobber -Password $password -CryptoAlgorithmOption AES256_SHA256 | Out-Null
        $rsa = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($cert)
        [IO.File]::WriteAllText($public,$rsa.ToXmlString($false),[Text.Encoding]::ASCII)
        Write-Output 'Back up your encrypted PFX and password separately. Commit only publisher.xml before building.'
    } finally {
        Remove-Item -LiteralPath "Cert:\CurrentUser\My\$($cert.Thumbprint)" -DeleteKey
        $password.Dispose()
    }
    return
}
if (!$ReleaseDirectory) {throw 'Provide -ReleaseDirectory containing the final ZIP and JSON.'}
$metadata = Join-Path $ReleaseDirectory 'Notes-windows.json'
$signature = Join-Path $ReleaseDirectory 'Notes-windows.sig'
$zip = Join-Path $ReleaseDirectory 'Notes-Windows-x64-portable.zip'
$data = [IO.File]::ReadAllBytes($metadata)
$m = [Text.Encoding]::UTF8.GetString($data) | ConvertFrom-Json
if ($m.repo -cne 'jared-dot/Luma-Notes' -or $m.platform -cne 'windows-x64' -or $m.asset -cne 'Notes-Windows-x64-portable.zip' -or $m.size -ne (Get-Item -LiteralPath $zip).Length -or $m.sha256 -ne (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash) {
    throw 'Manifest or ZIP mismatch.'
}
$key = [Security.Cryptography.RSACryptoServiceProvider]::new([Security.Cryptography.CspParameters]::new(24))
$key.PersistKeyInCsp = $false
$key.FromXmlString([IO.File]::ReadAllText($public))
if (!$key.PublicOnly -or $key.KeySize -lt 3072) {throw 'Invalid publisher pin.'}
if ($Action -eq 'Sign') {
    $password = Read-Host 'Backup password' -AsSecureString
    $cert = [Security.Cryptography.X509Certificates.X509Certificate2]::new($KeyPath,$password,[Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet)
    try {
        $rsa = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
        $sig = $rsa.SignData($data,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)
        if (!$key.VerifyData($data,'SHA256',$sig)) {throw 'The private key does not match publisher.xml.'}
        [IO.File]::WriteAllBytes($signature,$sig)
    } finally {
        $cert.Dispose()
        $password.Dispose()
    }
}
if (!$key.VerifyData($data,'SHA256',[IO.File]::ReadAllBytes($signature))) {throw 'Invalid signature.'}
Write-Output "Verified $($m.tag) Windows manifest and ZIP."
