# test-cycle.ps1: full Stealth ON / OFF test starting from "airplane OFF".
# Ends by putting the PC back to how it started (airplane ON + Bluetooth ON + phone internet).
# Self-healing: the final restore step retries for several minutes. Results -> $Out.
param([Parameter(Mandatory)][string]$Phone, [string]$Out = "$PSScriptRoot\..\test-results\test-cycle-result.txt")
$ErrorActionPreference = 'Stop'
$Version = 'test'
$script:EntryScript = Join-Path $PSScriptRoot '..\StealthTether.dev.ps1'
. (Join-Path $PSScriptRoot '..\src\Load-Core.ps1')
. (Join-Path $PSScriptRoot '..\src\Core.ps1')
. (Join-Path $PSScriptRoot '..\src\App.ps1')
function Log($m) { $l = '{0:HH:mm:ss}  {1}' -f (Get-Date), $m; Add-Content $Out $l -Encoding UTF8 }
function Snap($label) { Log ("$label :: " + (Get-StatusText) + " | Internet: " + (Test-Internet) + " | BT tray icon: " + (Get-BtTrayIcon)) }
Set-Content $Out "=== test-cycle $(Get-Date) ===" -Encoding UTF8

$origTray = Get-BtTrayIcon
$results = @{}
try {
  Snap 'START'
  # 1. simulate normal use: airplane OFF
  Set-AirplaneMode $false; Start-Sleep -Seconds 8
  Snap '1 airplane OFF'

  # 2. Stealth ON
  $t = Get-Date
  $net = Enable-Stealth -NoUi
  Log ("2 Enable-Stealth returned internet=$net in {0:N0}s" -f ((Get-Date) - $t).TotalSeconds)
  Snap '2 after Stealth ON'
  $results.On = ($net -and (Get-AirplaneMode) -and (Get-PanStatus).Up -and (Get-RadioState WiFi) -ne 'On')

  # 3. Stealth OFF
  $t = Get-Date
  Disable-Stealth
  Start-Sleep -Seconds 5
  Log ("3 Disable-Stealth took {0:N0}s" -f ((Get-Date) - $t).TotalSeconds)
  Snap '3 after Stealth OFF'
  $results.Off = (-not (Get-AirplaneMode)) -and ((Get-BtTrayIcon) -eq $origTray)
} catch { Log "ERROR: $($_.Exception.Message)" }

# 4. Put the PC back the way the user left it: airplane ON + BT ON + phone internet
$deadline = (Get-Date).AddMinutes(5)
$restored = $false
while (-not $restored -and (Get-Date) -lt $deadline) {
  try {
    if (-not (Get-AirplaneMode)) { Set-AirplaneMode $true; Start-Sleep 2 }
    if ((Get-RadioState Bluetooth) -ne 'On') { Set-RadioState Bluetooth $true; Start-Sleep 3 }
    $r = Connect-PhonePan $Phone 30
    $restored = (Get-PanStatus).Up
  } catch { Log "Restore attempt failed: $($_.Exception.Message)"; Start-Sleep 5 }
}
if ((Get-BtTrayIcon) -ne $origTray) { Set-BtTrayIcon $origTray }
$c = Get-Config; $c.StealthOn = $false; $c.Saved = $null; Save-Config $c
Start-Sleep 2
Snap '4 RESTORED to original'
Log ("RESULT: ON=" + $results.On + " OFF=" + $results.Off + " RESTORED=" + $restored)
