$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$releaseDir = Join-Path $root "apps\desktop\build\windows\x64\runner\Release"
$distDir = Join-Path $root "dist"
$zipPath = Join-Path $distDir "SoundBloom-0.1.0-win64-portable.zip"
$shaPath = Join-Path $distDir "SoundBloom-0.1.0-win64-portable.zip.sha256"

if (-not (Test-Path (Join-Path $releaseDir "soundbloom_desktop.exe"))) {
  throw "Missing soundbloom_desktop.exe in $releaseDir. Run 'flutter build windows --release' first."
}
if (-not (Test-Path (Join-Path $releaseDir "soundbloom_audio.dll"))) {
  throw "Missing soundbloom_audio.dll in $releaseDir."
}

New-Item -ItemType Directory -Path $distDir -Force | Out-Null
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

Compress-Archive -Path "$releaseDir\*" -DestinationPath $zipPath -CompressionLevel Optimal
$hash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash
Set-Content -Path $shaPath -Value "$hash  SoundBloom-0.1.0-win64-portable.zip" -Encoding Ascii

Write-Output "Created portable package: $zipPath"
Write-Output "SHA-256: $hash"
