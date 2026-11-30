$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$root = Split-Path -Parent $PSScriptRoot
$releaseDir = Join-Path $root "apps\desktop\build\windows\x64\runner\Release"
$distDir = Join-Path $root "dist"
$portableStaging = Join-Path $distDir "SoundBloom-Portable"
$zipPath = Join-Path $distDir "SoundBloom-Portable.zip"
$zipShaPath = Join-Path $distDir "SoundBloom-Portable.zip.sha256"
$setupPath = Join-Path $distDir "SoundBloom-Setup.exe"
$setupShaPath = Join-Path $distDir "SoundBloom-Setup.exe.sha256"
$issPath = Join-Path $PSScriptRoot "soundbloom_installer.iss"

# Verify every required runtime dependency before packaging
$requiredFiles = @(
  "SoundBloom.exe",
  "flutter_windows.dll",
  "soundbloom_audio.dll",
  "msvcp140.dll",
  "vcruntime140.dll",
  "vcruntime140_1.dll",
  "data\icudtl.dat",
  "data\app.so",
  "data\flutter_assets\AssetManifest.bin"
)

foreach ($rel in $requiredFiles) {
  $full = Join-Path $releaseDir $rel
  if (-not (Test-Path $full)) {
    throw "Missing required Windows runtime file: $full. Run 'flutter build windows --release' first."
  }
}

New-Item -ItemType Directory -Path $distDir -Force | Out-Null
if (Test-Path $portableStaging) { Remove-Item $portableStaging -Recurse -Force }
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

# Remove legacy un-renamed zip/exe artifacts if present
$legacyZip = Join-Path $distDir "SoundBloom-0.1.0-win64-portable.zip"
if (Test-Path $legacyZip) { Remove-Item $legacyZip -Force }

# Stage portable folder cleanly so extracting the archive keeps SoundBloom.exe alongside its DLLs and data\
New-Item -ItemType Directory -Path $portableStaging -Force | Out-Null
Copy-Item -Path "$releaseDir\*" -Destination $portableStaging -Recurse -Force

# Remove stale development artifacts if any existed in Release
$staleOldExe = Join-Path $portableStaging "soundbloom_desktop.exe"
if (Test-Path $staleOldExe) { Remove-Item $staleOldExe -Force }

Set-Content -Path (Join-Path $portableStaging "README-PORTABLE.txt") -Encoding Utf8 -Value @"
SoundBloom 0.1.0 (Portable Windows 11 x64)
==========================================
Extract the entire SoundBloom-Portable folder before running SoundBloom.exe.
Do NOT launch SoundBloom.exe directly from inside the compressed ZIP preview,
or Windows will not expose flutter_windows.dll and soundbloom_audio.dll alongside it.
"@

Compress-Archive -Path $portableStaging -DestinationPath $zipPath -CompressionLevel Optimal
$zipHash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash
Set-Content -Path $zipShaPath -Value "$zipHash  SoundBloom-Portable.zip" -Encoding Ascii
Remove-Item $portableStaging -Recurse -Force

Write-Output "Created portable package: $zipPath"
Write-Output "Portable SHA-256: $zipHash"

# Compile SoundBloom-Setup.exe with Inno Setup
$isccCandidates = @(
  "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
  "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
  "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
  "$env:LOCALAPPDATA\Programs\Antigravity IDE\resources\app\node_modules\innosetup\bin\ISCC.exe"
)
$iscc = $isccCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) {
  $cmd = Get-Command iscc -ErrorAction SilentlyContinue
  if ($cmd) { $iscc = $cmd.Source }
}

if (-not $iscc) {
  throw "Inno Setup compiler (ISCC.exe) not found. Unable to build SoundBloom-Setup.exe."
}

& $iscc $issPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $setupPath)) {
  throw "ISCC.exe failed to produce $setupPath"
}

$setupHash = (Get-FileHash -Path $setupPath -Algorithm SHA256).Hash
Set-Content -Path $setupShaPath -Value "$setupHash  SoundBloom-Setup.exe" -Encoding Ascii

Write-Output "Created Windows installer: $setupPath"
Write-Output "Installer SHA-256: $setupHash"
