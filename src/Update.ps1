# Update.ps1: app updates from GitHub releases. No admin: it only replaces the installed copy in
# %LOCALAPPDATA%\StealthTether. Disguise changes (admin) are offered separately after the restart.
#   - check: GitHub's "latest release" API, at most once a day (and from the tray menu)
#   - a release has two assets: StealthTether.ps1 and StealthTether.ps1.sig (RSA-SHA256 signature, base64)
#   - the download is installed only if the signature matches the public key below AND its $Version is newer
#     than this one (so an old signed release can't be pushed back as an "update")
#   - never installs by itself: the user clicks "Install update"
# Release signing: tools\publish-release.ps1 (the private key never leaves the developer's PC).

$script:UpdateRepo = 'Lakhdarx/stealth-tether'
$script:UpdatePublicKey = '<RSAKeyValue><Modulus>7qnBQpYJ4EiFr/0FByqwF7PkZglabvVwdPBvfy5ltFj/PihCigK0r9ZBQbplxuO1rwTFvlIkGwNg1ZTX6tzlFVe6S2n1u4CJwPuWIDK+VqUJ9JOujcWB9K3Y3gmHFT+qW8ZwNnLVI7EDcCbfuRFGFRzxsT+wLQm4vqwtlRT8x8Df/KTxMH1zVq50qL042ydb6eyqNk0T4qOFs3FUNvo4HU2ctgz+Pho+zURYCgs5KdzVNQn3GcMUaL8tUPkJJHPRlvppV39HN+a39XTglaj78JkQ92p7T6Y1n8/btD6dzqBvoT6zWwdb3F1ggzjrS0AlBYDb6XKhSfcBTE3muH33h2vrSet7/JLT5tt8uhem0JI5ICObnUQzQXDv6TfXIgHdF4kNcl3tJQp6t3Y1rXIz5ae2ZIlfuS/CFFIM4DDI6ka+GyUvnmiRvZ8iilnE5lpI1zTYoLepAfo5B3iYDGguwdqxCOHjvALeMZaWFUbG2A27w91qFd/63LvBBj1rJcl1</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'
$script:UpdateAssetName = 'StealthTether.ps1'

# [version] of a build version string ('2026.12.06.1430'); $null for 'dev' or anything unreadable
function ConvertTo-AppVersion([string]$Text) {
  $v = $null
  if ($Text -and [version]::TryParse($Text.Trim().TrimStart('v', 'V'), [ref]$v)) { return $v }
  $null
}

function Get-UpdateApiUrl {
  $c = Get-Config
  # hidden setting for testing against a local fake release; the signature check still applies
  if ($c.PSObject.Properties['UpdateApi'] -and $c.UpdateApi) { return [string]$c.UpdateApi }
  "https://api.github.com/repos/$script:UpdateRepo/releases/latest"
}

function New-UpdateWebClient {
  # Windows PowerShell 5.1 may default to TLS 1.0/1.1, which GitHub refuses
  try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
  $wc = New-Object System.Net.WebClient
  $wc.Headers['User-Agent'] = 'StealthTether'
  $wc.Encoding = [Text.Encoding]::UTF8
  $wc
}

# Starts the check without blocking (the tray polls the task from its timer).
function Start-UpdateCheck {
  $wc = New-UpdateWebClient
  $wc.Headers['Accept'] = 'application/vnd.github+json'
  $wc.DownloadStringTaskAsync((Get-UpdateApiUrl))
}

# Reads a finished check. Returns $null if there is nothing newer, else the update's details.
function Read-UpdateCheck([string]$Json) {
  $r = $Json | ConvertFrom-Json
  $v = ConvertTo-AppVersion $r.tag_name
  if (-not $v) { throw "release tag '$($r.tag_name)' is not a version" }
  $ps1 = $r.assets | Where-Object { $_.name -eq $script:UpdateAssetName } | Select-Object -First 1
  $sig = $r.assets | Where-Object { $_.name -eq "$script:UpdateAssetName.sig" } | Select-Object -First 1
  if (-not $ps1 -or -not $sig) { throw "release $($r.tag_name) has no $script:UpdateAssetName + .sig" }
  $mine = ConvertTo-AppVersion $Version
  if ($mine -and $v -le $mine) { return $null }
  [pscustomobject]@{
    Version = ([string]$r.tag_name).Trim().TrimStart('v', 'V')
    Name    = $(if ($r.name) { [string]$r.name } else { [string]$r.tag_name })
    Notes   = [string]$r.body
    Page    = [string]$r.html_url
    Ps1Url  = [string]$ps1.browser_download_url
    SigUrl  = [string]$sig.browser_download_url
  }
}

