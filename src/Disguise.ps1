# Disguise.ps1: makes the Bluetooth tile in Quick Settings look OFF while it's ON.
# Uses Windhawk + the "Windows 11 Notification Center Styler" mod (restyles the tile's Checked look).
#
# Admin is needed to install/change Windhawk mods (HKLM). So:
#   - Setup (once, elevated): installs Windhawk if missing, compiles + registers the mod,
#     copies this app to %ProgramFiles%\StealthTether (admin-only folder) and creates two scheduled tasks
#     "\StealthTether\Disguise On" / "Disguise Off" that run that protected copy elevated.
#   - Day to day (no prompt): Stealth ON/OFF just starts those tasks.

# Our own copy of the "Windows 11 Notification Center Styler" 1.8 with [has:] added (src\mod\, GPL-3.0), under
# its own id so Windhawk never replaces it. The original mod (OldModId) was used before 2026-12-04; setup removes it.
$script:ModId        = 'stealth-tether-styler'
$script:OldModId     = 'windows-11-notification-center-styler'
$script:WhDir        = "$env:ProgramFiles\Windhawk"
$script:WhModsKey    = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$script:ModId"
$script:PfDir        = "$env:ProgramFiles\StealthTether"
$script:PfScript     = "$script:PfDir\StealthTether.ps1"
$script:StylesFile   = "$script:PfDir\disguise-styles.json"
$script:TaskFolder   = '\StealthTether\'
$script:TaskOn       = 'Disguise On'
$script:TaskOff      = 'Disguise Off'
$script:TaskLock     = 'Internet Lock'     # Internet lock (see "elevated: Internet lock" below)
$script:TaskUnlock   = 'Internet Unlock'
$script:LockStateFile = "$script:PfDir\internet-lock.json"

