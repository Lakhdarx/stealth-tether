# Core.ps1: PowerShell-side helpers (no UI). Needs the C# types loaded first (Load-Core.ps1).

$script:NapUuid = '00001116-0000-1000-8000-00805F9B34FB'  # Bluetooth "Network Access Point" service

# The tray runs its work on the UI thread; it sets $script:UiPump (DoEvents) so the status popup keeps
# drawing and animating during waits. From the command line it's $null and this is a plain sleep.
$script:UiPump = $null
function Wait-Ui([int]$Ms) {
  $end = (Get-Date).AddMilliseconds($Ms)
  do {
    if ($script:UiPump) { & $script:UiPump }
    Start-Sleep -Milliseconds 100
  } while ((Get-Date) -lt $end)
}

# ---------- WinRT radios (Wi-Fi / Bluetooth) ----------
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$script:AsTaskOp = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
  $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
[void][Windows.Devices.Radios.Radio, Windows.System.Devices, ContentType = WindowsRuntime]

function Wait-WinRT($op, [Type]$type) {
  $t = $script:AsTaskOp.MakeGenericMethod($type).Invoke($null, @($op))
  if (-not $t.Wait(30000)) { throw 'WinRT call timed out' }
  $t.Result
}

function Get-Radio([string]$Kind) {  # 'WiFi' or 'Bluetooth'
  [void](Wait-WinRT ([Windows.Devices.Radios.Radio]::RequestAccessAsync()) ([Windows.Devices.Radios.RadioAccessStatus]))
  $all = Wait-WinRT ([Windows.Devices.Radios.Radio]::GetRadiosAsync()) ([System.Collections.Generic.IReadOnlyList[Windows.Devices.Radios.Radio]])
  $all | Where-Object { $_.Kind -eq $Kind } | Select-Object -First 1
}

function Get-RadioState([string]$Kind) { $r = Get-Radio $Kind; if ($r) { "$($r.State)" } else { 'None' } }

function Set-RadioState([string]$Kind, [bool]$On) {
  $r = Get-Radio $Kind
  if (-not $r) { throw "No $Kind radio found" }
  $state = if ($On) { [Windows.Devices.Radios.RadioState]::On } else { [Windows.Devices.Radios.RadioState]::Off }
  $res = Wait-WinRT ($r.SetStateAsync($state)) ([Windows.Devices.Radios.RadioAccessStatus])
  if ("$res" -ne 'Allowed') { throw "Setting $Kind failed: $res" }
}

function Get-AirplaneMode { [StealthTether.Radios]::IsAirplaneOn() }
function Set-AirplaneMode([bool]$On) { [StealthTether.Radios]::SetAirplane($On) }

# Paired Bluetooth devices that can share internet (expose the NAP service).
function Get-NapPhones {
  $nap = Get-PnpDevice -Class Bluetooth -ErrorAction SilentlyContinue |
         Where-Object { $_.InstanceId -like "BTHENUM\{$script:NapUuid}*" }
  foreach ($n in $nap) {
    if ($n.InstanceId -match '&([0-9A-F]{12})_C') {
      $addr = $Matches[1]
      $dev = Get-PnpDevice -Class Bluetooth -ErrorAction SilentlyContinue |
             Where-Object { $_.InstanceId -like "BTHENUM\DEV_$addr\*" } | Select-Object -First 1
      [pscustomobject]@{
        Name    = $(if ($dev) { $dev.FriendlyName } else { $addr })
        Address = ($addr -replace '(..)(?!$)', '$1:')
      }
    }
  }
}

# The Bluetooth PAN network adapter and whether it has a working link.
# Locked = Internet lock on (TCP/IP unbound, see Set-InternetLockBinding): then there's no address or gateway on
# purpose, and a connected adapter counts as Up (so auto-reconnect leaves it alone).
function Get-PanStatus {
  $ad = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -like '*Personal Area Network*' } | Select-Object -First 1
  if (-not $ad) { return [pscustomobject]@{ Adapter = $null; Up = $false; Gateway = $null; Locked = $false } }
  $locked = Test-PanUnbound $ad.Name
  $gw = if (-not $locked) { (Get-NetIPConfiguration -InterfaceIndex $ad.ifIndex -ErrorAction SilentlyContinue).IPv4DefaultGateway.NextHop }
  [pscustomobject]@{ Adapter = $ad.Name; Up = ($ad.Status -eq 'Up' -and ($gw -or $locked)); Gateway = $gw; Locked = $locked }
}

# $true if IPv4 is unbound from the Bluetooth network adapter (= Internet lock on). Readable without admin.
function Test-PanUnbound([string]$AdapterName) {
  if (-not $AdapterName) { $AdapterName = (Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -like '*Personal Area Network*' } | Select-Object -First 1).Name }
  if (-not $AdapterName) { return $false }
  $b = Get-NetAdapterBinding -Name $AdapterName -ComponentID ms_tcpip -ErrorAction SilentlyContinue
  [bool]($b -and -not $b.Enabled)
}

# Real internet check (TCP to well-known hosts, no ping dependency).
function Test-Internet {
  foreach ($h in @(@('1.1.1.1', 443), @('8.8.8.8', 53), @('www.msftconnecttest.com', 80))) {
    $c = New-Object Net.Sockets.TcpClient
    try {
      $t = $c.ConnectAsync($h[0], $h[1])
      $done = $false
      for ($i = 0; $i -lt 30 -and -not $done; $i++) { $done = $t.Wait(100); if ($script:UiPump) { & $script:UiPump } }
      if ($done -and $c.Connected) { return $true }
    } catch { } finally { $c.Close() }   # also when the connect throws (no socket leak every 30 s)
  }
  return $false
}

# Connect to the phone as an access point. Returns a short text describing the result.
function Connect-PhonePan([string]$PhoneName, [int]$TimeoutSec = 25) {
  if ((Get-PanStatus).Up) { return 'already-connected' }
  $menu = [StealthTether.ShellDeviceMenu]::GetMenu($PhoneName)
  $item = $menu | Where-Object { -not $_.IsSubmenu -and -not $_.Disabled -and $_.Path -match 'access point' } | Select-Object -First 1
  if (-not $item) {
    throw "No 'Access point' option on '$PhoneName'. Menu was: " + (($menu | ForEach-Object Path) -join ' | ')
  }
  [void][StealthTether.ShellDeviceMenu]::Invoke($PhoneName, $item.Path)
  # Windows showed an error box (closed by us; e.g. the phone's tethering is off): no point waiting
  $box = [StealthTether.ShellDeviceMenu]::LastDialogText
  if ($box -and -not (Get-PanStatus).Up) { throw "Windows couldn't connect to the phone (it said: $box)." }
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  while ((Get-Date) -lt $deadline) {
    Wait-Ui 700
    if ((Get-PanStatus).Up) { return 'connected' }
  }
  throw "Clicked '$($item.Path)' but the connection didn't come up within $TimeoutSec s."
}

function Disconnect-PhonePan([string]$PhoneName) {
  if (-not (Get-PanStatus).Up) { return 'not-connected' }
  $r = [StealthTether.ShellDeviceMenu]::Invoke($PhoneName, 'Disconnect from device network')
  if (-not $r) { throw "No 'Disconnect from device network' option on '$PhoneName'." }
  return 'disconnected'
}
