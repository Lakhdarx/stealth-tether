# test-full.ps1: full test of Stealth ON/OFF in all starting states, with checks. Not admin.
#   test-full.ps1 -Step <name>     (one step at a time, so a person can watch; results -> test-results\test-full.txt)
# Steps: snap | off | on | on-again | off-again | prep-btoff | prep-panup | drop-link | radio-off | radio-on
# Note: run from a packaged app (Claude desktop), HKCU writes are virtualized: the BtTrayIcon value seen here may
# differ from the real one. Check it from a process started through Explorer.
# Wi-Fi guard: the PC's own internet runs over Wi-Fi during tests; if anything turns Wi-Fi off, it goes back on.
param([Parameter(Mandatory)][string]$Step, [string]$Out)
$ErrorActionPreference = 'Stop'
$Version = 'test'
$root = Split-Path $PSScriptRoot -Parent
if (-not $Out) { $Out = "$root\test-results\test-full.txt" }
$script:EntryScript = Join-Path $root 'StealthTether.dev.ps1'
. "$root\src\Load-Core.ps1"; . "$root\src\Core.ps1"; . "$root\src\Disguise.ps1"; . "$root\src\App.ps1"

function Log($m) { $l = '{0:HH:mm:ss}  {1}' -f (Get-Date), $m; Add-Content $Out $l -Encoding UTF8; $l }
function Protect-WiFi { if ((Get-RadioState WiFi) -ne 'On') { Set-RadioState WiFi $true; Log '!! Wi-Fi was off -> switched back on' } }

# internet through the phone specifically (Wi-Fi is up too, so a plain check proves nothing)
function Test-PanInternet {
  $pan = Get-PanStatus
  if (-not $pan.Up) { return $false }
  $ip = (Get-NetIPAddress -InterfaceAlias $pan.Adapter -AddressFamily IPv4 -ErrorAction SilentlyContinue).IPAddress | Select-Object -First 1
  if (-not $ip) { return $false }
  $code = & curl.exe -s -o NUL -w '%{http_code}' --max-time 8 --interface $ip http://www.msftconnecttest.com/connecttest.txt
  return ($code -eq '200')
}

