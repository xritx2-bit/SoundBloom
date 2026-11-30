$ErrorActionPreference = 'Stop'

$signingDir = Join-Path $env:USERPROFILE ".soundbloom\signing"
New-Item -ItemType Directory -Path $signingDir -Force | Out-Null

$keystorePath = Join-Path $signingDir "soundbloom-upload.jks"
$keyPropsPath = Join-Path $signingDir "key.properties"
$keytool = "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"
if (-not (Test-Path $keytool)) {
  throw "keytool.exe not found at $keytool"
}

if (-not (Test-Path $keystorePath)) {
  $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
  $bytes = New-Object byte[] 24
  $rng.GetBytes($bytes)
  $storePass = [Convert]::ToBase64String($bytes).Replace('+', 'A').Replace('/', 'B').Replace('=', '')
  $keyPass = $storePass

  & $keytool -genkeypair `
    -v `
    -keystore $keystorePath `
    -storetype PKCS12 `
    -keyalg RSA `
    -keysize 4096 `
    -validity 10000 `
    -alias soundbloom_upload `
    -storepass $storePass `
    -keypass $keyPass `
    -dname "CN=SoundBloom Release, O=SoundBloom, C=IN"
  if ($LASTEXITCODE -ne 0) { throw "keytool failed" }

  $escapedPath = $keystorePath.Replace('\', '\\')
  Set-Content -Path $keyPropsPath -Encoding Ascii -Value @"
storePassword=$storePass
keyPassword=$keyPass
keyAlias=soundbloom_upload
storeFile=$escapedPath
"@
  Write-Output "Generated Android upload keystore: $keystorePath"
  Write-Output "Generated key.properties (outside Git): $keyPropsPath"
} else {
  Write-Output "Android upload keystore already exists: $keystorePath"
}

# Generate Ed25519 update signing keypair via PyNaCl outside Git
$edPrivPath = Join-Path $signingDir "update_ed25519.key"
$edPubPath = Join-Path $signingDir "update_ed25519.pub.b64"
if (-not (Test-Path $edPrivPath)) {
  python -c "
import base64
from nacl.signing import SigningKey
sk = SigningKey.generate()
open(r'$edPrivPath', 'wb').write(sk.encode())
open(r'$edPubPath', 'w', encoding='ascii').write(base64.b64encode(sk.verify_key.encode()).decode('ascii'))
print('Generated Ed25519 update keypair:', base64.b64encode(sk.verify_key.encode()).decode('ascii'))
"
} else {
  Write-Output "Ed25519 update keypair already exists: $edPrivPath"
}
