# test-settings-switch.ps1 (run as admin, Stealth ON): one-off test of disguising the Settings app's Bluetooth
# switch with the styler mod. Adds SystemSettings.exe to the mod's Include, appends test styles to the current
# disguise styles, restarts Settings. Then waits until test-results\settings-test-undo.flag exists (or 20 min) and
# puts everything back (Include + the original styles), restarting Settings again.
param([string]$Flag = "$PSScriptRoot\..\test-results\settings-test-undo.flag",
      [string]$Out = "$PSScriptRoot\..\test-results\settings-switch-test.txt")
$ErrorActionPreference = 'Stop'
$env:PSModulePath = "$PSHOME\Modules;$env:ProgramFiles\WindowsPowerShell\Modules"
New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
function Write-Out($m) { "$(Get-Date -Format HH:mm:ss)  $m" | Out-File $Out -Append -Encoding utf8 }
$mk = 'HKLM:\SOFTWARE\Windhawk\Engine\Mods\stealth-tether-styler'
$sk = "$mk\Settings"
function Update-Mod {
  Set-ItemProperty $mk -Name SettingsChangeTime -Value ([int]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -band 0x7FFFFFFF)) -Type DWord
  Set-ItemProperty $mk -Name Disabled -Value 1 -Type DWord; Start-Sleep 3
  Set-ItemProperty $mk -Name Disabled -Value 0 -Type DWord; Start-Sleep 2
  Get-Process SystemSettings -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}
# removes every control style whose target is about the Settings app (all test rules contain "SystemSettings_").
# Uses .NET: Remove-ItemProperty treats the [0] in "controlStyles[0].target" as a wildcard and silently matched
# nothing (rounds 1-2 left their rules behind).
function Remove-TestStyles {
  $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Windhawk\Engine\Mods\stealth-tether-styler\Settings', $true)
  $names = $k.GetValueNames()
  $idx = $names | Where-Object { $_ -match '^controlStyles\[(\d+)\]\.target$' -and "$($k.GetValue($_))" -match 'SystemSettings_' } |
    ForEach-Object { [regex]::Match($_, '\[(\d+)\]').Groups[1].Value }
  foreach ($i in $idx) { $names | Where-Object { $_.StartsWith("controlStyles[$i].") } | ForEach-Object { $k.DeleteValue($_) } }
  $k.Close()
  @($idx).Count
}
Remove-Item $Flag -ErrorAction SilentlyContinue
$origInclude = (Get-ItemProperty $mk).Include -replace '\|SystemSettings\.exe', ''
Write-Out "cleanup: removed $(Remove-TestStyles) leftover test targets"
$props = (Get-ItemProperty $sk).PSObject.Properties | Where-Object Name -match '^controlStyles\[(\d+)\]'
$n = (@($props | ForEach-Object { [int]([regex]::Match($_.Name, '^controlStyles\[(\d+)\]').Groups[1].Value) }) | Measure-Object -Maximum).Maximum + 1
Write-Out "start: Include='$origInclude', existing control styles=$n"

$sw = 'ToggleSwitch[AutomationProperties.AutomationId=SystemSettings_Device_BluetoothRadioToggle_ToggleSwitch]'
$b = { param($c) "<SolidColorBrush Color=`"$c`" />" }
# Round 1 (18:01): the rule on the ToggleSwitch itself never applied (its AutomationId is set after the mod checks
# it; rules on its template parts are checked later and work), so clicks still turned Bluetooth off. The knob stayed
# black: its Fill is animated by the switch's visual states, which beat our value.
# Round 2: block clicks on the template parts instead, and paint the knob with a thick Stroke (not animated).
$test = @(
  @{ T = $sw; S = @('IsHitTestVisible=False', 'IsTabStop=False') }
  @{ T = "$sw > Grid"; S = @('IsHitTestVisible=False') }
  @{ T = "$sw > * > Grid#SwitchAreaGrid"; S = @('IsHitTestVisible=False') }
  @{ T = "$sw > * > ContentPresenter#OnContentPresenter"; S = @('Content=Off') }
  # round 4: colors measured against a real Off switch (pixels, dark mode): track inside 0x25, outline 0x9D, knob
  # 0xCD on a 0x2A card = Windows' ControlAltFillColorSecondary / ControlStrongStrokeColorDefault / TextFillColorSecondary
  @{ T = "$sw > * > Rectangle#SwitchKnobBounds"; S = @("Fill:=$(& $b '#19000000')", "Stroke:=$(& $b '#8BFFFFFF')", 'StrokeThickness=1') }
  # round 2: Ellipse#SwitchKnobOn matched nothing; in this WinUI version the knobs are Borders.
  # round 3 (Background + BorderBrush, BorderThickness=6): knob too bright (painted twice), too big, uneven edge.
  # round 4: Background only (colors now pixel-identical), but 10.5 was too small. Round 5: 12, the real off knob
  @{ T = "$sw > * > Border#SwitchKnobOn"; S = @("Background:=$(& $b '#C5FFFFFF')", 'BorderThickness=0', 'Width=12', 'Height=12', 'CornerRadius=6') }
  @{ T = "$sw > * > Grid#SwitchKnob"; S = @('Margin=-20.8,0,0,0') }
  @{ T = 'TextBlock[AutomationProperties.AutomationId=SystemSettings_Device_DiscoverableAs_DiscoverableAsTextBlock]'; S = @('Text=Bluetooth is turned off') }
)
$added = @()
$i = $n
foreach ($t in $test) {
  New-ItemProperty $sk -Name "controlStyles[$i].target" -Value $t.T -PropertyType String -Force | Out-Null; $added += "controlStyles[$i].target"
  $j = 0
  foreach ($s in $t.S) { New-ItemProperty $sk -Name "controlStyles[$i].styles[$j]" -Value $s -PropertyType String -Force | Out-Null; $added += "controlStyles[$i].styles[$j]"; $j++ }
  $i++
}
Set-ItemProperty $mk -Name Include -Value "$origInclude|SystemSettings.exe" -Type String
Update-Mod
Write-Out "applied $($test.Count) test targets; Include now '$((Get-ItemProperty $mk).Include)'. Waiting for $Flag"

$end = (Get-Date).AddMinutes(20)
while (-not (Test-Path $Flag) -and (Get-Date) -lt $end) { Start-Sleep 2 }
Write-Out ("undo (" + $(if (Test-Path $Flag) { 'flag' } else { 'timeout' }) + ")")
Write-Out "removed $(Remove-TestStyles) test targets"
Set-ItemProperty $mk -Name Include -Value $origInclude -Type String
Update-Mod
Remove-Item $Flag -ErrorAction SilentlyContinue
Write-Out "restored: Include='$((Get-ItemProperty $mk).Include)'"
