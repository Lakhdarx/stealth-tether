# set-bluetooth-radio.ps1: turns the Bluetooth radio on or off (same as the Bluetooth switch), or just reports it.
# Test helper, no admin. Turning it off drops the phone link (Stealth Tether's auto-reconnect brings it back).
#   set-bluetooth-radio.ps1 -State Off|On|Show
param([ValidateSet('On', 'Off', 'Show')][string]$State = 'Show')
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Devices.Radios.Radio, Windows.System.Devices, ContentType = WindowsRuntime]
function Wait-Op($op, [type]$t) {
  $m = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
  $task = $m.MakeGenericMethod($t).Invoke($null, @($op)); $task.Wait(); $task.Result
}
$radios = Wait-Op ([Windows.Devices.Radios.Radio]::GetRadiosAsync()) ([System.Collections.Generic.IReadOnlyList[Windows.Devices.Radios.Radio]])
$bt = $radios | Where-Object Kind -eq 'Bluetooth' | Select-Object -First 1
if (-not $bt) { 'No Bluetooth radio'; exit 1 }
if ($State -ne 'Show') {
  $r = Wait-Op ($bt.SetStateAsync([Windows.Devices.Radios.RadioState]::$State)) ([Windows.Devices.Radios.RadioAccessStatus])
  "SetState $State -> $r"
}
"Bluetooth: $($bt.State)"
