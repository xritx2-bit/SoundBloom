$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$outPath = Join-Path $root "docs\SBOM.cdx.json"

$dartPackages = @()
Get-ChildItem -Path $root -Filter "pubspec.yaml" -Recurse |
  Where-Object { $_.FullName -notmatch '\\build\\|\\ephemeral\\' } |
  ForEach-Object {
    $lines = Get-Content $_.FullName
    $name = ($lines | Where-Object { $_ -match '^name:\s*' } | Select-Object -First 1) -replace '^name:\s*', ''
    $ver = ($lines | Where-Object { $_ -match '^version:\s*' } | Select-Object -First 1) -replace '^version:\s*', ''
    $dartPackages += [ordered]@{
      type = "library"
      name = $name.Trim()
      version = if ($ver) { $ver.Trim() } else { "0.1.0" }
      purl = "pkg:pub/$($name.Trim())@$(if ($ver) { $ver.Trim() } else { '0.1.0' })"
    }
  }

$pyPackages = @()
if (Test-Path (Join-Path $root "backend\requirements.txt")) {
  Get-Content (Join-Path $root "backend\requirements.txt") | ForEach-Object {
    $line = $_.Trim()
    if ($line -and -not $line.StartsWith('#')) {
      $pkgName = ($line -split '[><=!]')[0].Trim()
      $pyPackages += [ordered]@{
        type = "library"
        name = $pkgName
        version = $line
        purl = "pkg:pypi/$pkgName"
      }
    }
  }
}

$nativeDeps = @(
  @{ type = "library"; name = "dr_flac"; version = "single-header-permissive"; license = "Unlicense / MIT-0" },
  @{ type = "library"; name = "dr_wav"; version = "single-header-permissive"; license = "Unlicense / MIT-0" },
  @{ type = "library"; name = "dr_mp3"; version = "single-header-permissive"; license = "Unlicense / MIT-0" },
  @{ type = "library"; name = "Windows WASAPI & Media Foundation"; version = "Windows SDK 10.0.26100.0"; license = "Microsoft Windows SDK" },
  @{ type = "library"; name = "winsqlite3 / sqlite3"; version = "SQLite3 + Dart FFI"; license = "Public Domain" }
)

$sbom = [ordered]@{
  bomFormat = "CycloneDX"
  specVersion = "1.5"
  version = 1
  metadata = [ordered]@{
    timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    component = [ordered]@{
      type = "application"
      name = "SoundBloom"
      version = "0.1.0"
    }
  }
  components = ($dartPackages + $pyPackages + $nativeDeps)
}

New-Item -ItemType Directory -Path (Split-Path -Parent $outPath) -Force | Out-Null
$sbom | ConvertTo-Json -Depth 6 | Set-Content -Path $outPath -Encoding Utf8
Write-Output "Generated CycloneDX SBOM: $outPath (components=$($sbom.components.Count))"
