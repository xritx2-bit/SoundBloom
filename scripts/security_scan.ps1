$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$issues = 0

Write-Output "=== SoundBloom Secret & Security Hygienes Scan ==="

$patterns = @(
  'BEGIN (RSA|EC|OPENSSH|DSA|PGP) PRIVATE KEY',
  'AKIA[0-9A-Z]{16}',
  'ghp_[0-9A-Za-z]{36}',
  'AIza[0-9A-Za-z\-_]{35}',
  'xox[baprs]-[0-9A-Za-z\-]{10,}'
)

$files = Get-ChildItem -Path $root -Recurse -File -Include *.dart,*.py,*.cpp,*.hpp,*.h,*.ps1,*.yml,*.yaml,*.json,*.md,*.sql,*.kt,*.swift,*.xml |
  Where-Object {
    $_.FullName -notmatch '\\build\\|\\build_asan\\|\\ephemeral\\|\\\.dart_tool\\|\\dist\\|\\research\\'
  }

foreach ($rx in $patterns) {
  $hits = Select-String -Path $files.FullName -Pattern $rx -AllMatches -ErrorAction SilentlyContinue
  if ($hits) {
    foreach ($h in $hits) {
      Write-Warning "SECRET PATTERN HIT [$rx]: $($h.Path):$($h.LineNumber)"
      $issues++
    }
  }
}

$envFiles = Get-ChildItem -Path $root -Recurse -File -Force -Filter ".env*" |
  Where-Object { $_.Name -ne ".env.example" -and $_.FullName -notmatch '\\build\\|\\ephemeral\\' }
foreach ($ef in $envFiles) {
  Write-Warning "UNTRACKED/LOCAL ENV FILE PRESENT: $($ef.FullName)"
}

if ($issues -gt 0) {
  throw "Secret scan failed with $issues finding(s)."
}
Write-Output "Secret scan clean: 0 secret pattern hits across $($files.Count) scanned files."
