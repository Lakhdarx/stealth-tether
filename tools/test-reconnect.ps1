# test-reconnect.ps1: disconnects the phone link and reconnects it from code (method A1).
# Self-healing: keeps retrying (incl. Bluetooth off/on) for up to ~4 minutes. Writes results to $Out.
param([Parameter(Mandatory)][string]$Phone, [string]$Out = "$PSScriptRoot\..\test-results\test-reconnect-result.txt")
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\src\Load-Core.ps1')
. (Join-Path $PSScriptRoot '..\src\Core.ps1')
function Log($m) { $l = '{0:HH:mm:ss.fff}  {1}' -f (Get-Date), $m; Add-Content $Out $l -Encoding UTF8 }
Set-Content $Out "=== test-reconnect $(Get-Date) ===" -Encoding UTF8

try {
  Log ("Before: PAN up=" + (Get-PanStatus).Up + " internet=" + (Test-Internet))
  Log ("Menu (connected): " + (([StealthTether.ShellDeviceMenu]::GetMenu($Phone) | ForEach-Object Path) -join ' | '))
  $t0 = Get-Date
  Log ("Disconnect: " + (Disconnect-PhonePan $Phone))
  for ($i = 0; $i -lt 20 -and (Get-PanStatus).Up; $i++) { Start-Sleep -Milliseconds 500 }
  Log ("After disconnect: PAN up=" + (Get-PanStatus).Up)
  Start-Sleep -Seconds 2
  Log ("Menu (disconnected): " + (([StealthTether.ShellDeviceMenu]::GetMenu($Phone) | ForEach-Object Path) -join ' | '))
} catch { Log "Disconnect phase error: $($_.Exception.Message)" }

$ok = $false
$deadline = (Get-Date).AddMinutes(4)
$attempt = 0
while (-not $ok -and (Get-Date) -lt $deadline) {
  $attempt++
  try {
    $t1 = Get-Date
    $r = Connect-PhonePan $Phone 30
    Log ("Attempt ${attempt}: $r in {0:N1}s" -f ((Get-Date) - $t1).TotalSeconds)
    $ok = $true
  } catch {
    Log "Attempt ${attempt} failed: $($_.Exception.Message)"
    if ($attempt % 2 -eq 0) {
      try { Log 'Fallback: Bluetooth radio off/on'; Set-RadioState Bluetooth $false; Start-Sleep 3; Set-RadioState Bluetooth $true; Start-Sleep 6 } catch { Log "Radio toggle failed: $_" }
    } else { Start-Sleep -Seconds 4 }
  }
}
Start-Sleep -Seconds 2
Log ("Final: PAN up=" + (Get-PanStatus).Up + " internet=" + (Test-Internet))
Log ('RESULT: ' + $(if ($ok) { 'PASS' } else { 'FAIL' }))
