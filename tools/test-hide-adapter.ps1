# test-hide-adapter.ps1 (run as admin): tries Windows' "hidden adapter" flag (NCF_HIDDEN = 0x8 in the adapter's
# Characteristics value) on the Bluetooth PAN adapter, to see whether Control Panel > Network Connections,
# Settings > Advanced network settings and Task Manager stop listing it.
#   on  = remember the original Characteristics value, add 0x8, restart the adapter
#   off = put the original value back, restart the adapter
# Each restart drops the phone link for a few seconds (Stealth Tether's auto-reconnect brings it back).
param([ValidateSet('on', 'off')][string]$Mode = 'on', [string]$Out = "$PSScriptRoot\..\test-results\hide-adapter-result.txt")
$ErrorActionPreference = 'Stop'
$env:PSModulePath = "$PSHOME\Modules;$env:ProgramFiles\WindowsPowerShell\Modules"
New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
function Write-Out($m) { "$(Get-Date -Format HH:mm:ss)  $m" | Tee-Object -FilePath $Out -Append }

$a = Get-NetAdapter -IncludeHidden | Where-Object InterfaceDescription -match 'Personal Area Network' | Select-Object -First 1
if (-not $a) { Write-Out 'PAN adapter not found (Bluetooth off?)'; exit 1 }
$cls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
$key = Get-ChildItem $cls | Where-Object { (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).NetCfgInstanceId -eq $a.InterfaceGuid } | Select-Object -First 1
$p = Get-ItemProperty $key.PSPath
Write-Out "mode=$Mode adapter='$($a.Name)' key=$($key.PSChildName) Characteristics=0x$('{0:X}' -f $p.Characteristics) saved=$($p.StealthTetherOrigCharacteristics)"

if ($Mode -eq 'on') {
  if ($null -eq $p.StealthTetherOrigCharacteristics) {
    New-ItemProperty $key.PSPath -Name StealthTetherOrigCharacteristics -Value ([int]$p.Characteristics) -PropertyType DWord -Force | Out-Null
  }
  Set-ItemProperty $key.PSPath -Name Characteristics -Value ([int]$p.Characteristics -bor 0x8) -Type DWord
} else {
  if ($null -ne $p.StealthTetherOrigCharacteristics) {
    Set-ItemProperty $key.PSPath -Name Characteristics -Value ([int]$p.StealthTetherOrigCharacteristics) -Type DWord
    Remove-ItemProperty $key.PSPath -Name StealthTetherOrigCharacteristics
  }
}
# a hidden adapter is only found with -IncludeHidden, so restart it through that lookup
try {
  Get-NetAdapter -IncludeHidden | Where-Object InterfaceGuid -eq $a.InterfaceGuid | Restart-NetAdapter -Confirm:$false
} catch { Write-Out "restart failed: $_"; exit 2 }
Start-Sleep 3
Write-Out "now Characteristics=0x$('{0:X}' -f (Get-ItemProperty $key.PSPath).Characteristics)"
Write-Out ("Get-NetAdapter lists it: " + [bool](Get-NetAdapter | Where-Object InterfaceDescription -match 'Personal Area Network'))
Write-Out ("Get-NetAdapter -IncludeHidden lists it: " + [bool](Get-NetAdapter -IncludeHidden | Where-Object InterfaceDescription -match 'Personal Area Network'))
