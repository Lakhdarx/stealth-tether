# Builds, signs and (with -Publish) publishes a GitHub release that the app's updater accepts.
#   .\tools\publish-release.ps1 -Title 'Stealth Tether 1.1' -NotesFile notes.md            # build + sign only (check dist\)
#   .\tools\publish-release.ps1 -Title 'Stealth Tether 1.1' -NotesFile notes.md -Publish   # + gh release create
# Needs: private\release-signing-key.xml (the private key; never commit or share it; keep a backup), and for
# -Publish the GitHub CLI (gh) logged in. The release tag is v<build version>; the app compares those versions.
# Output: dist\StealthTether.ps1 + dist\StealthTether.ps1.sig (RSA-SHA256 of the exact file bytes, base64).
param(
  [Parameter(Mandatory)][string]$Title,
  [string]$NotesFile,
  [string]$Version = (Get-Date -Format 'yyyy.MM.dd.HHmm'),
  [string]$KeyFile,
  [string]$OutDir,
  [switch]$Publish,
  [switch]$NoBuild
)
$ErrorActionPreference = 'Stop'
$proj = Split-Path $PSScriptRoot -Parent
if (-not $KeyFile) { $KeyFile = Join-Path $proj 'private\release-signing-key.xml' }
if (-not $OutDir) { $OutDir = Join-Path $proj 'dist' }
if (-not (Test-Path $KeyFile)) { throw "Signing key not found: $KeyFile" }

if (-not $NoBuild) { & (Join-Path $proj 'build.ps1') -Version $Version }
$src = Join-Path $proj 'dist\StealthTether.ps1'
$text = [IO.File]::ReadAllText($src)
if ($text -notmatch "(?m)^\`$Version = '([^']+)'") { throw 'Built file has no $Version line' }
$Version = $Matches[1]
New-Item -ItemType Directory -Force $OutDir | Out-Null
$file = Join-Path $OutDir 'StealthTether.ps1'
if ($file -ne $src) { Copy-Item $src $file -Force }
$data = [IO.File]::ReadAllBytes($file)

# sign
$rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider
$rsa.FromXmlString([IO.File]::ReadAllText($KeyFile))
if ($rsa.PublicOnly) { throw "$KeyFile is a public key; signing needs the private one" }
$sig = $rsa.SignData($data, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
$rsa.Dispose()
[IO.File]::WriteAllText("$file.sig", [Convert]::ToBase64String($sig))

# check it the way the app will: with the public key embedded in the built file
if ($text -notmatch "(?m)^\`$script:UpdatePublicKey = '([^']+)'") { throw 'Built file has no embedded public key' }
$pub = New-Object System.Security.Cryptography.RSACryptoServiceProvider
$pub.FromXmlString($Matches[1])
if (-not $pub.VerifyData($data, $sig, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)) {
  throw 'The signature does not verify with the public key in the app: the key pair does not match. Not publishing.'
}
$pub.Dispose()
"Signed v$Version ($($data.Length) bytes): $file(.sig). Verified with the app's public key."

if ($Publish) {
  $tag = "v$Version"
  $ghArgs = @('release', 'create', $tag, $file, "$file.sig", '--title', $Title)
  if ($NotesFile) { $ghArgs += @('--notes-file', $NotesFile) } else { $ghArgs += @('--notes', '') }
  & gh @ghArgs
  if ($LASTEXITCODE) { throw "gh release create failed ($LASTEXITCODE)" }
  "Published $tag."
}
