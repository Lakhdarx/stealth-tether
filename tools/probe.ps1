# probe.ps1: dev tool. Loads the C# sources from ..\src via Add-Type and runs a command.
#   probe.ps1 radios | devices | menu "<device>" | nap | invoke "<device>" "<item text>"
# Only "invoke" changes anything.
param([Parameter(Position=0)][string]$Cmd = 'radios', [Parameter(Position=1)][string]$A1, [Parameter(Position=2)][string]$A2)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\src\Load-Core.ps1')
. (Join-Path $PSScriptRoot '..\src\Core.ps1')

switch ($Cmd) {
  'radios'  { "Airplane mode: " + $(if ([StealthTether.Radios]::IsAirplaneOn()) {'ON'} else {'OFF'})
              "Wi-Fi: " + (Get-RadioState WiFi)
              "Bluetooth: " + (Get-RadioState Bluetooth) }
  'devices' { [StealthTether.ShellDeviceMenu]::ListDevices() }
  'menu'    { [StealthTether.ShellDeviceMenu]::GetMenu($A1) | ForEach-Object { $(if ($_.IsSubmenu) {'[+] '} else {'    '}) + $_.Path + $(if ($_.Disabled) {' (disabled)'}) } }
  'nap'     { Get-NapPhones | Format-Table -AutoSize | Out-String; Get-PanStatus | Format-List | Out-String; "Internet: " + (Test-Internet) }
  'invoke'  { $r = [StealthTether.ShellDeviceMenu]::Invoke($A1, $A2); if ($r) { "INVOKED: $r" } else { "NOT FOUND" } }
}