function Get-Snap {
  $pk = Get-PanClassKey
  $ndis = if ($pk) { "$((Get-ItemProperty $pk.Key -ErrorAction SilentlyContinue).'*NdisDeviceType')" } else { 'n/a (no adapter)' }
  $mod = Get-ItemProperty $script:WhModsKey -ErrorAction SilentlyContinue
  $nStyles = @((Get-Item "$script:WhModsKey\Settings" -ErrorAction SilentlyContinue).Property | Where-Object { $_ -like '*.target' }).Count
  $cfg = Get-Config
  [pscustomobject]@{
    Airplane = [bool](Get-AirplaneMode); WiFi = Get-RadioState WiFi; Bluetooth = Get-RadioState Bluetooth
    PanUp = [bool](Get-PanStatus).Up; PanInternet = Test-PanInternet; Ndis = $ndis; BtTrayIcon = Get-BtTrayIcon
    ModDisabled = [int]$mod.Disabled; ModRules = $nStyles; StealthOn = [bool]$cfg.StealthOn
    Saved = $(if ($cfg.Saved) { $cfg.Saved | ConvertTo-Json -Compress } else { 'null' })
  }
}
function Write-Snap($label) { $s = Get-Snap; Log ("$label :: " + (($s.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' | ')); $s }
function Check($name, $cond) { Log ("  CHECK {0,-45} {1}" -f $name, $(if ($cond) { 'PASS' } else { '**FAIL**' })) }

Protect-WiFi
$t = Get-Date
try {
  switch ($Step) {
    'snap' { $null = Write-Snap 'SNAP' }
    { $_ -in 'off', 'off-again' } {
      $before = Get-Config
      $pre0 = Get-Snap
      Log "=== $Step (saved: $(if ($before.Saved) { $before.Saved | ConvertTo-Json -Compress } else { 'null' })) ==="
      Disable-Stealth; Protect-WiFi; Start-Sleep 3
      $s = Write-Snap ("after OFF ({0:N0} s)" -f ((Get-Date) - $t).TotalSeconds)
      Check 'config StealthOn=false, Saved=null' (-not $s.StealthOn -and $s.Saved -eq 'null')
      Check 'mod unloaded (Disabled=1)' ($s.ModDisabled -eq 1)
      Check 'network not hidden (*NdisDeviceType unset)' ($s.Ndis -in '', 'n/a (no adapter)')
      Check 'Settings app not running' (-not (Get-Process SystemSettings -ErrorAction SilentlyContinue))
      if ($before.Saved) {
        $sv = $before.Saved
        if ($sv.PSObject.Properties['Airplane']) { Check "airplane restored ($($sv.Airplane))" ($s.Airplane -eq [bool]$sv.Airplane) }
        else { Check 'airplane not touched' ($s.Airplane -eq $pre0.Airplane) }
        Check "Wi-Fi restored ($($sv.WiFi))" ($s.WiFi -eq $sv.WiFi)
        Check "Bluetooth restored ($($sv.Bluetooth))" ($s.Bluetooth -eq $sv.Bluetooth)
        Check "BT tray icon restored ($($sv.BtTrayIcon))" ($s.BtTrayIcon -eq [bool]$sv.BtTrayIcon)
        if ($sv.Bluetooth -eq 'On') { Check "phone link restored (was up: $($sv.PanWasUp))" ($s.PanUp -eq [bool]$sv.PanWasUp) }
      }
    }
    { $_ -in 'on', 'on-again' } {
      $before = Get-Config
      $pre = Write-Snap "=== $Step, before"
      $net = Enable-Stealth -NoUi; Protect-WiFi
      $s = Write-Snap ("after ON, returned internet=$net ({0:N0} s)" -f ((Get-Date) - $t).TotalSeconds)
      Check 'Enable-Stealth returned $true' ($net -eq $true)
      Check 'airplane not touched' ($s.Airplane -eq $pre.Airplane)
      Check 'Bluetooth On' ($s.Bluetooth -eq 'On')
      Check 'phone link up' $s.PanUp
      Check 'internet through the phone' $s.PanInternet
      Check 'network hidden (*NdisDeviceType=1)' ($s.Ndis -eq '1')
      Check 'BT tray icon hidden' (-not $s.BtTrayIcon)
      Check 'mod loaded with rules' ($s.ModDisabled -eq 0 -and $s.ModRules -gt 10)
      Check 'config StealthOn' $s.StealthOn
      if ($Step -eq 'on-again') { Check 'Saved state kept from first ON' ($s.Saved -eq ($before.Saved | ConvertTo-Json -Compress)) }
      else {
        $sv = (Get-Config).Saved
        Check 'Saved state = state before ON' ($sv.WiFi -eq $pre.WiFi -and $sv.Bluetooth -eq $pre.Bluetooth -and [bool]$sv.PanWasUp -eq $pre.PanUp -and [bool]$sv.BtTrayIcon -eq $pre.BtTrayIcon)
      }
    }
    'prep-btoff' {   # normal PC: airplane off, Bluetooth off
      if (Get-AirplaneMode) { Set-AirplaneMode $false; Start-Sleep 3 }
      if ((Get-RadioState Bluetooth) -eq 'On') { Set-RadioState Bluetooth $false; Start-Sleep 3 }
      Protect-WiFi; $null = Write-Snap 'prepared: airplane off, Bluetooth off'
    }
    'prep-panup' {   # airplane on, Bluetooth on, already tethered (PanWasUp case)
      if (-not (Get-AirplaneMode)) { Set-AirplaneMode $true; Start-Sleep 3 }
      if ((Get-RadioState Bluetooth) -ne 'On') { Set-RadioState Bluetooth $true; Start-Sleep 5 }
      Protect-WiFi
      $ph = (Get-Config).PhoneName
      $dl = (Get-Date).AddSeconds(60); $r = $null
      while (-not (Get-PanStatus).Up -and (Get-Date) -lt $dl) { try { $r = Connect-PhonePan $ph } catch { Start-Sleep 3 } }
      $null = Write-Snap "prepared: airplane on, Bluetooth on, tethered ($r)"
    }
    'drop-link' {
      $ph = (Get-Config).PhoneName
      Log "drop-link: $(Disconnect-PhonePan $ph)"
      Start-Sleep 3; $null = Write-Snap 'after dropping the phone link'
    }
    'radio-off' { Set-RadioState Bluetooth $false; Start-Sleep 3; $null = Write-Snap 'after Bluetooth radio OFF' }
    'radio-on'  { Set-RadioState Bluetooth $true; Start-Sleep 3; $null = Write-Snap 'after Bluetooth radio ON' }
    default { throw "unknown step $Step" }
  }
} catch { Log "ERROR in ${Step}: $($_.Exception.Message)" }
Protect-WiFi
