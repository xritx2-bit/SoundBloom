param(
  [string]$PfxPath = $env:SOUNDBLOOM_CERT_PFX,
  [string]$PfxPassword = $env:SOUNDBLOOM_CERT_PASSWORD,
  [string]$CertSha1 = $env:SOUNDBLOOM_CERT_SHA1,
  [string]$TimestampUrl = "http://timestamp.digicert.com"
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$targets = @(
  (Join-Path $root "apps\desktop\build\windows\x64\runner\Release\SoundBloom.exe"),
  (Join-Path $root "apps\desktop\build\windows\x64\runner\Release\soundbloom_audio.dll"),
  (Join-Path $root "dist\SoundBloom-Setup.exe")
) | Where-Object { Test-Path $_ }

if (-not $PfxPath -and -not $CertSha1) {
  Write-Warning "No Authenticode certificate configured (set SOUNDBLOOM_CERT_PFX or SOUNDBLOOM_CERT_SHA1). Skipping Authenticode signing."
  exit 0
}

$signtool = Get-ChildItem "C:\Program Files (x86)\Windows Kits\10\bin\*\x64\signtool.exe" -ErrorAction SilentlyContinue |
  Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
if (-not $signtool) {
  throw "signtool.exe not found in Windows 10/11 SDK."
}

foreach ($file in $targets) {
  if ($CertSha1) {
    & $signtool sign /fd SHA256 /sha1 $CertSha1 /tr $TimestampUrl /td SHA256 $file
  } else {
    & $signtool sign /fd SHA256 /f $PfxPath /p $PfxPassword /tr $TimestampUrl /td SHA256 $file
  }
  if ($LASTEXITCODE -ne 0) { throw "Authenticode signing failed for $file" }
  & $signtool verify /pa $file
  if ($LASTEXITCODE -ne 0) { throw "Authenticode verification failed for $file" }
}
Write-Output "Authenticode signing & verification completed for $($targets.Count) artifacts."
