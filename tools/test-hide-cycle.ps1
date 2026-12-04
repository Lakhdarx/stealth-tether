# test-hide-cycle.ps1: Stealth OFF then Stealth ON with the installed app, recording after each step:
# network list (Get-NetConnectionProfile), phone link, internet. Each step drops the Bluetooth link for ~15 s.
param([string]$Out = "$PSScriptRoot\..\test-results\test-hide-cycle-result.txt")
$app = "$env:LOCALAPPDATA\StealthTether\StealthTether.ps1"
. "$PSScriptRoot\..\src\Load-Core.ps1"; . "$PSScriptRoot\..\src\Core.ps1"
$lines = New-Object System.Collections.Generic.List[string]
function Snap($label) {
  $lines.Add("=== $label  $(Get-Date -f HH:mm:ss)")
  $lines.Add("networks listed: " + ((Get-NetConnectionProfile -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name) [$($_.InterfaceAlias)] $($_.IPv4Connectivity)" }) -join '; '))
  $lines.Add("phone link up: $((Get-PanStatus).Up)   internet: $(Test-Internet)   airplane: $(Get-AirplaneMode)")
  Set-Content $Out $lines
}
Snap 'start'
& powershell -NoProfile -ExecutionPolicy Bypass -File $app off | Out-Null
Start-Sleep 8; Snap 'after Stealth OFF (network should be listed again, link back up)'
& powershell -NoProfile -ExecutionPolicy Bypass -File $app on | Out-Null
Start-Sleep 8; Snap 'after Stealth ON (network hidden, link up, internet)'
$lines.Add('DONE'); Set-Content $Out $lines
