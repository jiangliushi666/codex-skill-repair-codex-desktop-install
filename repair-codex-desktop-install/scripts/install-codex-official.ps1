[CmdletBinding()]
param(
    [string]$DownloadUrl = 'https://get.microsoft.com/installer/download/9PLM9XGG6VKS?cid=website_cta_psi',
    [string]$OutputDirectory = (Join-Path $env:TEMP 'codex-desktop-install'),
    [switch]$Run
)

$ErrorActionPreference = 'Stop'

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$installerPath = Join-Path $OutputDirectory 'Codex-StoreInstaller.exe'

Write-Host "Downloading official Codex installer:"
Write-Host "  $DownloadUrl"
Write-Host "Saving as:"
Write-Host "  $installerPath"

Invoke-WebRequest -Uri $DownloadUrl -OutFile $installerPath -UseBasicParsing

$bytes = [System.IO.File]::ReadAllBytes($installerPath)
if ($bytes.Length -lt 2 -or $bytes[0] -ne 0x4D -or $bytes[1] -ne 0x5A) {
    throw "Downloaded file is not a Windows executable. Do not parse it as .appinstaller XML; re-check the official download URL."
}

$signature = Get-AuthenticodeSignature -LiteralPath $installerPath
if ($signature.Status -ne 'Valid') {
    throw "Installer signature is not valid: $($signature.Status) $($signature.StatusMessage)"
}

$subject = $signature.SignerCertificate.Subject
if ($subject -notmatch 'Microsoft Corporation') {
    throw "Unexpected installer signer: $subject"
}

$version = Get-Item -LiteralPath $installerPath | Select-Object -ExpandProperty VersionInfo

Write-Host 'Verified installer signature.'
Write-Host ("  Signer: {0}" -f $subject)
Write-Host ("  Product: {0}" -f $version.ProductName)
Write-Host ("  Description: {0}" -f $version.FileDescription)
Write-Host ("  File version: {0}" -f $version.FileVersion)

if ($Run) {
    Write-Host 'Launching installer...'
    $process = Start-Process -FilePath $installerPath -Wait -PassThru
    Write-Host ("Installer exited with code: {0}" -f $process.ExitCode)
} else {
    Write-Host 'Download complete. Re-run with -Run to launch the installer.'
}
