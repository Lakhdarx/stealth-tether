# test-hide-pan.ps1 (run as admin): hides/unhides the Bluetooth PAN adapter from Windows' network list
# (taskbar network icon + tooltip) by setting *NdisDeviceType = 1 ("endpoint device", the trick VM software uses),
# then restarts the adapter so it takes effect. Traffic still flows; only the network UI ignores it.
#   on  = hide     off = undo (removes the value)
param([ValidateSet('on', 'off')][string]$Mode = 'on', [string]$Result = "$PSScriptRoot\..\test-results\hide-pan-result.txt")
$out = New-Object System.Collections.Generic.List[string]
try {
  $a = Get-NetAdapter | Where-Object InterfaceDescription -match 'Personal Area Network' | Select-Object -First 1
  if (-not $a) { throw 'Bluetooth PAN adapter not found' }
  $cls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
  $key = Get-ChildItem $cls -ErrorAction SilentlyContinue | Where-Object { (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).NetCfgInstanceId -eq $a.InterfaceGuid } | Select-Object -First 1
  if (-not $key) { throw 'adapter class key not found' }
  if ($Mode -eq 'on') { Set-ItemProperty $key.PSPath -Name '*NdisDeviceType' -Value 1 -Type DWord }
  else { Remove-ItemProperty $key.PSPath -Name '*NdisDeviceType' -ErrorAction SilentlyContinue }
  $out.Add("$(Get-Date -f HH:mm:ss) $Mode on $($key.PSChildName) ($($a.Name))")
  Restart-NetAdapter -Name $a.Name -Confirm:$false
  $out.Add("$(Get-Date -f HH:mm:ss) adapter restarted")
  $out.Add('OK')
} catch { $out.Add("FAIL $($_.Exception.Message)") }
Set-Content $Result $out
