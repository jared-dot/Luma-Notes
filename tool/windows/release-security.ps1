param([Parameter(Mandatory=$true)][string]$Release,[Parameter(Mandatory=$true)][string]$Evidence)
$ErrorActionPreference = 'Stop'
$exe = Join-Path $Release 'notes.exe'
$signing = 'not_requested'
if ($env:NOTES_WINDOWS_PFX_BASE64) {
    if (!$env:NOTES_WINDOWS_PFX_PASSWORD) { throw 'Windows signing password is missing' }
    $pfx = Join-Path $env:RUNNER_TEMP ('notes-signing-' + [guid]::NewGuid() + '.pfx')
    $cert = $null
    try {
        [IO.File]::WriteAllBytes($pfx,[Convert]::FromBase64String($env:NOTES_WINDOWS_PFX_BASE64))
        $password = ConvertTo-SecureString $env:NOTES_WINDOWS_PFX_PASSWORD -AsPlainText -Force
        $cert = Import-PfxCertificate -FilePath $pfx -CertStoreLocation Cert:\CurrentUser\My -Password $password | Where-Object HasPrivateKey | Select-Object -First 1
        if (!$cert) { throw 'No signing certificate with private key' }
        $sdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits/10/bin'
        $tool = Get-ChildItem $sdk -Directory | Where-Object {$_.Name -match '^\d+(\.\d+)+$'} | Sort-Object {[version]$_.Name} -Descending | ForEach-Object { Join-Path $_.FullName 'x64/signtool.exe' } | Where-Object {Test-Path $_} | Select-Object -First 1
        if (!$tool) { throw 'Windows SDK signtool not found' }
        foreach ($binary in @($exe,(Join-Path $Release "NotesSetup.exe"))) {
        & $tool sign /sha1 $cert.Thumbprint /fd SHA256 /tr https://timestamp.digicert.com /td SHA256 $binary
        if ($LASTEXITCODE -ne 0) { throw 'Authenticode signing failed' }
        & $tool verify /pa /v $binary
        if ($LASTEXITCODE -ne 0) { throw 'Authenticode verification failed' }
        }
        $signing = 'verified_by_signtool'
    } finally {
        if ($cert) { Remove-Item -LiteralPath "Cert:\CurrentUser\My\$($cert.Thumbprint)" -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath $pfx -Force -ErrorAction SilentlyContinue
    }
}
# Evidence from the actual executable, never inferred from configured secrets.
$versionInfo = (Get-Item -LiteralPath $exe).VersionInfo
$signatureInfo = Get-AuthenticodeSignature -LiteralPath $exe
$signer = if ($signatureInfo.SignerCertificate) { $signatureInfo.SignerCertificate.Subject } else { $null }
$thumbprint = if ($signatureInfo.SignerCertificate) { $signatureInfo.SignerCertificate.Thumbprint } else { $null }
$timestampSigner = if ($signatureInfo.TimeStamperCertificate) { $signatureInfo.TimeStamperCertificate.Subject } else { $null }
[ordered]@{file='notes.exe';sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $exe).Hash.ToLowerInvariant();product=$versionInfo.ProductName;description=$versionInfo.FileDescription;company=$versionInfo.CompanyName;fileVersion=$versionInfo.FileVersion;productVersion=$versionInfo.ProductVersion;copyright=$versionInfo.LegalCopyright;authenticode=$signatureInfo.Status.ToString();signer=$signer;certificateThumbprint=$thumbprint;timestampSigner=$timestampSigner;asrAcceptance='not_tested'} | ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 (Join-Path $Evidence 'windows-executable.json')
$files = @(Get-ChildItem $Release -Recurse -File | ForEach-Object {
    $item = $_
    $signature = if ($item.Extension -in '.exe','.dll') { (Get-AuthenticodeSignature -LiteralPath $item.FullName).Status.ToString() } else { 'not_applicable' }
    [ordered]@{path=[IO.Path]::GetRelativePath($Release,$item.FullName);sha256=(Get-FileHash -Algorithm SHA256 $item.FullName).Hash.ToLowerInvariant();bytes=$item.Length;authenticode=$signature}
})
[ordered]@{signing=$signing;files=$files} | ConvertTo-Json -Depth 5 | Set-Content -Encoding utf8 (Join-Path $Evidence 'windows-file-manifest.json')
$scan = [ordered]@{status='unavailable';scope='portable release directory';note='Not a malware clearance'}
try {
    if ((Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue) -and (Get-MpComputerStatus).AntivirusEnabled) {
        $scanStart = Get-Date
        Start-MpScan -ScanType CustomScan -ScanPath $Release -ErrorAction Stop
        $detections = @(Get-MpThreatDetection -ErrorAction Stop | Where-Object { $_.InitialDetectionTime -ge $scanStart -and ($_.Resources -join ' ') -like "*$Release*" })
        $scan.status = if ($detections.Count) {'detections_reported'} else {'scan_command_returned_no_matching_detection_reported'}
        $scan.detections = @($detections | Select-Object ThreatID,InitialDetectionTime,Resources,ActionSuccess)
    }
} catch { $scan.error = $_.Exception.Message }
$scan | ConvertTo-Json -Depth 6 | Set-Content -Encoding utf8 (Join-Path $Evidence 'defender-scan.json')
if ($scan.status -eq 'detections_reported') { throw 'Defender reported a detection in the release directory. Investigate before distributing.' }
if ($scan.status -eq 'unavailable') { Write-Warning 'Defender scan unavailable on this runner. No clearance inferred.' }
# Fail if a scan quarantined or modified a release file, even if detection history was unavailable.
foreach ($file in $files) {
    $path = Join-Path $Release $file.path
    if (!(Test-Path -LiteralPath $path) -or (Get-FileHash -Algorithm SHA256 $path).Hash.ToLowerInvariant() -ne $file.sha256) { throw "Release file changed or disappeared: $($file.path)" }
}