function Test-IsAdmin {
  ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# ---------- the styles ----------
# Make the Checked (on) states look like the normal (off) state.
# Applied to the tile named "Bluetooth" and to the phone's name (the tile may show the connected device).
# The mod only accepts real XAML elements after ":=" (a bare {ThemeResource ...} is ignored; found 2026-12-03),
# so the colors are literal WinUI "off control" colors, chosen for dark or light mode when applied.
function Test-DarkMode {
  try { (Get-ItemPropertyValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'SystemUsesLightTheme') -eq 0 } catch { $true }
}

function New-DisguiseStyles([string[]]$Names, [string]$LabelText = 'Bluetooth', [bool]$Dark = (Test-DarkMode),
                            [string]$ArrowName = 'Manage Bluetooth devices') {
  # WinUI ControlFillColor Default/Secondary/Tertiary/Disabled, TextFillColor Primary/Secondary, ControlStrokeColorDefault
  $c = if ($Dark) {
    @{ Bg='#0FFFFFFF'; BgHover='#15FFFFFF'; BgPress='#08FFFFFF'; BgDis='#0BFFFFFF'; Fg='#FFFFFFFF'; FgPress='#C5FFFFFF'; Stroke='#12FFFFFF' }
  } else {
    @{ Bg='#B3FFFFFF'; BgHover='#80F9F9F9'; BgPress='#4DF9F9F9'; BgDis='#4DF9F9F9'; Fg='#E4000000'; FgPress='#9E000000'; Stroke='#0F000000' }
  }
  $b = { param($col) "<SolidColorBrush Color=`"$col`" />" }
  $stateStyles = @(
    "Background@Checked:=$(& $b $c.Bg)",
    "Background@CheckedPointerOver:=$(& $b $c.BgHover)",
    "Background@CheckedPressed:=$(& $b $c.BgPress)",
    "Background@CheckedDisabled:=$(& $b $c.BgDis)",
    "Foreground@Checked:=$(& $b $c.Fg)",
    "Foreground@CheckedPointerOver:=$(& $b $c.Fg)",
    "Foreground@CheckedPressed:=$(& $b $c.FgPress)",
    "Foreground@CheckedDisabled:=$(& $b $c.FgPress)",
    "BorderBrush@Checked:=$(& $b $c.Stroke)",
    "BorderBrush@CheckedPointerOver:=$(& $b $c.Stroke)",
    "BorderBrush@CheckedPressed:=$(& $b $c.Stroke)"
  )
  $list = @()
  foreach ($n in ($Names | Where-Object { $_ } | Select-Object -Unique)) {
    # main tile button: Checked looks like normal
    $list += [pscustomobject]@{ Target = "ControlCenter.PaginatedToggleButton#ToggleButton[AutomationProperties.Name=$n] > ContentPresenter#ContentPresenter@CommonStates"; Styles = $stateStyles }
    # main tile button: ignore clicks, so an accidental click can't cut the internet
    $list += [pscustomobject]@{ Target = "ControlCenter.PaginatedToggleButton#ToggleButton[AutomationProperties.Name=$n]"; Styles = @('IsHitTestVisible=False', 'IsTabStop=False') }
  }
  $arrow = 'ControlCenter.PaginatedToggleButton#SplitL2Button'
  # The ">" part of the Bluetooth tile, BY NAME (found 2026-12-04 with a styler probe):
  # works in any position, on any page. ">" ignores clicks too: it opens the device list ("<phone> Connected").
  if ($ArrowName) {
    $list += [pscustomobject]@{ Target = "$arrow[AutomationProperties.Name=$ArrowName] > ContentPresenter#ContentPresenter@CommonStates"; Styles = $stateStyles }
    $list += [pscustomobject]@{ Target = "$arrow[AutomationProperties.Name=$ArrowName]"; Styles = @('IsHitTestVisible=False', 'IsTabStop=False') }
  }
  # The tile SLOT that contains the Bluetooth button (our patched styler's [has:], see tools\make-patched-styler.ps1):
  # covers the label (and the ">" again, in case its name differs, e.g. another Windows language).
  # The label shows the phone name / "Connected (2)" when on, "Bluetooth" when off. Icon glyphs are
  # FontIcon > Grid > TextBlock, so none of the label paths can hit them.
  $has = (@($ArrowName, 'Microsoft.QuickAction.Bluetooth') + @($Names) | Where-Object { $_ } | Select-Object -Unique) -join '|'
  # No position-based rule (GridViewItem[N]) any more: removed 2026-12-04, because on a PC with other tiles it would
  # disguise the WRONG tile. The [has:] slot alone was verified on page 1 and page 2.
  $label = "Text=$LabelText"
  foreach ($slot in @("GridViewItem[has:$has]")) {
    $list += [pscustomobject]@{ Target = "$slot > * > $arrow > ContentPresenter#ContentPresenter@CommonStates"; Styles = $stateStyles }
    $list += [pscustomobject]@{ Target = "$slot > * > $arrow"; Styles = @('IsHitTestVisible=False', 'IsTabStop=False') }
    $list += [pscustomobject]@{ Target = "$slot > * > TextBlock#TitleText"; Styles = @($label) }
    $list += [pscustomobject]@{ Target = "$slot > * > TextBlock#StatusText"; Styles = @($label) }
    $list += [pscustomobject]@{ Target = "$slot > * > StackPanel > TextBlock"; Styles = @($label) }
    $list += [pscustomobject]@{ Target = "$slot > * > StackPanel > ContentPresenter > TextBlock"; Styles = @($label) }
  }
  return $list + @(New-SettingsDisguiseStyles -Dark $Dark)
}

# Settings app > Bluetooth & devices (main page cards, "View more devices", the Home page's Bluetooth card): made to
# look like real Bluetooth OFF, copied from the real pages (2026-12-04, tools\dump-settings-page.ps1 with Bluetooth
# off). Device names are not needed: rows are found by their Bluetooth status text. Verified live in dark mode;
# docs\TILE-DISGUISE.md has the details and how each target was found.
function New-SettingsDisguiseStyles([bool]$Dark = (Test-DarkMode), [string]$OffText = 'Bluetooth is turned off') {
  $b = { param($col) "<SolidColorBrush Color=`"$col`" />" }
  # Windows' Off switch: ControlAltFillColorSecondary / ControlStrongStrokeColorDefault / TextFillColorSecondary
  # (dark: measured pixel-identical; light: Windows' light values, NOT tested yet, see docs\TODO.md)
  $sw = if ($Dark) { @{ Fill = '#19000000'; Stroke = '#8BFFFFFF'; Knob = '#C5FFFFFF' } } else { @{ Fill = '#06000000'; Stroke = '#72000000'; Knob = '#9E000000' } }
  $list = @()
  # the Bluetooth switch and the Swift Pair switch: look Off, ignore clicks AND the keyboard (Space on the focused
  # Bluetooth switch really turned Bluetooth off before mod 1.8.2 let IsTabStop apply)
  foreach ($id in 'SystemSettings_Device_BluetoothRadioToggle_ToggleSwitch', 'SystemSettings_Device_BluetoothQuickPairToggle_ToggleSwitch') {
    $t = "ToggleSwitch[AutomationProperties.AutomationId=$id]"
    $list += [pscustomobject]@{ Target = $t; Styles = @('IsHitTestVisible=False', 'IsTabStop=False') }
    $list += [pscustomobject]@{ Target = "$t > Grid"; Styles = @('IsHitTestVisible=False') }
    $list += [pscustomobject]@{ Target = "$t > * > Grid#SwitchAreaGrid"; Styles = @('IsHitTestVisible=False') }
    $list += [pscustomobject]@{ Target = "$t > * > ContentPresenter#OnContentPresenter"; Styles = @('Content=Off') }
    $list += [pscustomobject]@{ Target = "$t > * > Rectangle#SwitchKnobBounds"; Styles = @("Fill:=$(& $b $sw.Fill)", "Stroke:=$(& $b $sw.Stroke)", 'StrokeThickness=1') }
    # the knob is a Border; its Background (not a thick BorderBrush) gives a clean circle; -20.8 = the real Off spot
    $list += [pscustomobject]@{ Target = "$t > * > Border#SwitchKnobOn"; Styles = @("Background:=$(& $b $sw.Knob)", 'BorderThickness=0', 'Width=12', 'Height=12', 'CornerRadius=6') }
    $list += [pscustomobject]@{ Target = "$t > * > Grid#SwitchKnob"; Styles = @('Margin=-20.8,0,0,0') }
  }
  # "Discoverable as <PC name>" under the Bluetooth switch
  $list += [pscustomobject]@{ Target = 'TextBlock[AutomationProperties.AutomationId=SystemSettings_Device_DiscoverableAs_DiscoverableAsTextBlock]'; Styles = @("Text=$OffText") }
  # device status lines -> "Bluetooth is turned off", only inside device rows: main page cards (DevicesHeroControlButton),
  # "View more devices" lists (WinUI ItemsRepeater; full class name needed). A device without a status (e.g. a
  # 2.4 GHz keyboard dongle, not Bluetooth) is never touched, like on the real page.
  $connected = 'Connected, using Personal Area Network', 'Connected', 'Connected voice, music', 'Connected music', 'Connected voice'
  $statuses = $connected + @('Not connected', 'Paired')
  $scopes = 'Microsoft.UI.Xaml.Controls.ItemsRepeater > *', 'Button#DevicesHeroControlButton > *'
  $list += [pscustomobject]@{ Target = (@(foreach ($s in $scopes) { foreach ($x in $statuses) { "$s > TextBlock[Text=$x]" } }) -join ', '); Styles = @("Text=$OffText") }
  # the Home page's "Bluetooth devices" card: its status text is filled in after the row appears, so it's found by its
  # place in the row instead (this row type, EntityListItemControl, wasn't found on the network/devices pages)
  $list += [pscustomobject]@{ Target = 'SystemSettings.View.EntityItem#EntityListItemControl > * > TextBlock[Grid.Column=1]'; Styles = @("Text=$OffText") }
  # green "connected" dot (a TextBlock with the glyph U+EA3B): hidden where its row has a Bluetooth status
  $dot = [string][char]0xEA3B
  $hasStatus = 'has:' + (($connected + $OffText) -join '|')
  # battery level (e.g. "40%" + battery icon) of a connected phone/headset: real Bluetooth off shows none.
  # Laptop test 3 (Windows 26200, UWPSpy): Home card row: InlineContentPresenter > StackPanel > ContentControl >
  # ContentPresenter > StackPanel > [TextBlock, TextBlock "40%", TextBlock icon]. Collapsing InlineContentPresenter
  # itself doesn't work (the row's visual states set it back), so the ContentControl inside goes; the "More options"
  # button stays, as with Bluetooth really off. Bluetooth & devices card: Button#DevicesHeroControlButton > ... >
  # ContentControl > ContentPresenter > StackPanel (the same three TextBlocks). Devices list ("View more devices"):
  # the same row type, named EntityExpandableListItem. Only rows with a Bluetooth status ([has:]).
  $list += [pscustomobject]@{ Target = (@(foreach ($n in 'EntityListItemControl', 'EntityExpandableListItem') { "SystemSettings.View.EntityItem#$n[$hasStatus] > * > ContentPresenter#InlineContentPresenter > * > ContentControl" }) -join ', '); Styles = @('Visibility=Collapsed') }
  $list += [pscustomobject]@{ Target = "Button#DevicesHeroControlButton[$hasStatus] > * > ContentControl > ContentPresenter > StackPanel"; Styles = @('Visibility=Collapsed') }
  # hovering that card's status showed "Galaxy A06 / Connected, using Personal Area Network"; with Bluetooth really
  # off the tooltip is just "Bluetooth is turned off" (laptop test 3)
  $list += [pscustomobject]@{ Target = "Button#DevicesHeroControlButton[$hasStatus] > * > Grid > ContentControl"; Styles = @("ToolTipService.ToolTip=$OffText") }
  $list += [pscustomobject]@{ Target = "Grid[$hasStatus] > TextBlock[Text=$dot], StackPanel[$hasStatus] > TextBlock[Text=$dot], Button#DevicesHeroControlButton > * > TextBlock[Text=$dot]"; Styles = @('Visibility=Collapsed') }
  # Connect buttons greyed out, as with Bluetooth really off
  $btnScopes = $scopes + 'SystemSettings.View.EntityItem#EntityListItemControl > *'
  $list += [pscustomobject]@{ Target = (@(foreach ($s in $btnScopes) { "$s > Button[has:Connect]" }) -join ', '); Styles = @('IsEnabled=False') }
  # Network & internet > Advanced network settings: real Bluetooth off removes the "Bluetooth Network Connection"
  # adapter row, so hide it. Found by its AutomationId, which holds the adapter's name (matching the description text
  # with [has:] didn't work: the row's content arrives too late), so take the PAN adapter's real name(s) on this PC
  # from the registry (driver id MS_BTHPAN: any language, and still there while Bluetooth is off).
  $netKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Network\{4D36E972-E325-11CE-BFC1-08002BE10318}'
  $pan = @('Bluetooth Network Connection') + @(Get-ChildItem $netKey -ErrorAction SilentlyContinue |
      ForEach-Object { Get-ItemProperty "$($_.PSPath)\Connection" -ErrorAction SilentlyContinue } |
      Where-Object PnPInstanceId -match 'MS_BTHPAN' | ForEach-Object Name) |
    Where-Object { $_ -and $_ -notmatch '[\[\],=>|~]' } | Select-Object -Unique   # characters with a meaning in rules
  $list += [pscustomobject]@{ Target = (@(foreach ($n in $pan) { "SystemSettings.View.SettingsExpander[AutomationProperties.AutomationId=SystemSettings_Network_Adapter_Item_$($n)_SettingsExpander]" }) -join ', '); Styles = @('Visibility=Collapsed') }
  # ... > Hardware and connection properties: one flat list of rows for all adapters (Name, Description, MAC, IP, ...
  # then two empty separator rows). With Bluetooth really off the Bluetooth adapter's rows aren't there, so hide them:
  # mod 1.8.3's [after:A~S] matches each row from the one with the adapter's name/description to its separators.
  # The rule sits on the row's inner LabeledStringControl: the rows are created empty and filled in later.
  $start = (@($pan) + 'Bluetooth Device (Personal Area Network)') -join '|'
  $list += [pscustomobject]@{ Target = "SystemSettings.View.ExpandItemsControl[AutomationProperties.AutomationId=SystemSettings_Network_Status_Properties_ItemsControl] > ItemsPresenter > StackPanel > ContentPresenter > SystemSettings.View.LabeledStringControl[after:$start~SystemSettings_Users_ConnectedLocal_ValueTextBlock]"; Styles = @('Visibility=Collapsed') }
  return $list
}

# ---------- elevated: hide the Bluetooth network from Windows' network list ----------
# *NdisDeviceType = 1 marks the PAN adapter as an "endpoint device" (the trick VM software uses), so the taskbar
# network icon/tooltip and Settings stop listing "Network 2". Traffic still flows. Takes effect after an adapter
# restart, which drops the phone link for a moment (Stealth ON reconnects right after). Tested 2026-12-03 17:54.
# Side effect: apps that ask Windows "am I online?" may say offline (Brave works fine).
function Get-PanClassKey {
  $a = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object InterfaceDescription -match 'Personal Area Network' | Select-Object -First 1
  if (-not $a) { return $null }
  $cls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
  $key = Get-ChildItem $cls -ErrorAction SilentlyContinue | Where-Object { (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).NetCfgInstanceId -eq $a.InterfaceGuid } | Select-Object -First 1
  if ($key) { [pscustomobject]@{ Adapter = $a; Key = $key.PSPath } }
}

function Set-PanHidden([bool]$Hide) {
  $p = Get-PanClassKey
  if (-not $p) { Write-Log 'Hide network: Bluetooth PAN adapter not found'; return }
  $cur = (Get-ItemProperty $p.Key -ErrorAction SilentlyContinue).'*NdisDeviceType'
  $isHidden = ("$cur" -eq '1')
  if ($isHidden -eq $Hide) { return }   # nothing to change, don't drop the link
  if ($Hide) { Set-ItemProperty $p.Key -Name '*NdisDeviceType' -Value 1 -Type DWord }
  else { Remove-ItemProperty $p.Key -Name '*NdisDeviceType' -ErrorAction SilentlyContinue }
  Restart-NetAdapter -Name $p.Adapter.Name -Confirm:$false
  Write-Log "Bluetooth network $(if ($Hide) {'hidden from'} else {'shown again in'}) the network list (adapter restarted)"
}

# ---------- elevated: Internet lock ----------
# While locked, the phone stays connected over Bluetooth but carries nothing: TCP/IP (v4 + v6) is unbound from the
# Bluetooth network adapter. Every app, browsers included, then sees a real "no internet": no address, no route, no
# DNS. Browsers show their own normal offline page (a firewall block shows "Your Internet access is blocked" in
# Chromium instead; checked in Chromium's source 2026-12-07, see docs\BROWSER-LOCK-DESIGN.md).
# The binding is a lasting setting (it survives restarts), so unlock / Stealth OFF / uninstall always undo it, and only
# what the lock itself turned off is turned back on (the file lists it).
function Set-InternetLockBinding([bool]$Lock) {
  if (-not (Test-IsAdmin)) { throw 'The Internet lock needs admin.' }
  $a = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object InterfaceDescription -match 'Personal Area Network' | Select-Object -First 1
  if (-not $a) { Write-Log 'Internet lock: Bluetooth PAN adapter not found'; return }
  if ($Lock) {
    $off = @()
    foreach ($c in 'ms_tcpip', 'ms_tcpip6') {
      $b = Get-NetAdapterBinding -Name $a.Name -ComponentID $c -ErrorAction SilentlyContinue
      if ($b -and $b.Enabled) { Disable-NetAdapterBinding -Name $a.Name -ComponentID $c -Confirm:$false; $off += $c }
    }
    # keep a list made by an earlier lock (locking twice must not forget what to turn back on)
    $old = @(); if (Test-Path $script:LockStateFile) { try { $old = @((Get-Content $script:LockStateFile -Raw | ConvertFrom-Json).Unbound) } catch { } }
    @{ Unbound = @(@($old) + $off | Where-Object { $_ } | Select-Object -Unique) } | ConvertTo-Json | Set-Content $script:LockStateFile -Encoding UTF8
    Write-Log "Internet locked (unbound: $(if ($off) { $off -join ', ' } else { 'nothing new' }))"
  } else {
    $list = @('ms_tcpip')   # IPv4 always (without it the phone internet can't work); IPv6 only if the lock turned it off
    if (Test-Path $script:LockStateFile) { try { $list = @($list) + @((Get-Content $script:LockStateFile -Raw | ConvertFrom-Json).Unbound) } catch { } }
    foreach ($c in ($list | Where-Object { $_ } | Select-Object -Unique)) {
      $b = Get-NetAdapterBinding -Name $a.Name -ComponentID $c -ErrorAction SilentlyContinue
      if ($b -and -not $b.Enabled) { Enable-NetAdapterBinding -Name $a.Name -ComponentID $c -Confirm:$false }
    }
    Remove-Item $script:LockStateFile -ErrorAction SilentlyContinue
    Write-Log 'Internet unlocked'
  }
}

# ---------- elevated: write the mod settings (runs from the scheduled task) ----------
function Set-DisguiseSettings([bool]$On, [switch]$SkipPan) {
  if (-not $SkipPan) { try { Set-PanHidden $On } catch { Write-Log "Hide network failed: $_" } }
  if (-not (Test-Path $script:WhModsKey)) { throw 'Styler mod not registered in Windhawk' }
  $sk = "$script:WhModsKey\Settings"
  if (Test-Path $sk) { Remove-Item $sk -Recurse -Force }
  New-Item $sk -Force | Out-Null
  New-ItemProperty $sk -Name 'theme' -Value '' -PropertyType String | Out-Null
  if ($On) {
    # the file holds the tile names; the styles are built now so they match the current dark/light mode
    $cfg = Get-Content $script:StylesFile -Raw | ConvertFrom-Json
    $lbl = if ($cfg.LabelText) { [string]$cfg.LabelText } else { 'Bluetooth' }   # change for non-English Windows
    $arrowName = if ($cfg.ArrowName) { [string]$cfg.ArrowName } else { 'Manage Bluetooth devices' }   # Windows' name for the ">"
    $styles = New-DisguiseStyles @($cfg.Names) $lbl -ArrowName $arrowName
    $i = 0
    foreach ($cs in $styles) {
      New-ItemProperty $sk -Name "controlStyles[$i].target" -Value $cs.Target -PropertyType String | Out-Null
      $j = 0
      foreach ($st in $cs.Styles) { New-ItemProperty $sk -Name "controlStyles[$i].styles[$j]" -Value $st -PropertyType String | Out-Null; $j++ }
      $i++
    }
  }
  # tells Windhawk/the mod that settings changed (same as the Windhawk UI does)
  Set-ItemProperty $script:WhModsKey -Name 'SettingsChangeTime' -Value ([int]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -band 0x7FFFFFFF)) -Type DWord
  # OFF = unload the mod completely. Only clearing the settings left the Bluetooth tile half-styled and unclickable
  # after quick OFF/ON/OFF switching (2026-12-03 18:09); unloading runs the mod's own full restore.
  # ON = load it (again) so it starts fresh with the new settings.
  $want = if ($On) { 0 } else { 1 }
  if ([int](Get-ItemProperty $script:WhModsKey).Disabled -ne $want) {
    Set-ItemProperty $script:WhModsKey -Name Disabled -Value $want -Type DWord
  }
  # OFF: unloading alone still left the tile half-disguised (no background, unclickable) when OFF came seconds
  # after the mod (re)loaded (2026-12-04 02:37:51 ON -> 02:37:59 OFF). Restarting ShellHost.exe (Quick Settings)
  # rebuilds every tile from scratch, so the tile is always clean. Windows starts it again by itself (sihost.exe;
  # tested 2026-12-04 02:39). Only side effect: an open Quick Settings panel closes.
  if (-not $On) {
    Start-Sleep -Seconds 2   # let Windhawk unload the mod first, so the new ShellHost starts without it
    Get-Process ShellHost -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Write-Log 'Quick Settings restarted (clean tiles)'
    # Same for an open Settings app (Bluetooth page disguise): the disguised texts replaced Settings' own live values,
    # so it is closed rather than left showing "Bluetooth is turned off". Opening it again shows the real state.
    if (Get-Process SystemSettings -ErrorAction SilentlyContinue) {
      Get-Process SystemSettings -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
      Write-Log 'Settings app closed (clean Bluetooth page)'
    }
  }
}

# ---------- not elevated: called by Stealth ON/OFF ----------
function Test-DisguiseInstalled {
  try { [bool](Get-ScheduledTask -TaskPath $script:TaskFolder -TaskName $script:TaskOn -ErrorAction Stop) } catch { $false }
}

function Set-TileDisguise([bool]$On) {
  if (-not (Test-DisguiseInstalled)) { Write-Log 'Tile disguise skipped: not set up yet (the next Stealth ON does it).'; return $false }
  $res = Start-AdminTask $(if ($On) { $script:TaskOn } else { $script:TaskOff })
  Write-Log "Tile disguise $(if ($On) {'ON'} else {'OFF'}) (task result $res)"
  return ($res -eq 0)
}

# Internet lock (not elevated): the lock tasks exist (set up by a disguise setup from 2026-12-07 on)
function Test-InternetLockReady {
  try { [bool](Get-ScheduledTask -TaskPath $script:TaskFolder -TaskName $script:TaskLock -ErrorAction Stop) } catch { $false }
}
function Set-InternetLock([bool]$Lock) {
  if (-not (Test-InternetLockReady)) { throw 'the Internet lock needs the one-time setup first: turn Stealth OFF and ON again (one Windows prompt).' }
  $res = Start-AdminTask $(if ($Lock) { $script:TaskLock } else { $script:TaskUnlock })
  Write-Log "Internet $(if ($Lock) {'lock'} else {'unlock'}) (task result $res)"
  if ($res -ne 0) { throw "the admin task failed (result $res; Open log for details)." }
}

# Starts one of our elevated scheduled tasks and waits for it to finish. Returns its result (0 = OK).
function Start-AdminTask([string]$name) {
  $t0 = (Get-Date).AddSeconds(-1)   # LastRunTime has whole seconds
  Start-ScheduledTask -TaskPath $script:TaskFolder -TaskName $name
  # wait for it to finish (registry values + possibly an adapter restart). Only trust "not running" once this run
  # has started (LastRunTime updated); on a slow PC the task can still say Ready for a moment after the start.
  for ($i = 0; $i -lt 120; $i++) {
    Wait-Ui 250
    $st = (Get-ScheduledTask -TaskPath $script:TaskFolder -TaskName $name).State
    $started = (Get-ScheduledTaskInfo -TaskPath $script:TaskFolder -TaskName $name).LastRunTime -ge $t0
    if ("$st" -ne 'Running' -and ($started -or $i -ge 12)) { break }
  }
  (Get-ScheduledTaskInfo -TaskPath $script:TaskFolder -TaskName $name).LastTaskResult
}

# ---------- elevated setup (once per PC) ----------
function Install-Windhawk {
  if (Test-Path "$script:WhDir\windhawk.exe") { Write-Log 'Windhawk already installed'; return }
  Write-Log 'Downloading Windhawk...'
  $rel = Invoke-RestMethod 'https://api.github.com/repos/ramensoftware/windhawk/releases/latest' -Headers @{ 'User-Agent' = 'StealthTether' }
  $asset = $rel.assets | Where-Object { $_.name -eq 'windhawk_setup.exe' } | Select-Object -First 1
  $dir = Join-Path $env:TEMP ('wh-setup-' + [guid]::NewGuid())
  New-Item -ItemType Directory $dir | Out-Null
  $exe = Join-Path $dir 'windhawk_setup.exe'
  Invoke-WebRequest $asset.browser_download_url -OutFile $exe -UseBasicParsing
  $sig = Get-AuthenticodeSignature $exe
  if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Maltsev') { throw "Windhawk installer signature not valid: $($sig.Status) $($sig.SignerCertificate.Subject)" }
  Write-Log "Installing Windhawk $($rel.tag_name) (silent)..."
  # Not Start-Process -Wait: that also waits for everything the installer starts, and it hung for hours once
  # (2026-12-07, after an uninstall with Windhawk). Wait for the installer itself, at most 20 minutes in all.
  $p = Start-Process $exe -ArgumentList '/S' -PassThru
  $end = (Get-Date).AddMinutes(20)
  while (-not $p.HasExited -and (Get-Date) -lt $end) { Start-Sleep 2 }
  # the silent installer can return before it's done
  while ((Get-Process windhawk_setup -ErrorAction SilentlyContinue) -and (Get-Date) -lt $end) { Start-Sleep 2 }
  for ($i = 0; $i -lt 15 -and -not (Test-Path "$script:WhDir\windhawk.exe"); $i++) { Start-Sleep 2 }
  if (Get-Process windhawk_setup -ErrorAction SilentlyContinue) { Write-Log 'Windhawk installer still running after 20 minutes' }
  Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue   # the downloaded installer
  if (-not (Test-Path "$script:WhDir\windhawk.exe")) { throw 'Windhawk install failed' }
}

# Smart App Control (SAC) judges every compiled mod DLL separately: one build can be allowed and the next blocked
# (found 2026-12-03: build _552963 loads, _655891 is blocked in ShellHost with error 4551).
# This maps the DLL the way the loader does (Code Integrity is checked, DllMain is NOT run) and says if SAC allows it.
function Test-SacAllowsDll([string]$Path) {
  if (-not ('StealthTether.SacTest' -as [type])) {
    Add-Type @'
using System; using System.Runtime.InteropServices;
namespace StealthTether { public static class SacTest {
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern IntPtr LoadLibraryEx(string p, IntPtr h, uint f);
  [DllImport("kernel32.dll")] static extern bool FreeLibrary(IntPtr h);
  public static int Check(string path) { IntPtr h = LoadLibraryEx(path, IntPtr.Zero, 0x1); if (h == IntPtr.Zero) return Marshal.GetLastWin32Error(); FreeLibrary(h); return 0; } } }
'@
  }
  $script:LastDllError = [StealthTether.SacTest]::Check($Path)   # 0 = loads; logged when it doesn't (4551 = SAC)
  return ($script:LastDllError -eq 0)
}

# SAC seems to block a never-seen file until its online reputation check comes back (a build blocked at 15:34 loaded
# fine at 15:37). So retest the same file for a while before giving up on it.
function Wait-SacAllowsDll([string]$Path, [int]$Seconds = 120) {
  $end = (Get-Date).AddSeconds($Seconds)
  do {
    if (Test-SacAllowsDll $Path) { return $true }
    Start-Sleep 10
  } while ((Get-Date) -lt $end)
  return $false
}

function Install-StylerMod {
  $ini = Get-Content "$script:WhDir\windhawk.ini" -Raw
  $engineRel = [regex]::Match($ini, 'EnginePath=(.+)').Groups[1].Value.Trim()
  $appData = [Environment]::ExpandEnvironmentVariables([regex]::Match($ini, 'AppDataPath=(.+)').Groups[1].Value.Trim())
  $compiler = "$script:WhDir\Compiler"
  $modsDir = "$appData\Engine\Mods\64"
  New-Item -ItemType Directory -Force $modsDir, "$appData\ModsSource" | Out-Null

  # The mod source is built into this app (our patched copy; no download, so setup also works offline).
  # 0) then: the registered build of this version still works (file there + Smart App Control allows it): keep it.
  $src = Get-StylerSource
  $ver = [regex]::Match($src, '//\s*@version\s+(\S+)').Groups[1].Value
  $opts = [regex]::Match($src, '//\s*@compilerOptions\s+(.+)').Groups[1].Value.Trim() -split '\s+' | Where-Object { $_ }
  [IO.File]::WriteAllText("$appData\ModsSource\$script:ModId.wh.cpp", $src)   # where Windhawk keeps mod sources

  # A build is only reused when it was made from exactly this source (SourceHash), not just the same version number:
  # during development several different 1.8.2 builds existed, and an old one lacked fixes (2026-12-04).
  $srcHash = Get-SourceHash $src
  $reg = Get-ItemProperty $script:WhModsKey -ErrorAction SilentlyContinue
  $old = $reg.LibraryFileName
  $dllName = $null
  if ($old -and $reg.Version -eq $ver -and $reg.SourceHash -eq $srcHash -and (Test-Path "$modsDir\$old") -and (Test-SacAllowsDll "$modsDir\$old")) {
    $dllName = $old
    Write-Log "Keeping mod build $old (same source, Smart App Control allows it)"
  }

  # 1) a build made earlier from this source (tools\compile-mod.ps1 writes <dll>.srchash next to it) that Smart App
  #    Control already trusts: saves the minutes a brand new build waits for its reputation check. Same file = same
  #    hash = same verdict. (Compiling again gives a different file: the linker embeds a timestamp.)
  if (-not $dllName) {
    foreach ($p in @(Get-ChildItem "$env:LOCALAPPDATA\StealthTether\prebuilt" -Filter "$($script:ModId)_$ver*.dll" -ErrorAction SilentlyContinue)) {
      $side = Get-Content "$($p.FullName).srchash" -ErrorAction SilentlyContinue
      if ("$side".Trim() -ne $srcHash) { Write-Log "Prebuilt $($p.Name) was made from another source, skipped"; continue }
      if (-not (Test-SacAllowsDll $p.FullName)) { Write-Log "Prebuilt $($p.Name) is blocked by Smart App Control (error $script:LastDllError)"; continue }
      $name = '{0}_{1}_{2}.dll' -f $script:ModId, $ver, (Get-Random -Minimum 100000 -Maximum 999999)
      Copy-Item $p.FullName "$modsDir\$name"
      # the fresh copy can be refused for a few minutes while it's being scanned (2026-12-05: a build SAC allowed
      # was "blocked" right after the copy, error 126), so give it a short while before compiling a new one (~2 min)
      if (Wait-SacAllowsDll "$modsDir\$name" 40) { $dllName = $name; Write-Log "Using prebuilt mod build $($p.Name)"; break }
      Write-Log "Copy of prebuilt $($p.Name) is refused (error $script:LastDllError)"
      Remove-Item "$modsDir\$name" -ErrorAction SilentlyContinue
    }
  }

  # 2) otherwise compile exactly like the Windhawk UI (1.7.3) does; retry if SAC blocks the new build
  for ($attempt = 1; -not $dllName -and $attempt -le 4; $attempt++) {
    $name = '{0}_{1}_{2}.dll' -f $script:ModId, $ver, (Get-Random -Minimum 100000 -Maximum 999999)
    $dll = Join-Path $modsDir $name
    $a = @('-std=c++23', '-O2', '-shared', '-DUNICODE', '-D_UNICODE',
      '-DWINVER=0x0A00', '-D_WIN32_WINNT=0x0A00', '-D_WIN32_IE=0x0A00', '-DNTDDI_VERSION=0x0A000008',
      '-D__USE_MINGW_ANSI_STDIO=0', '-DWH_MOD', "-DWH_MOD_ID=L`"$script:ModId`"", "-DWH_MOD_VERSION=L`"$ver`"",
      "$script:WhDir\$engineRel\64\windhawk.lib", '-x', 'c++', '-', '-include', 'windhawk_api.h',
      '-target', 'x86_64-w64-mingw32', '-Wl,--export-all-symbols', '-o', $dll) + $opts
    Write-Log "Compiling $script:ModId $ver (attempt $attempt)..."
    $psi = New-Object Diagnostics.ProcessStartInfo "$compiler\bin\clang++.exe"
    $psi.Arguments = ($a | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
    $psi.WorkingDirectory = $compiler
    $psi.UseShellExecute = $false; $psi.RedirectStandardInput = $true; $psi.RedirectStandardError = $true; $psi.RedirectStandardOutput = $true
    $p = [Diagnostics.Process]::Start($psi)
    $p.StandardInput.Write($src); $p.StandardInput.Close()
    $err = $p.StandardError.ReadToEndAsync(); [void]$p.StandardOutput.ReadToEndAsync()
    $p.WaitForExit()
    if ($p.ExitCode -ne 0) { throw "Mod compile failed: $($err.Result)" }
    if (Wait-SacAllowsDll $dll) { $dllName = $name }
    else { Write-Log "New build $name is blocked by Smart App Control (error $script:LastDllError), retrying"; Remove-Item $dll -ErrorAction SilentlyContinue }
  }
  if (-not $dllName) { throw 'Smart App Control blocks every build of the styler mod, so the tile disguise cannot work on this PC (Smart App Control was left ON).' }

  # runtime libs next to the mod DLL (same as the UI's copyCompilerLibs)
  foreach ($pair in @(@('libc++.dll', 'libc++.whl'), @('libunwind.dll', 'libunwind.whl'), @('windhawk-mod-shim.dll', 'windhawk-mod-shim.dll'))) {
    $from = "$compiler\x86_64-w64-mingw32\bin\$($pair[0])"; $to = "$modsDir\$($pair[1])"
    if (-not (Test-Path $to) -or (Get-Item $to).LastWriteTime -ne (Get-Item $from).LastWriteTime) {
      # one that other mods have loaded can't be replaced (Windhawk reinstalled with the user's mods kept,
      # 2026-12-08); the existing copy works, so keep it
      try { Copy-Item $from $to -Force -ErrorAction Stop }
      catch { if (Test-Path $to) { Write-Log "$($pair[1]) is in use by other mods, kept the existing copy" } else { throw } }
    }
  }

  # register, then remove our other builds (blocked or older; a file still in use is left alone)
  New-Item $script:WhModsKey -Force | Out-Null
  $vals = [ordered]@{
    LibraryFileName = $dllName; Disabled = 0; LoggingEnabled = 0; DebugLoggingEnabled = 0
    # SystemSettings.exe = the Settings app (Bluetooth & devices page disguise, since 2026-12-04)
    Include = 'ShellExperienceHost.exe|ShellHost.exe|SystemSettings.exe'; Exclude = ''; IncludeCustom = ''; ExcludeCustom = ''
    IncludeExcludeCustomOnly = 0; PatternsMatchCriticalSystemProcesses = 0; Architecture = 'x86-64'; Version = $ver
    SourceHash = $srcHash
  }
  foreach ($k in $vals.Keys) {
    $v = $vals[$k]
    if ($v -is [int]) { Set-ItemProperty $script:WhModsKey -Name $k -Value $v -Type DWord } else { Set-ItemProperty $script:WhModsKey -Name $k -Value $v -Type String }
  }
  # always make Windhawk reload the mod: if ShellHost tried an earlier load while SAC still blocked the file,
  # it doesn't retry on its own
  & {
    Set-ItemProperty $script:WhModsKey -Name Disabled -Value 1 -Type DWord; Start-Sleep 4
    Set-ItemProperty $script:WhModsKey -Name Disabled -Value 0 -Type DWord
  }
  Get-ChildItem $modsDir -Filter "$($script:ModId)_*.dll" | Where-Object Name -ne $dllName | ForEach-Object { Remove-Item $_.FullName -ErrorAction SilentlyContinue }
  Write-Log "Styler mod registered: $dllName"
  Remove-OldStylerMod
}

# The original styler mod that Stealth Tether used before 2026-12-04 (replaced by our own copy). Only removed when
# its settings are empty or ours (every target is about the Bluetooth tile), so a user's own styling is never lost.
function Remove-OldStylerMod {
  $k = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$script:OldModId"
  if (-not (Test-Path $k)) { return }
  $targets = @((Get-ItemProperty "$k\Settings" -ErrorAction SilentlyContinue).PSObject.Properties |
    Where-Object { $_.Name -like 'controlStyles*target' } | ForEach-Object { [string]$_.Value })
  $phones = @()
  try { $phones = @((Get-Content $script:StylesFile -Raw | ConvertFrom-Json).Names | Where-Object { $_ }) } catch { }
  $foreign = @($targets | Where-Object { $t = $_
    -not ($t -match 'Bluetooth|GridViewItem\[\d+\]|SplitL2Button' -or ($phones | Where-Object { $t.Contains($_) })) })
  if ($foreign.Count -gt 0) { Write-Log "Old styler mod has other styles; left installed ($($foreign.Count) targets)"; return }
  $lib = (Get-ItemProperty $k).LibraryFileName
  Set-ItemProperty $k -Name Disabled -Value 1 -Type DWord; Start-Sleep 3
  Remove-Item $k -Recurse -Force -ErrorAction SilentlyContinue
  Remove-ModDlls $script:OldModId
  Remove-Item "$env:ProgramData\Windhawk\ModsSource\$script:OldModId.wh.cpp" -ErrorAction SilentlyContinue
  Write-Log "Old styler mod removed ($lib)"
}

# The patched styler source: built into dist\StealthTether.ps1 by build.ps1 ($script:StylerSourceGz, gzip+base64);
# when running from src\ (dev), read from src\mod\.
# SHA-256 of the mod source with line endings normalised (the embedded copy and the .cpp file may differ in CRLF/LF)
function Get-SourceHash([string]$Source) {
  $sha = [Security.Cryptography.SHA256]::Create()
  try { -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Source -replace "`r`n", "`n"))) | ForEach-Object { $_.ToString('x2') }) }
  finally { $sha.Dispose() }
}