# Waits for a download task while the UI keeps drawing. Returns the result or throws.
function Wait-UpdateTask($Task, [int]$TimeoutSec = 120) {
  $end = (Get-Date).AddSeconds($TimeoutSec)
  while (-not $Task.IsCompleted) {
    if ((Get-Date) -gt $end) { throw 'the download timed out' }
    if ($script:UiPump) { Wait-Ui 150 } else { Start-Sleep -Milliseconds 150 }
  }
  if ($Task.IsFaulted) { throw $Task.Exception.GetBaseException() }
  if ($Task.IsCanceled) { throw 'the download was cancelled' }
  $Task.Result
}

# Checks the signature of a downloaded release file. Throws if it doesn't match.
function Test-UpdateSignature([byte[]]$Data, [string]$SigBase64) {
  $sig = [Convert]::FromBase64String($SigBase64.Trim())
  $rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider
  try {
    $rsa.FromXmlString($script:UpdatePublicKey)
    $ok = $rsa.VerifyData($Data, $sig, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
  } finally { $rsa.Dispose() }
  if (-not $ok) { throw 'the download is not signed by Stealth Tether (signature mismatch). Nothing was changed.' }
}

# Downloads, checks and installs an update (from Read-UpdateCheck). Returns the installed version.
# The caller restarts the app afterwards.
function Install-Update($Info) {
  $wc = New-UpdateWebClient
  $data = Wait-UpdateTask ($wc.DownloadDataTaskAsync($Info.Ps1Url))
  $wc2 = New-UpdateWebClient
  $sig = Wait-UpdateTask ($wc2.DownloadStringTaskAsync($Info.SigUrl))
  Test-UpdateSignature $data $sig
  # the signed file's own version must be newer (not just the release tag)
  $text = (New-Object Text.UTF8Encoding $false).GetString($data)
  if ($text -notmatch "(?m)^\`$Version = '([^']+)'") { throw 'the download has no version' }
  $newText = $Matches[1]
  $newV = ConvertTo-AppVersion $newText
  $mine = ConvertTo-AppVersion $Version
  if (-not $newV) { throw 'the download has no version' }
  if ($mine -and $newV -le $mine) { throw "the download (v$newText) is not newer than this version (v$Version)" }
  New-Item -ItemType Directory -Force $script:InstallDir | Out-Null
  $tmp = "$script:InstalledScript.new"
  [IO.File]::WriteAllBytes($tmp, $data)
  if (Test-Path $script:InstalledScript) { Copy-Item $script:InstalledScript "$script:InstalledScript.previous" -Force }
  Move-Item $tmp $script:InstalledScript -Force
  $c = Get-Config; $c.UpdatedFrom = $Version; Save-Config $c
  Write-Log "Update installed: v$Version -> v$newText (signature OK)"
  $newText
}

# Disguise state, for Stealth ON (runs the setup if not 'current') and for updates:
#   'none' = not set up, 'old' = set up but from an older disguise version, 'current'
function Get-DisguiseState {
  if (-not (Test-DisguiseInstalled)) { return 'none' }
  # compare only the disguise code's fingerprint (see build.ps1), so an app-only update doesn't need this.
  # A protected copy older than 2026-12-04 11:29 has no $DisguiseVersion line at all (= needs the update).
  $pf = Get-ScriptDisguiseVersion $script:PfScript
  if ($pf -and $pf -eq $DisguiseVersion) { 'current' } else { 'old' }
}

# the $DisguiseVersion stamped into a built StealthTether.ps1 ($null if none)
function Get-ScriptDisguiseVersion([string]$Path) {
  $hit = Select-String -LiteralPath $Path -Pattern "^\`$DisguiseVersion = '(.+)'" -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($hit) { $hit.Matches[0].Groups[1].Value }
}