function Get-StylerSource {
  if ($script:StylerSourceGz) {
    $ms = New-Object IO.MemoryStream (, [Convert]::FromBase64String($script:StylerSourceGz))
    $gz = New-Object IO.Compression.GZipStream $ms, ([IO.Compression.CompressionMode]::Decompress)
    $sr = New-Object IO.StreamReader $gz, ([Text.Encoding]::UTF8)
    try { return $sr.ReadToEnd() } finally { $sr.Dispose() }
  }
  $f = Join-Path $PSScriptRoot 'mod\stealth-tether-styler.wh.cpp'
  if (Test-Path $f) { return [IO.File]::ReadAllText($f) }
  throw 'Styler mod source missing from this build.'
}

function Register-DisguiseTasks {
  $user = [Security.Principal.WindowsIdentity]::GetCurrent()
  $sid = $user.User.Value
  $svc = New-Object -ComObject Schedule.Service
  $svc.Connect()
  $root = $svc.GetFolder('\')
  try { $folder = $svc.GetFolder($script:TaskFolder.TrimEnd('\')) } catch { $folder = $root.CreateFolder($script:TaskFolder.Trim('\')) }
  $ps = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
  foreach ($t in @(@($script:TaskOn, 'disguise-apply-on'), @($script:TaskOff, 'disguise-apply-off'),
                   @($script:TaskLock, 'lock-apply-on'), @($script:TaskUnlock, 'lock-apply-off'))) {
    $def = $svc.NewTask(0)
    $def.RegistrationInfo.Description = $(if ($t[1] -like 'lock-*') { 'Stealth Tether: Internet lock (phone internet paused / back).' }
                                          else { 'Stealth Tether: switches the Bluetooth tile disguise (Windhawk styler settings).' })
    $def.Principal.UserId = $sid
    $def.Principal.LogonType = 3        # interactive token
    $def.Principal.RunLevel = 1         # highest
    $def.Settings.Enabled = $true
    $def.Settings.AllowDemandStart = $true
    $def.Settings.DisallowStartIfOnBatteries = $false
    $def.Settings.StopIfGoingOnBatteries = $false
    $def.Settings.ExecutionTimeLimit = 'PT2M'
    $act = $def.Actions.Create(0)
    $act.Path = "$env:WINDIR\System32\conhost.exe"
    $act.Arguments = "--headless `"$ps`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script:PfScript`" $($t[1])"
    # admins + SYSTEM full control; this user may read and run (not change) the task
    $sddl = "D:(A;;FA;;;BA)(A;;FA;;;SY)(A;;GRGX;;;$sid)"
    [void]$folder.RegisterTaskDefinition($t[0], $def, 6, $null, $null, 3, $sddl)
  }
  Write-Log "Scheduled tasks created in $script:TaskFolder"
}

# Entry for the elevated setup. $SourceScript = the StealthTether.ps1 to protect-copy.
function Install-Disguise([string]$SourceScript, [string[]]$PhoneNames) {
  if (-not (Test-IsAdmin)) { throw 'Setup needs admin.' }
  Install-Windhawk
  Install-StylerMod
  New-Item -ItemType Directory -Force $script:PfDir | Out-Null
  Copy-Item $SourceScript $script:PfScript -Force
  @{ Names = @(@('Bluetooth') + $PhoneNames | Where-Object { $_ } | Select-Object -Unique); LabelText = 'Bluetooth' } | ConvertTo-Json -Depth 5 | Set-Content $script:StylesFile -Encoding UTF8
  Register-DisguiseTasks
  Set-DisguiseSettings $false -SkipPan   # leave the network hiding as it is (no needless link drop)
  Write-Log 'Tile disguise set up.'
}

# Admin. Asks Windows to delete a file that's in use at the next restart. $true if that worked.
function Remove-AtRestart([string]$Path) {
  if (-not ('StealthTether.DelayDelete' -as [type])) {
    Add-Type -Namespace StealthTether -Name DelayDelete -MemberDefinition @"
[System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, SetLastError = true)]
public static extern bool MoveFileEx(string existing, string newName, int flags);
"@
  }
  # [NullString]::Value, not $null: PowerShell passes $null to a string parameter as "", which MoveFileEx rejects
  [StealthTether.DelayDelete]::MoveFileEx($Path, [NullString]::Value, 4)   # 4 = MOVEFILE_DELAY_UNTIL_REBOOT
}

# Deletes a mod's compiled DLLs. One still loaded in a shell process (Quick Settings, Start / notifications,
# Settings) is freed by restarting those processes, which Windows starts again by itself; if it still can't be
# deleted, Windows deletes it at the next restart instead.
function Remove-ModDlls([string]$Id) {
  $dir = "$env:ProgramData\Windhawk\Engine\Mods\64"
  $get = { @(Get-ChildItem $dir -Filter "$($Id)_*.dll" -ErrorAction SilentlyContinue) }
  foreach ($f in & $get) { Remove-Item $f.FullName -Force -ErrorAction SilentlyContinue }
  if ((& $get).Count -eq 0) { return }
  Get-Process ShellHost, ShellExperienceHost, SystemSettings -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
  foreach ($f in & $get) { Remove-Item $f.FullName -Force -ErrorAction SilentlyContinue }
  $left = & $get
  if ($left.Count -eq 0) { Write-Log 'Mod file removed (after restarting Quick Settings)'; return }
  foreach ($f in $left) {
    if (Remove-AtRestart $f.FullName) { Write-Log "Mod file in use, deleted at the next restart: $($f.Name)" }
    else { Write-Log "Mod file in use and could not be removed: $($f.Name)" }
  }
}

function Uninstall-Disguise {
  if (-not (Test-IsAdmin)) { throw 'Removing the disguise needs admin.' }
  try { Set-InternetLockBinding $false } catch { Write-Log "Internet unlock failed: $_" }   # before the file list goes
  try { Set-PanHidden $false } catch { Write-Log "Unhide network failed: $_" }
  try {
    $svc = New-Object -ComObject Schedule.Service; $svc.Connect()
    $f = $svc.GetFolder($script:TaskFolder.TrimEnd('\'))
    foreach ($n in @($script:TaskOn, $script:TaskOff, $script:TaskLock, $script:TaskUnlock)) { try { $f.DeleteTask($n, 0) } catch { } }
    $svc.GetFolder('\').DeleteFolder($script:TaskFolder.Trim('\'), 0)
  } catch { }
  # Disable the mod first so Windhawk unloads it (removing the key alone left the DLL loaded in
  # ShellExperienceHost.exe, so it couldn't be deleted; uninstall test 2026-12-07).
  if (Test-Path $script:WhModsKey) {
    Set-ItemProperty $script:WhModsKey -Name Disabled -Value 1 -Type DWord -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 3
  }
  Remove-Item $script:WhModsKey -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item "$env:ProgramData\Windhawk\ModsSource\$script:ModId.wh.cpp" -ErrorAction SilentlyContinue
  Remove-ModDlls $script:ModId
  try { Remove-OldStylerMod } catch { Write-Log "Old styler mod removal failed: $_" }
  Remove-Item $script:PfDir -Recurse -Force -ErrorAction SilentlyContinue
  Write-Log 'Tile disguise removed.'
}

# Other Windhawk mods the user may have (anything but ours). Readable without admin.
function Get-OtherWindhawkMods {
  @(Get-ChildItem 'HKLM:\SOFTWARE\Windhawk\Engine\Mods' -ErrorAction SilentlyContinue | ForEach-Object PSChildName | Where-Object { $_ -ne $script:ModId -and $_ -ne $script:OldModId })
}

# Admin. Runs Windhawk's own uninstaller silently and waits for it. If Windhawk had no other mods, its leftover
# data (mod sources/builds, settings) is deleted too; otherwise that data is kept.
function Uninstall-Windhawk {
  if (-not (Test-IsAdmin)) { throw 'Removing Windhawk needs admin.' }
  $un = "$script:WhDir\uninstall.exe"
  if (-not (Test-Path "$script:WhDir\windhawk.exe") -and -not (Test-Path $un)) { Write-Log 'Windhawk is not installed.'; return }
  $others = Get-OtherWindhawkMods
  Write-Log 'Uninstalling Windhawk...'
  # Stop it first: once (2026-12-08) its uninstaller removed everything else but left the service running, so
  # windhawk.exe couldn't be deleted (and the uninstall waited 3 minutes, then failed).
  $stopWh = {
    # a service already marked for deletion throws "Cannot open Windhawk service" even with SilentlyContinue
    try { Stop-Service windhawk -Force -ErrorAction Stop } catch { }
    try { Get-Process windhawk -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction Stop } catch { }
  }
  & $stopWh
  if (Test-Path $un) {
    $p = Start-Process $un -ArgumentList '/S' -PassThru
    # the NSIS uninstaller copies itself to a temp file and returns early: wait until Windhawk is really gone
    for ($i = 0; $i -lt 90 -and (Test-Path "$script:WhDir\windhawk.exe"); $i++) {
      Start-Sleep 2
      if ($i % 5 -eq 4) { & $stopWh }   # in case it was started again meanwhile
    }
  }
  # whatever the uninstaller left (or no uninstaller at all, after a half-finished uninstall): remove it ourselves
  if (Test-Path "$script:WhDir\windhawk.exe") {
    & $stopWh
    try { & sc.exe delete windhawk | Out-Null } catch { }
    Start-Sleep 1
    Remove-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Windhawk' -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Windhawk.lnk" -Force -ErrorAction SilentlyContinue
  }
  if (Test-Path $script:WhDir) {
    Remove-Item $script:WhDir -Recurse -Force -ErrorAction SilentlyContinue
    # Windhawk's engine DLL (even after its own uninstaller) stays loaded in running programs until they close:
    # Windows deletes it, then the emptied folders, at the next restart
    $left = @(Get-ChildItem $script:WhDir -Recurse -File -Force -ErrorAction SilentlyContinue)
    if ($left.Count) {
      $queued = @($left | Where-Object { Remove-AtRestart $_.FullName }).Count
      $dirs = @(Get-ChildItem $script:WhDir -Recurse -Directory -Force -ErrorAction SilentlyContinue | Sort-Object { $_.FullName.Length } -Descending)
      foreach ($d in $dirs) { [void](Remove-AtRestart $d.FullName) }
      [void](Remove-AtRestart $script:WhDir)
      Write-Log "Windhawk removed; $($left.Count) file(s) still in use, $queued of them deleted at the next restart"
    }
  }
  if (Test-Path "$script:WhDir\windhawk.exe") { throw 'Windhawk could not be removed (windhawk.exe is still in use).' }
  if ($others.Count -eq 0) {
    Remove-Item "$env:ProgramData\Windhawk" -Recurse -Force -ErrorAction SilentlyContinue
    $keys = @('HKLM:\SOFTWARE\Windhawk', 'HKLM:\SOFTWARE\WOW6432Node\Windhawk')
    foreach ($k in $keys) { Remove-Item $k -Recurse -Force -ErrorAction SilentlyContinue }
    # First-run test 2026-12-15: HKLM\SOFTWARE\Windhawk (with our mod's ModsWritable key) was still there after the
    # uninstall. Admins may delete it, so most likely the engine, still loaded in running programs until the next
    # restart, wrote it again. Test 2 showed it can come back later than a few seconds, so a one-time task always
    # deletes them again at the next startup (unless Windhawk was installed again), then deletes itself.
    Register-WindhawkKeysCleanup $keys
  }
  Write-Log 'Windhawk uninstalled.'
}

# Admin. One-time startup task (SYSTEM): deletes Windhawk's registry keys unless Windhawk was installed again
# meanwhile, then removes itself. Outside our \StealthTether\ task folder, which the uninstall deletes.
function Register-WindhawkKeysCleanup([string[]]$Keys) {
  $name = 'StealthTether-WindhawkCleanup'
  $list = ($Keys | ForEach-Object { "'$_'" }) -join ','
  $cmd = "if (-not (Test-Path '$script:WhDir\windhawk.exe')) { foreach (`$k in @($list)) { Remove-Item `$k -Recurse -Force -ErrorAction SilentlyContinue } }; " +
         "Unregister-ScheduledTask -TaskName '$name' -Confirm:`$false"
  $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
  try {
    $act = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -NonInteractive -EncodedCommand $enc"
    Register-ScheduledTask -TaskName $name -TaskPath '\' -Action $act -Trigger (New-ScheduledTaskTrigger -AtStartup) `
      -Principal (New-ScheduledTaskPrincipal -UserId 'SYSTEM' -RunLevel Highest) -Force `
      -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)) | Out-Null
    # (laptop test 3: without -Settings the default "only on AC power" skipped the startup run on battery)
    Write-Log "Windhawk's registry keys get deleted again at the next restart (its engine may still write them until then)"
  } catch { Write-Log "Couldn't schedule the Windhawk registry cleanup: $($_.Exception.Message)" }
}
