# App.ps1: config, Stealth ON/OFF logic, install/uninstall and the tray icon.
# Needs: C# types (Load-Core / embedded) + Core.ps1 loaded first.
# $Action and $Version come from the entry script.

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:AppName    = 'StealthTether'
$script:DataDir    = Join-Path $env:APPDATA 'StealthTether'
$script:ConfigPath = Join-Path $script:DataDir 'config.json'
$script:LogPath    = Join-Path $script:DataDir 'log.txt'
$script:InstallDir = Join-Path $env:LOCALAPPDATA 'StealthTether'
$script:InstalledScript = Join-Path $script:InstallDir 'StealthTether.ps1'
$script:DefaultLockShortcut = 'Ctrl+Alt+Shift+L'
New-Item -ItemType Directory -Force $script:DataDir | Out-Null

# ---------------- logging ----------------
function Write-Log([string]$Msg) {
  try {
    if ((Test-Path $script:LogPath) -and (Get-Item $script:LogPath).Length -gt 1MB) {
      Move-Item $script:LogPath "$script:LogPath.old" -Force
    }
    Add-Content -Path $script:LogPath -Value ('{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $Msg) -Encoding UTF8
  } catch { }
}

# ---------------- config ----------------
function Get-Config {
  $cfg = [ordered]@{
    PhoneName     = $null
    PhoneAddress  = $null
    StealthOn     = $false
    AutoReconnect = $true
    SilentMode    = $false   # while Stealth is ON: no tray icon, no popups (Ctrl+Alt+Shift+S shows the icon)
    SilentTipShown = $false  # the one-time "how to get the icon back" message was shown
    InternetLock  = $false   # while Stealth is ON: the phone internet is locked (paused) until the shortcut unlocks it
    LockShortcut  = $script:DefaultLockShortcut   # Internet lock on/off (changeable in the tray menu)
    CheckUpdates  = $true    # look for a new release once a day (Update.ps1); never installs by itself
    LastUpdateCheck = $null  # time of the last successful check (round-trip format)
    UpdateNotified = $null   # version the "update available" popup was shown for (shown once per version)
    UpdatedFrom   = $null    # set by an update, cleared by the next start ("Updated to ..." + disguise question)
    Saved         = $null    # state before Stealth ON, restored by Stealth OFF
  }
  if (Test-Path $script:ConfigPath) {
    try {
      $j = Get-Content $script:ConfigPath -Raw | ConvertFrom-Json
      foreach ($p in $j.PSObject.Properties) { $cfg[$p.Name] = $p.Value }
    } catch { Write-Log "Config unreadable, using defaults: $_" }
  }
  [pscustomobject]$cfg
}

function Save-Config($cfg) {
  # write a temp file, then swap it in: a crash or power cut mid-write can't leave a broken config.json
  # (that would lose the saved state Stealth OFF needs to put Wi-Fi / Bluetooth back)
  $tmp = "$script:ConfigPath.tmp"
  $cfg | ConvertTo-Json -Depth 5 | Set-Content -Path $tmp -Encoding UTF8
  Move-Item $tmp $script:ConfigPath -Force
}

# ---------------- phone selection ----------------
# Returns @{Name; Address} of the configured phone, asking the user if needed.
function Resolve-Phone([switch]$ForcePick, [switch]$NoUi) {
  $cfg = Get-Config
  $phones = @(Get-NapPhones)
  if (-not $ForcePick -and $cfg.PhoneAddress) {
    $p = $phones | Where-Object { $_.Address -eq $cfg.PhoneAddress } | Select-Object -First 1
    if ($p) {
      if ($p.Name -ne $cfg.PhoneName) { $cfg.PhoneName = $p.Name; Save-Config $cfg }   # phone was renamed
      return $p
    }
    Write-Log "Saved phone $($cfg.PhoneAddress) is no longer paired."
  }
  if ($phones.Count -eq 0) {
    if (-not $NoUi) {
      [System.Windows.Forms.MessageBox]::Show(
        "No paired phone that can share internet was found.`n`n1. Turn on Bluetooth tethering on your phone`n2. Pair the phone with this PC (the Bluetooth settings will open now)`n3. Then choose 'Choose phone...' in the Stealth Tether menu.",
        'Stealth Tether', 'OK', 'Information') | Out-Null
      Start-Process 'ms-settings:bluetooth'
    }
    return $null
  }
  if ($phones.Count -eq 1 -and -not $ForcePick) { $pick = $phones[0] }
  elseif ($NoUi) { return $null }
  else { $pick = Show-PhonePicker $phones }
  if ($pick) {
    $cfg.PhoneName = $pick.Name; $cfg.PhoneAddress = $pick.Address; Save-Config $cfg
    Write-Log "Phone set to $($pick.Name) [$($pick.Address)]"
  }
  return $pick
}

function Show-PhonePicker($phones) {
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'Stealth Tether: choose your phone'; $f.Width = 380; $f.Height = 260
  $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.TopMost = $true
  $lbl = New-Object System.Windows.Forms.Label
  $lbl.Text = 'Paired devices that can share internet:'; $lbl.Left = 12; $lbl.Top = 10; $lbl.Width = 340
  $lb = New-Object System.Windows.Forms.ListBox
  $lb.Left = 12; $lb.Top = 34; $lb.Width = 340; $lb.Height = 130
  foreach ($p in $phones) { [void]$lb.Items.Add("$($p.Name)   [$($p.Address)]") }
  $lb.SelectedIndex = 0
  $ok = New-Object System.Windows.Forms.Button
  $ok.Text = 'Use this phone'; $ok.Left = 152; $ok.Top = 176; $ok.Width = 110; $ok.DialogResult = 'OK'
  $cancel = New-Object System.Windows.Forms.Button
  $cancel.Text = 'Cancel'; $cancel.Left = 270; $cancel.Top = 176; $cancel.Width = 82; $cancel.DialogResult = 'Cancel'
  $f.Controls.AddRange(@($lbl, $lb, $ok, $cancel)); $f.AcceptButton = $ok; $f.CancelButton = $cancel
  if ($f.ShowDialog() -eq 'OK' -and $lb.SelectedIndex -ge 0) { return $phones[$lb.SelectedIndex] }
  return $null
}

# Exit while Stealth is ON: Exit turns Stealth OFF first, so ask (a misclick would cut the internet and show the
# real state). Plainly named buttons; a MessageBox only has Yes/No. Returns $true = turn off and exit.
function Show-ExitConfirm {
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'Stealth Tether'; $f.Width = 420; $f.Height = 190
  $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
  $f.TopMost = $true; $f.ShowInTaskbar = $false
  $lbl = New-Object System.Windows.Forms.Label
  $lbl.Left = 14; $lbl.Top = 12; $lbl.Width = 380; $lbl.Height = 80
  $lbl.Text = "Stealth is ON.`n`nExit turns Stealth OFF first: the phone internet stops and Bluetooth, Wi-Fi and the rest go back to how they were. Then Stealth Tether closes."
  $ok = New-Object System.Windows.Forms.Button
  $ok.Text = 'Turn off and exit'; $ok.Left = 154; $ok.Top = 105; $ok.Width = 130; $ok.Height = 30; $ok.DialogResult = 'OK'
  $cancel = New-Object System.Windows.Forms.Button
  $cancel.Text = 'Cancel'; $cancel.Left = 292; $cancel.Top = 105; $cancel.Width = 100; $cancel.Height = 30; $cancel.DialogResult = 'Cancel'
  $f.Controls.AddRange(@($lbl, $ok, $cancel)); $f.AcceptButton = $cancel; $f.CancelButton = $cancel
  $f.ShowDialog() -eq 'OK'
}

# Internet lock: pick a new shortcut. Returns the "Ctrl+Alt+Shift+L" text, or $null if cancelled.
function Show-ShortcutPicker([string]$Current) {
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'Stealth Tether: Internet lock shortcut'; $f.Width = 420; $f.Height = 228
  $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
  $f.TopMost = $true; $f.ShowInTaskbar = $false; $f.KeyPreview = $true
  $lbl = New-Object System.Windows.Forms.Label
  $lbl.Left = 14; $lbl.Top = 12; $lbl.Width = 380; $lbl.Height = 50
  $lbl.Text = "Press the new shortcut: at least two of Ctrl, Alt and Shift, plus a letter, number or F-key.`nIt locks and unlocks the internet while Stealth is ON."
  $box = New-Object System.Windows.Forms.TextBox
  $box.Left = 14; $box.Top = 68; $box.Width = 376; $box.ReadOnly = $true; $box.Text = $Current; $box.TabStop = $false
  $box.Font = New-Object System.Drawing.Font('Segoe UI', 12)
  $hint = New-Object System.Windows.Forms.Label
  $hint.Left = 14; $hint.Top = 104; $hint.Width = 380; $hint.Height = 32; $hint.ForeColor = [System.Drawing.Color]::DimGray
  $ok = New-Object System.Windows.Forms.Button
  $ok.Text = 'Save'; $ok.Left = 196; $ok.Top = 142; $ok.Width = 96; $ok.Height = 30; $ok.DialogResult = 'OK'
  $cancel = New-Object System.Windows.Forms.Button
  $cancel.Text = 'Cancel'; $cancel.Left = 298; $cancel.Top = 142; $cancel.Width = 92; $cancel.Height = 30; $cancel.DialogResult = 'Cancel'
  $def = New-Object System.Windows.Forms.Button
  $def.Text = 'Default'; $def.Left = 14; $def.Top = 142; $def.Width = 92; $def.Height = 30
  $def.add_Click({ $box.Text = $script:DefaultLockShortcut; $hint.Text = '' })
  $f.add_KeyDown({ param($s, $e)
    $e.SuppressKeyPress = $true; $e.Handled = $true
    if ($e.KeyCode -eq 'Escape' -and -not $e.Modifiers) { $f.DialogResult = 'Cancel'; return }
    $t = [StealthTether.TrayHotkey]::FormatShortcut($e.KeyData)
    if (-not $t) { return }   # only modifiers held so far
    $n = @('Control', 'Alt', 'Shift' | Where-Object { ($e.Modifiers -band [System.Windows.Forms.Keys]$_) -ne 0 }).Count
    if ($n -lt 2) { $hint.Text = "$t is too easy to press by accident: use at least two of Ctrl, Alt, Shift."; return }
    $box.Text = $t; $hint.Text = '' })
  $f.Controls.AddRange(@($lbl, $box, $hint, $ok, $cancel, $def)); $f.CancelButton = $cancel
  $ok.TabStop = $false; $cancel.TabStop = $false; $def.TabStop = $false   # keys go to the shortcut box, not to buttons
  if ($f.ShowDialog() -eq 'OK' -and $box.Text) { return $box.Text }
  $null
}

# ---------------- Bluetooth icon near the clock ----------------
# HKCU\Control Panel\Bluetooth "Notification Area Icon" (1 = show, 0 = hide).
function Get-BtTrayIcon {
  $v = (Get-ItemProperty 'HKCU:\Control Panel\Bluetooth' -Name 'Notification Area Icon' -ErrorAction SilentlyContinue).'Notification Area Icon'
  if ($null -eq $v) { return $true } else { return [bool]$v }
}
function Set-BtTrayIcon([bool]$Show) {
  if (-not (Test-Path 'HKCU:\Control Panel\Bluetooth')) { New-Item 'HKCU:\Control Panel\Bluetooth' -Force | Out-Null }
  Set-ItemProperty 'HKCU:\Control Panel\Bluetooth' -Name 'Notification Area Icon' -Value ([int]$Show) -Type DWord
}

# ---------------- tile disguise ----------------
# Implemented in Disguise.ps1 (Set-TileDisguise, Install-Disguise, ...). See docs/TILE-DISGUISE.md.

# Runs the one-time disguise setup elevated (one Windows "allow changes" prompt).
function Start-DisguiseSetup([switch]$Remove, [switch]$AlsoWindhawk) {
  $src = if (Test-Path $script:InstalledScript) { $script:InstalledScript } else { $script:EntryScript }
  $act = if ($Remove -and $AlsoWindhawk) { 'remove-disguise-all' } elseif ($Remove) { 'remove-disguise' } else { 'setup-disguise' }
  $since = Get-Date
  # hidden: no big blue admin console during the setup (test 2026-12-15); its progress is in the popup and the log
  try { $p = Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -PassThru -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$src`" $act" }
  catch { throw 'the Windows prompt was declined (No) or closed. Nothing was changed.' }
  if ($p.ExitCode -eq 0) { return $true }
  # the elevated run logs its error; show that instead of "see log"
  $why = Get-Content $script:LogPath -Tail 30 -ErrorAction SilentlyContinue |
    Where-Object { $_ -match 'Disguise setup failed: (.+)$' -and [datetime]($_.Substring(0, 19)) -ge $since.AddSeconds(-1) } |
    Select-Object -Last 1
  if ($why -match 'Disguise setup failed: (.+)$') { throw $Matches[1] }
  throw 'it failed for an unknown reason (Open log for details).'
}

# ---------------- Stealth ON / OFF ----------------
# Status popup (tray only; from the command line $script:Popup is $null and this does nothing).
#   Show-Step 'text'          = working on it (moving bar, stays up)
#   Show-Step 'text' -Done    = finished (hides after 5 s)    -Fail = problem (red text, hides after 10 s)
$script:Popup = $null
$script:Silent = $false   # Silent mode active right now (Stealth ON + Silent mode ticked): no popups at all
function Show-Step([string]$Text, [switch]$Done, [switch]$Fail) {
  if (-not $script:Popup -or $script:Silent) { return }
  $ms = if ($Fail) { 10000 } elseif ($Done) { 5000 } else { 0 }
  $script:Popup.ShowStatus($Text, -not ($Done -or $Fail), $ms, [bool]$Fail)
  if ($script:UiPump) { & $script:UiPump }
}

function Enable-Stealth([switch]$NoUi) {
  $phone = Resolve-Phone -NoUi:$NoUi
  if (-not $phone) { throw 'No phone selected.' }
  # The disguise and the network hiding need a one-time admin setup (Windhawk + our mod, the protected copy, two
  # scheduled tasks; one Windows prompt). It happens here, on the first Stealth ON, not as a separate menu step
  # (until 2026-12-06 it was "Set up tile disguise..."). Also redone if an update changed the disguise and its prompt
  # was declined then.
  $st = Get-DisguiseState
  if ($st -ne 'current') {
    Write-Log "Disguise setup needed before Stealth ON ($st)"
    Show-Step $(if ($st -eq 'none') { 'First Stealth ON, one-time setup: click Yes on the Windows prompt. It takes up to 6 minutes (an open Settings window gets closed); please wait.' }
                else { 'Updating the disguise first: click Yes on the Windows prompt. It takes up to 6 minutes (an open Settings window gets closed); please wait.' })
    try { [void](Start-DisguiseSetup) }
    catch {
      Write-Log "Disguise setup before Stealth ON failed: $($_.Exception.Message)"
      # nothing changed yet; without the setup Windows wouldn't look offline, so don't go on
      if ($st -eq 'none') { throw "Stealth needs a one-time setup first, but $($_.Exception.Message) Turn Stealth ON again to retry." }
      # 'old': the disguise set up before still works; go on with it
    }
  }
  # a lock left over (e.g. the app was closed while locked): start from a working connection
  if (Test-PanUnbound) {
    try { Set-InternetLock $false } catch { Write-Log "Internet unlock before Stealth ON failed: $($_.Exception.Message)" }
  }
  $cfg = Get-Config
  if (-not $cfg.StealthOn -or -not $cfg.Saved) {
    $cfg.Saved = [pscustomobject]@{
      WiFi       = Get-RadioState WiFi
      Bluetooth  = Get-RadioState Bluetooth
      PanWasUp   = [bool](Get-PanStatus).Up
      BtTrayIcon = Get-BtTrayIcon
    }
    Write-Log ("Saved state: " + ($cfg.Saved | ConvertTo-Json -Compress))
  }
  $cfg.StealthOn = $true
  Save-Config $cfg   # saved before changing anything, so Stealth OFF can always restore

  Write-Log "Stealth ON with $($phone.Name)"
  Show-Step 'Turning Stealth ON... please wait, this takes up to a minute.'
  # Airplane mode is not touched (since 2026-12-05): with the Bluetooth network hidden, Windows already looks offline
  if ((Get-RadioState Bluetooth) -ne 'On') { Show-Step 'Switching on Bluetooth...'; Set-RadioState Bluetooth $true; Write-Log 'Bluetooth ON'; Wait-Ui 3000 }
  if (Get-BtTrayIcon) { Set-BtTrayIcon $false; Write-Log 'Bluetooth tray icon hidden' }
  Show-Step 'Disguising Quick Settings and hiding the Bluetooth network... internet pauses for a moment.'
  [void](Set-TileDisguise $true)

  Show-Step "Connecting to $($phone.Name)..."
  $r = $null; $err = $null
  # Right after Bluetooth turns on, the phone isn't ready for ~20 s: its menu offers only "Direct connection", no
  # "Access point" (log 2026-12-04 02:59 and 11:08: 3 tries x 3 s gave up, auto-reconnect connected 15 s later).
  # So keep trying for up to 45 s before calling it a failure.
  $deadline = (Get-Date).AddSeconds(45); $i = 0
  while (-not $r) {
    $i++
    try { $r = Connect-PhonePan $phone.Name }
    catch {
      $err = $_.Exception.Message; Write-Log "Connect attempt $i failed: $err"
      if ((Get-Date) -ge $deadline) { break }
      # no seconds countdown: one try can take up to ~30 s (the phone gets 25 s to answer), so it would be wrong
      Show-Step "Waiting for $($phone.Name) to get ready... (try $($i + 1))"
      Wait-Ui 3000
    }
  }
  # Internet lock ticked: lock now (the shortcut unlocks). The lock doesn't need the phone link, so it's applied even
  # when the phone can't be reached yet: auto-reconnect must not bring the internet back unlocked later.
  $lockIfWanted = {
    if ((Get-Config).InternetLock) {
      Show-Step 'Locking the internet...'
      try { Set-InternetLock $true }
      catch { throw "Stealth is ON, but the Internet lock didn't switch on: $($_.Exception.Message)" }
    }
  }
  if (-not $r) {
    & $lockIfWanted
    # both "No 'Access point' option" and "didn't come up within 25 s" mean the phone isn't sharing internet over
    # Bluetooth right now; the technical reason is in the log (Connect attempt N failed: ...)
    throw "Couldn't connect to $($phone.Name). On the phone, turn on Bluetooth AND Bluetooth tethering (turning Bluetooth off also turns tethering off). The app keeps retrying in the background."
  }
  Write-Log "Connect: $r"
  # right after (re)connecting, the phone hands out the address/route; that took 10-30 s (2026-12-03 18:03, 18:08)
  Show-Step 'Connected. Waiting for the internet to come through... (up to 45 s)'
  $t0 = Get-Date
  $net = $false
  for ($i = 0; $i -lt 15 -and -not $net; $i++) { if ($i) { Wait-Ui 3000 }; $net = Test-Internet }
  Write-Log "Internet: $net (after $([int]((Get-Date) - $t0).TotalSeconds) s)"
  & $lockIfWanted   # after the internet test, so a phone problem still shows
  return $net
}

function Disable-Stealth {
  $cfg = Get-Config
  $s = $cfg.Saved
  Write-Log 'Stealth OFF'
  Show-Step 'Turning Stealth OFF... please wait, this takes up to a minute.'
  # Internet lock: always undone by Stealth OFF (the unbinding would otherwise outlast it)
  if (Test-PanUnbound) {
    try { Set-InternetLock $false } catch { Write-Log "Internet unlock at Stealth OFF failed: $($_.Exception.Message)" }
  }
  Show-Step 'Removing the disguise and showing the Bluetooth network again... internet pauses for a moment.'
  [void](Set-TileDisguise $false)
  if ($s) {
    if (-not $s.PanWasUp -and $cfg.PhoneName) {
      Show-Step 'Disconnecting from the phone...'
      try { Write-Log ("Disconnect: " + (Disconnect-PhonePan $cfg.PhoneName)) } catch { Write-Log "Disconnect failed: $_" }
    } elseif ($s.PanWasUp -and $cfg.PhoneName -and -not (Get-PanStatus).Up) {
      # un-hiding the network restarts the adapter, which drops the phone link: put it back
      Show-Step "Reconnecting to $($cfg.PhoneName)..."
      try { Write-Log ("Reconnect: " + (Connect-PhonePan $cfg.PhoneName)) } catch { Write-Log "Reconnect failed: $_" }
    }
    Show-Step 'Restoring your settings...'
    if ([bool]$s.BtTrayIcon -ne (Get-BtTrayIcon)) { Set-BtTrayIcon ([bool]$s.BtTrayIcon) }
    # only saved states from older versions (which switched airplane mode on) have "Airplane"
    if ($s.PSObject.Properties['Airplane'] -and -not $s.Airplane -and (Get-AirplaneMode)) { Set-AirplaneMode $false; Write-Log 'Airplane mode OFF'; Wait-Ui 2000 }
    foreach ($k in @('WiFi', 'Bluetooth')) {
      $want = "$($s.$k)"
      if ($want -in @('On', 'Off') -and (Get-RadioState $k) -ne $want) {
        try { Set-RadioState $k ($want -eq 'On'); Write-Log "$k restored to $want" } catch { Write-Log "Restoring $k failed: $_" }
      }
    }
  } else {
    Write-Log 'No saved state; only switched the disguise off.'
  }
  $cfg.StealthOn = $false; $cfg.Saved = $null
  Save-Config $cfg
}

# Stealth ON/OFF, the Internet lock and the tray's auto-reconnect must not overlap, also across processes: a
# command-line 'off' while the tray runs was undone by the tray's auto-reconnect, which still saw Stealth ON until
# the very end (2026-12-07). A named mutex, shared by all copies; Windows frees it if its holder dies.
# Returns the held mutex (give it to Exit-WorkLock), or $null if another copy kept it for $WaitMs.
function Enter-WorkLock([int]$WaitMs = 0) {
  $m = New-Object System.Threading.Mutex($false, 'Local\StealthTetherWork')
  $got = $false
  try { $got = $m.WaitOne($WaitMs) }
  catch [System.Threading.AbandonedMutexException] { $got = $true }   # the last holder died: it's ours now
  if ($got) { return $m }
  $m.Dispose(); return $null
}
function Exit-WorkLock($Lock) {
  if (-not $Lock) { return }
  try { $Lock.ReleaseMutex() } catch { }
  $Lock.Dispose()
}
# Command line: wait for the tray to finish what it's doing (a reconnect takes up to ~1 min), then run $Work.
function Invoke-WithWorkLock([scriptblock]$Work) {
  $workLock = Enter-WorkLock 0
  if (-not $workLock) {
    Write-Log 'Command line: the tray is busy, waiting for it to finish'
    $workLock = Enter-WorkLock 180000
    if (-not $workLock) { throw 'Stealth Tether is still busy after 3 minutes; try again later.' }
  }
  try { & $Work } finally { Exit-WorkLock $workLock }
}

# Auto-reconnect: seconds to wait before the next try, after $Fails failed tries in a row (0 = link just dropped).
function Get-ReconnectWait([int]$Fails) {
  if ($Fails -le 0) { return 30 }
  if ($Fails -eq 1) { return 20 }
  # 60, 120, 240, then every 5 min. The exponent is capped: from the 28th failure on, 30 * 2^27 no longer fit
  # the int overload of Min, so every timer tick failed and auto-reconnect stopped for good (log 2026-12-12).
  return [int][Math]::Min(300, 30 * [Math]::Pow(2, [Math]::Min($Fails - 1, 4)))
}

function Get-StatusText {
  $cfg = Get-Config
  $pan = Get-PanStatus
  "Stealth: $(if ($cfg.StealthOn) {'ON'} else {'OFF'}) | Internet lock: $(if ($pan.Locked) {'LOCKED'} elseif ($cfg.InternetLock) {'unlocked'} else {'off'}) | Phone: $($cfg.PhoneName) | Airplane: $(if (Get-AirplaneMode) {'ON'} else {'OFF'}) | Wi-Fi: $(Get-RadioState WiFi) | Bluetooth: $(Get-RadioState Bluetooth) | Phone link: $(if ($pan.Up) {'UP'} else {'down'})"
}

# ---------------- install / startup / uninstall ----------------
function Get-LaunchArgs([string]$ScriptPath) {
  $ps = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
  @{ Target = "$env:WINDIR\System32\conhost.exe"
     Args   = "--headless `"$ps`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$ScriptPath`"" }
}

function New-Shortcut([string]$Path, [string]$ScriptPath) {
  $l = Get-LaunchArgs $ScriptPath
  $ws = New-Object -ComObject WScript.Shell
  $sc = $ws.CreateShortcut($Path)
  $sc.TargetPath = $l.Target; $sc.Arguments = $l.Args
  $sc.WorkingDirectory = Split-Path $ScriptPath
  $sc.IconLocation = "$env:WINDIR\System32\shell32.dll,16"   # generic network-ish icon
  $sc.Description = 'Stealth Tether'
  $sc.Save()
}

$script:StartMenuLnk = Join-Path ([Environment]::GetFolderPath('Programs')) 'Stealth Tether.lnk'
$script:DesktopLnk   = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Stealth Tether.lnk'
$script:StartupLnk   = Join-Path ([Environment]::GetFolderPath('Startup')) 'Stealth Tether.lnk'

function Install-App([string]$SourceScript) {
  New-Item -ItemType Directory -Force $script:InstallDir | Out-Null
  if ((Resolve-Path $SourceScript).Path -ne $script:InstalledScript) {
    Copy-Item $SourceScript $script:InstalledScript -Force
  }
  New-Shortcut $script:StartMenuLnk $script:InstalledScript
  New-Shortcut $script:DesktopLnk $script:InstalledScript
  Write-Log "Installed to $script:InstallDir (Start menu + Desktop shortcuts)"
}

function Get-StartWithWindows { Test-Path $script:StartupLnk }
function Set-StartWithWindows([bool]$On) {
  if ($On) { New-Shortcut $script:StartupLnk $script:InstalledScript; Write-Log 'Start with Windows: on' }
  else { Remove-Item $script:StartupLnk -ErrorAction SilentlyContinue; Write-Log 'Start with Windows: off' }
}

function Uninstall-App([switch]$AlsoWindhawk) {
  # From the command line: close a running tray first (otherwise it kept running from the deleted folder, kept that
  # folder from being removed, and its auto-reconnect could reconnect the phone during Stealth OFF; test 2026-12-07).
  $others = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and $_.CommandLine.Contains($script:InstallDir) })
  foreach ($p in $others) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
  if ($others.Count) { Write-Log "Closed the running tray ($($others.Count) process) before uninstalling"; Start-Sleep -Milliseconds 500 }
  if ((Get-Config).StealthOn) {
    Show-Step 'Turning Stealth OFF and restoring your settings...'
    try { Disable-Stealth } catch { Write-Log "Disable during uninstall failed: $_" }
  }
  $whInstalled = Test-Path "$script:WhDir\windhawk.exe"
  if ((Test-DisguiseInstalled) -or ($AlsoWindhawk -and $whInstalled)) {
    Show-Step $(if ($AlsoWindhawk) { 'Click Yes on the Windows prompt. Removing the disguise and Windhawk takes up to 2 minutes...' }
                else { 'Click Yes on the Windows prompt to remove the disguise...' })
    # stop here if this fails: deleting the app anyway would leave the admin parts with nothing to remove them
    [void](Start-DisguiseSetup -Remove -AlsoWindhawk:$AlsoWindhawk)
  }
  Show-Step 'Removing shortcuts, settings and the app...'
  Write-Log 'Uninstalled.'
  foreach ($l in @($script:StartMenuLnk, $script:DesktopLnk, $script:StartupLnk)) { Remove-Item $l -ErrorAction SilentlyContinue }
  Remove-Item $script:DataDir -Recurse -Force -ErrorAction SilentlyContinue
  if (Test-Path $script:InstallDir) {
    # delete the installed copy after this process exits
    Start-Process cmd.exe -WindowStyle Hidden -ArgumentList "/c timeout /t 3 >nul & rmdir /s /q `"$script:InstallDir`""
  }
}

# ---------------- tray UI ----------------
function New-DotIcon([System.Drawing.Color]$Color) {
  $bmp = New-Object System.Drawing.Bitmap 32, 32
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'
  $g.Clear([System.Drawing.Color]::Transparent)
  $b = New-Object System.Drawing.SolidBrush $Color
  $g.FillEllipse($b, 3, 3, 26, 26)
  $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 3
  $g.DrawArc($pen, 9, 9, 14, 14, 200, 140)   # small "signal" arc
  $g.FillEllipse([System.Drawing.Brushes]::White, 14, 16, 4, 4)
  $g.Dispose()
  [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

function Start-Tray {
  $mutexOk = $false
  $script:Mutex = New-Object System.Threading.Mutex($true, 'Local\StealthTetherTray', [ref]$mutexOk)
  if (-not $mutexOk) {
    # opened again (Desktop / Start menu shortcut): ask the running tray to show its icon (Silent mode way back in)
    $sig = try { [StealthTether.TrayHotkey]::SignalRunningTray() } catch { $false }
    Write-Log "Tray already running; $(if ($sig) { 'asked it to show its icon' } else { 'exiting' })."
    return
  }

  [System.Windows.Forms.Application]::EnableVisualStyles()
  # Safety net: an error that escapes a menu/timer handler would show .NET's "Unhandled exception" dialog
  # (seen 2026-12-04). Log it and show it in our own popup instead; the tray keeps running.
  try { [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException) } catch { }
  [System.Windows.Forms.Application]::add_ThreadException({ param($s, $e)
    try {
      Write-Log "Unexpected error: $($e.Exception.Message)"
      Show-Step "Something went wrong: $($e.Exception.Message) (details in the log)" -Fail
    } catch { } })
  $script:Icons = @{
    Off     = New-DotIcon ([System.Drawing.Color]::FromArgb(120, 120, 120))
    On      = New-DotIcon ([System.Drawing.Color]::FromArgb(30, 160, 80))
    Working = New-DotIcon ([System.Drawing.Color]::FromArgb(220, 160, 0))
    Error   = New-DotIcon ([System.Drawing.Color]::FromArgb(200, 50, 50))
  }
  $ni = New-Object System.Windows.Forms.NotifyIcon
  $script:Tray = $ni
  # Silent mode: started (e.g. at sign-in) while Stealth is ON in Silent mode = stay hidden from the first moment
  $c0 = Get-Config
  $script:Silent = [bool]($c0.SilentMode -and $c0.StealthOn)
  $script:Peek = $false   # icon shown for now by the shortcut while Silent (popups stay off)
  $ni.Visible = -not $script:Silent
  if ($script:Silent) { Write-Log 'Silent mode: started hidden (Stealth is ON)' }

  $menu = New-Object System.Windows.Forms.ContextMenuStrip
  $miOn   = $menu.Items.Add('Stealth ON')
  $miOff  = $menu.Items.Add('Stealth OFF')
  $miRecon = $menu.Items.Add('Reconnect now')
  [void]$menu.Items.Add('-')
  $miPhone = $menu.Items.Add('Choose phone...')
  $miAuto  = New-Object System.Windows.Forms.ToolStripMenuItem 'Auto-reconnect'
  $miStart = New-Object System.Windows.Forms.ToolStripMenuItem 'Start with Windows'
  $miSilent = New-Object System.Windows.Forms.ToolStripMenuItem 'Silent mode (no popups)'
  [void]$menu.Items.Add($miAuto); [void]$menu.Items.Add($miStart); [void]$menu.Items.Add($miSilent)
  # Internet lock: while Stealth is ON the phone internet stays paused until the shortcut (or "Unlock now") opens it
  $miLock = New-Object System.Windows.Forms.ToolStripMenuItem 'Internet lock'
  $miLockOn = New-Object System.Windows.Forms.ToolStripMenuItem 'Lock the internet while Stealth is ON'
  [void]$miLock.DropDownItems.Add($miLockOn)
  $miLockNow = $miLock.DropDownItems.Add('Unlock now')
  $miLockKey = $miLock.DropDownItems.Add('Change shortcut...')
  [void]$menu.Items.Add($miLock)
  $miUpd   = New-Object System.Windows.Forms.ToolStripMenuItem 'Updates'
  $miUpdNow  = $miUpd.DropDownItems.Add('Check for updates now')
  $miUpdAuto = New-Object System.Windows.Forms.ToolStripMenuItem 'Check automatically (once a day)'
  [void]$miUpd.DropDownItems.Add($miUpdAuto)
  $miUpdVer  = $miUpd.DropDownItems.Add("This version: $Version")
  $miUpdVer.Enabled = $false
  [void]$menu.Items.Add($miUpd)
  $miLog   = $menu.Items.Add('Open log')
  [void]$menu.Items.Add('-')
  $miUninst = $menu.Items.Add('Uninstall / clean up...')
  $miExit   = $menu.Items.Add('Exit')
  $ni.ContextMenuStrip = $menu
  # (the "Set up tile disguise..." item is gone since 2026-12-06: the first Stealth ON and updates do that setup)
  $menu.add_Opening({
    # An exception in a WinForms event handler shows .NET's "Unhandled exception" dialog, so never let one out.
    try {
      $c = Get-Config
      $miUpdAuto.Checked = [bool]$c.CheckUpdates
      $locked = Test-PanUnbound
      $miLockOn.Checked = [bool]$c.InternetLock
      $miLockNow.Text = if ($locked) { 'Unlock now' } else { 'Lock now' }
      $miLockNow.Enabled = [bool]($c.StealthOn -and $c.InternetLock) -or $locked
      $miLockKey.Text = "Change shortcut ($($c.LockShortcut))..."
      $miLock.Text = if ($locked) { 'Internet lock (locked)' } else { 'Internet lock' }
      $miUpdNow.Text = if ($script:UpdateInfo) { "Install update: $($script:UpdateInfo.Name)..." } else { 'Check for updates now' }
      $miUpd.Text = if ($script:UpdateInfo) { 'Updates (new version available)' } else { 'Updates' }
    } catch { Write-Log "Menu refresh error: $_" }
  })

  $script:LastNetCheck = [datetime]::MinValue
  $script:NetOk = $false
  $script:Busy = $false
  $script:DownCount = 0
  $script:LastReconnect = [datetime]::MinValue
  $script:ReconnectFails = 0
  $script:LastDark = $null   # Windows dark/light mode seen by the last timer tick

  $refresh = {
    $cfg = Get-Config
    $miAuto.Checked = [bool]$cfg.AutoReconnect
    $miStart.Checked = Get-StartWithWindows
    $miOn.Enabled = -not $cfg.StealthOn
    $miOff.Enabled = [bool]$cfg.StealthOn
    $miRecon.Enabled = [bool]$cfg.StealthOn
    $miSilent.Checked = [bool]$cfg.SilentMode
    # Silent mode only applies while Stealth is ON (e.g. turned OFF from the command line: show the icon again)
    if ($script:Silent -and -not ($cfg.StealthOn -and $cfg.SilentMode)) { $script:Silent = $false; $script:Peek = $false }
    $show = (-not $script:Silent) -or $script:Peek
    if ($ni.Visible -ne $show) { $ni.Visible = $show }
    if ($script:Busy) { $ni.Icon = $script:Icons.Working; $ni.Text = 'Stealth Tether: working...'; return }
    if (-not $cfg.StealthOn) { $ni.Icon = $script:Icons.Off; $ni.Text = 'Stealth Tether: OFF'; return }
    $pan = Get-PanStatus
    if ($pan.Up -and -not $pan.Locked -and ((Get-Date) - $script:LastNetCheck).TotalSeconds -gt 30) {
      $script:NetOk = Test-Internet; $script:LastNetCheck = Get-Date
    }
    if ($pan.Up -and $pan.Locked) { $ni.Icon = $script:Icons.On; $ni.Text = "Stealth Tether: ON, internet locked" }
    elseif ($pan.Up -and $script:NetOk) { $ni.Icon = $script:Icons.On; $ni.Text = "Stealth Tether: ON ($($cfg.PhoneName))" }
    elseif ($script:ReconnectFails -gt 0) { $ni.Icon = $script:Icons.Error; $ni.Text = "Stealth Tether: ON, can't reach phone (retrying)" }
    else { $ni.Icon = $script:Icons.Error; $ni.Text = 'Stealth Tether: ON, phone link down' }
    if ($script:Silent) { $ni.Text = ($ni.Text + ' | silent').Substring(0, [Math]::Min(63, $ni.Text.Length + 9)) }   # tooltip max 63 chars
  }

  # status popup instead of Windows notifications (those stay in the notification history = a giveaway)
  $script:Popup = New-Object StealthTether.StatusPopup
  $script:UiPump = { [System.Windows.Forms.Application]::DoEvents() }

  # Work runs on the UI thread; Wait-Ui/Show-Step keep the popup drawing meanwhile.
  # The work returns the final message (shown as done) or throws (shown in red).
  $runAction = {
    param([scriptblock]$Work, [string]$Label)
    if ($script:Busy) { Show-Step 'Still working on the last step... please wait.'; return }
    $workLock = Enter-WorkLock 0
    if (-not $workLock) { Show-Step 'Busy with a command-line Stealth ON/OFF... try again in a moment.'; return }
    $script:Busy = $true; & $refresh; [System.Windows.Forms.Application]::DoEvents()
    $script:LastActionOk = $false
    try {
      $msg = & $Work
      $script:LastActionOk = $true
      if ($msg) { Show-Step "$msg" -Done }
    } catch {
      Write-Log "$Label failed: $($_.Exception.Message)"
      Show-Step "$Label didn't finish: $($_.Exception.Message)" -Fail
    } finally {
      Exit-WorkLock $workLock
      $script:Busy = $false; $script:LastNetCheck = [datetime]::MinValue
      try { & $refresh } catch { Write-Log "Refresh error: $_" }
    }
  }
  # small menu actions that don't need the busy/status handling: log errors instead of crashing the handler
  $safe = {
    param([scriptblock]$Work, [string]$Label)
    try { & $Work } catch { Write-Log "$Label failed: $($_.Exception.Message)"; Show-Step "$Label didn't work: $($_.Exception.Message)" -Fail }
  }

  # Silent mode starts: one short popup (or, the very first time, a message saying how to get the icon back), then
  # the icon disappears and every popup stops until Stealth OFF or Silent mode is unticked.
  $goSilent = {
    param([int]$DelayMs)
    if ($DelayMs) { Wait-Ui $DelayMs }   # let the Stealth ON result be read first
    $c = Get-Config
    if (-not ($c.StealthOn -and $c.SilentMode) -or $script:Silent) { return }   # changed meanwhile
    $how = if ($script:Hotkey -and $script:Hotkey.Registered) { 'Press Ctrl+Alt+Shift+S (or open Stealth Tether again)' }
           else { 'Open Stealth Tether again (Desktop or Start menu)' }
    if (-not $c.SilentTipShown) {
      [void][System.Windows.Forms.MessageBox]::Show(
        "Silent mode is on: the tray icon and all popups are hidden while Stealth is ON. Auto-reconnect keeps working.`n`n" +
        "To get the icon back: $($how.ToLower()). Press the shortcut again to hide it.`n`n" +
        "Popups come back when you turn Stealth OFF or untick Silent mode.", 'Stealth Tether', 'OK', 'Information')
      $c.SilentTipShown = $true; Save-Config $c
    } else {
      $script:Popup.ShowStatus("Silent mode on: hiding the icon and popups. $how to bring the icon back.", $false, 3000, $false)
      Wait-Ui 3000
      $c = Get-Config
      if (-not ($c.StealthOn -and $c.SilentMode)) { return }
    }
    $script:Popup.Hide()
    $script:Silent = $true; $script:Peek = $false
    Write-Log 'Silent mode: icon and popups hidden'
    & $refresh
  }

  $doOn  = { & $runAction { $p = (Get-Config).PhoneName
      try { $ok = Enable-Stealth }
      catch {
        # Stealth is ON but the phone didn't connect: auto-reconnect takes over, but quietly. The red message just
        # shown already says what to do; a "Phone connection dropped" popup 2 s later (the link was never up)
        # replaced it before it could be read (test 2026-12-04 21:25). First quiet try in ~20 s.
        $script:ReconnectFails = 2; $script:DownCount = 2; $script:LastReconnect = (Get-Date).AddSeconds(-40)
        throw
      }
      if ((Get-PanStatus).Locked) { "Stealth ON through $p. Internet locked." }
      elseif ($ok) { "Stealth ON. You're online through $p." }
      else { throw "connected to $p, but no internet came through yet. Check mobile data on the phone; the app keeps trying." } } 'Stealth ON'
    # Silent mode: after the result popup (a red one gets more time to be read; auto-reconnect keeps trying quietly)
    $c = Get-Config
    if ($c.SilentMode -and $c.StealthOn) { & $goSilent $(if ($script:LastActionOk) { 2500 } else { 8000 }) } }
  # Silent mode is only for Stealth ON: Stealth OFF shows its popups and the icon again
  $doOff = { $script:Silent = $false; $script:Peek = $false
    & $runAction { Disable-Stealth; 'Stealth OFF. Everything is back to normal.' } 'Stealth OFF' }

  $miOn.add_Click($doOn)
  $miOff.add_Click($doOff)
  $miRecon.add_Click({ & $runAction { $c = Get-Config
      Show-Step "Reconnecting to $($c.PhoneName)..."
      try { $r = Connect-PhonePan $c.PhoneName }
      catch {
        $script:ReconnectFails = [Math]::Max(1, $script:ReconnectFails); $script:LastReconnect = Get-Date
        throw "can't reach $($c.PhoneName). On the phone, check that Bluetooth AND Bluetooth tethering are on."
      }
      Write-Log "Reconnect now: $r"; $script:ReconnectFails = 0; $script:DownCount = 0
      "Connected to $($c.PhoneName)." } 'Reconnect' })
  $miPhone.add_Click({ & $runAction { $p = Resolve-Phone -ForcePick; if ($p) { "Phone: $($p.Name)" } } 'Choose phone' })
  $miAuto.add_Click({ & $safe { $c = Get-Config; $c.AutoReconnect = -not [bool]$c.AutoReconnect; Save-Config $c; & $refresh } 'Auto-reconnect' })
  $miSilent.add_Click({ & $safe {
    $c = Get-Config; $c.SilentMode = -not [bool]$c.SilentMode; Save-Config $c
    Write-Log "Silent mode: $(if ($c.SilentMode) {'on'} else {'off'})"
    if (-not $c.SilentMode) {
      $script:Silent = $false; $script:Peek = $false; & $refresh
      Show-Step 'Silent mode off: the icon and popups are back.' -Done
    } elseif ($c.StealthOn) { & $refresh; & $goSilent 0 }
    else { & $refresh; Show-Step 'Silent mode is on: it starts after the next Stealth ON.' -Done } } 'Silent mode' })
  $miStart.add_Click({ & $safe {
    if (-not (Test-Path $script:InstalledScript)) { Install-App $script:EntryScript }
    Set-StartWithWindows (-not (Get-StartWithWindows)); & $refresh } 'Start with Windows' })
  # ----- Internet lock -----
  # $Lock = lock (pause the phone internet) or unlock. Runs the admin task (no prompt), about 2 s.
  $setLock = {
    param([bool]$Lock)
    & $runAction {
      Show-Step $(if ($Lock) { 'Locking the internet...' } else { 'Unlocking the internet...' })
      Set-InternetLock $Lock
      if ($Lock) { return 'Internet locked.' }
      # the phone hands out the address again (DHCP), usually within a few seconds
      for ($i = 0; $i -lt 30 -and -not (Get-PanStatus).Gateway; $i++) { Wait-Ui 500 }
      if ((Get-PanStatus).Gateway) { 'Internet unlocked.' } else { 'Internet unlocked; the phone connection is coming back...' } } 'Internet lock'
  }
  # registers the shortcut while the lock is ticked (so the combo stays free for other apps otherwise)
  $applyLockShortcut = {
    $c = Get-Config
    $script:LastLockSetting = [bool]$c.InternetLock   # the timer re-applies when the command line changes it
    if (-not $script:Hotkey) { return }
    $err = $script:Hotkey.SetLockShortcut($(if ($c.InternetLock) { [string]$c.LockShortcut } else { $null }))
    if ($err -ne 0) { Write-Log "Internet lock shortcut $($c.LockShortcut) not available (error $err, probably used by another app)" }
    $err
  }
  $miLockOn.add_Click({ & $safe {
    $c = Get-Config; $c.InternetLock = -not [bool]$c.InternetLock; Save-Config $c
    Write-Log "Internet lock: $(if ($c.InternetLock) {'on'} else {'off'})"
    $err = & $applyLockShortcut
    $warn = if ($c.InternetLock -and $err -ne 0) { " Note: the shortcut $($c.LockShortcut) is used by another app; pick another one (Change shortcut...)." } else { '' }
    if ($c.StealthOn) { & $setLock ([bool]$c.InternetLock); if ($warn) { Show-Step $warn.Trim() -Fail } }
    elseif ($c.InternetLock) { Show-Step "Internet lock is on: it locks at the next Stealth ON. $($c.LockShortcut) unlocks it.$warn" -Done }
    else { Show-Step 'Internet lock is off.' -Done } } 'Internet lock' })
  $miLockNow.add_Click({ & $safe { & $setLock (-not (Test-PanUnbound)) } 'Internet lock' })
  $miLockKey.add_Click({ & $safe {
    $c = Get-Config
    if ($script:Hotkey) { [void]$script:Hotkey.SetLockShortcut($null) }   # so pressing the current combo reaches the dialog
    $new = Show-ShortcutPicker ([string]$c.LockShortcut)
    if ($new -and $new -ne $c.LockShortcut) {
      $err = if ($script:Hotkey) { $script:Hotkey.SetLockShortcut($new) } else { 0 }
      if ($err -ne 0) {
        & $applyLockShortcut | Out-Null
        throw "$new is already used by another app (or not allowed). The shortcut stays $($c.LockShortcut)."
      }
      $c.LockShortcut = $new; Save-Config $c
      Write-Log "Internet lock shortcut: $new"
      Show-Step "Internet lock shortcut: $new" -Done
    }
    & $applyLockShortcut | Out-Null } 'Change shortcut' })

  # ----- updates (Update.ps1) -----
  $script:UpdateInfo = $null       # a newer release found by the last check
  $script:UpdateTask = $null       # check running in the background (polled by the timer)
  $script:NextUpdateCheck = (Get-Date).AddSeconds(90)   # first automatic check shortly after start
  $script:RestartTray = $false
  # Installs the found update and restarts. One click does everything: if the new version also changes the disguise
  # (the admin part), that is updated in the same go (one Windows prompt). -Ask: show what's new and ask first (when
  # "Check for updates now" just found it; "Install update..." in the menu is already the user's yes).
  $installUpdate = {
    param([bool]$Ask)
    $u = $script:UpdateInfo
    if ($Ask) {
      $notes = ($u.Notes -replace "`r", '').Trim()
      if ($notes.Length -gt 700) { $notes = $notes.Substring(0, 700) + '...' }
      $a = [System.Windows.Forms.MessageBox]::Show(
        "A new version is available: $($u.Name)`n(this one: $Version)`n`n" + $(if ($notes) { "$notes`n`n" } else { '' }) +
        "Install it now? Stealth Tether restarts by itself (about 10 s); Stealth stays as it is.",
        'Stealth Tether update', 'YesNo', 'Question')
      if ($a -ne 'Yes') { return }
    }
    $script:Silent = $false; $script:Peek = $false   # the update's own popups must show
    & $runAction { Show-Step "Downloading $($u.Name)..."
      $v = Install-Update $u
      $script:RestartTray = $true
      $later = ''
      # the new version changes the disguise: update the protected copy + tasks now (runs the new file elevated)
      if ((Get-DisguiseState) -ne 'none' -and (Get-ScriptDisguiseVersion $script:InstalledScript) -ne (Get-ScriptDisguiseVersion $script:PfScript)) {
        Show-Step 'This update also updates the disguise: click Yes on the Windows prompt. It takes up to 6 minutes (an open Settings window gets closed); please wait.'
        try {
          [void](Start-DisguiseSetup)
          if ((Get-Config).StealthOn) { Show-Step 'Applying the new disguise...'; [void](Set-TileDisguise $true) }
        } catch {
          Write-Log "Disguise update after the app update failed: $($_.Exception.Message)"
          $later = ' The disguise gets updated at the next Stealth ON instead.'
        }
      }
      "Updated to v$v. Restarting Stealth Tether...$later" } 'Update'
    if ($script:RestartTray) {
      Wait-Ui 2000
      $script:Popup.Hide(); $ni.Visible = $false; [System.Windows.Forms.Application]::Exit()
    }
  }
  $miUpdNow.add_Click({
    if ($script:Busy) { Show-Step 'Still working on the last step... please wait.'; return }
    if (-not $script:UpdateInfo) {
      & $runAction { Show-Step 'Checking for updates...'
        $j = Wait-UpdateTask (Start-UpdateCheck) 30
        $script:UpdateInfo = Read-UpdateCheck $j
        $c = Get-Config; $c.LastUpdateCheck = (Get-Date).ToString('o'); Save-Config $c
        if ($script:UpdateInfo) { Write-Log "Update available: $($script:UpdateInfo.Name) (v$($script:UpdateInfo.Version))"; $null }
        else { "You have the newest version ($Version)." } } 'Update check'
      if (-not $script:UpdateInfo) { return }
      $script:Popup.Hide()
      & $safe { & $installUpdate $true } 'Update'
    } else { & $safe { & $installUpdate $false } 'Update' } })
  $miUpdAuto.add_Click({ & $safe { $c = Get-Config; $c.CheckUpdates = -not [bool]$c.CheckUpdates; Save-Config $c
      Write-Log "Check for updates automatically: $(if ($c.CheckUpdates) {'on'} else {'off'})" } 'Check for updates' })
  $miLog.add_Click({ & $safe { if (Test-Path $script:LogPath) { Start-Process notepad.exe $script:LogPath } } 'Open log' })
  $miUninst.add_Click({
    if ($script:Busy) { Show-Step 'Still working on the last step... please wait.'; return }
    $a = [System.Windows.Forms.MessageBox]::Show(
      "Uninstall Stealth Tether?`n`nThis will:`n" +
      "  - turn Stealth OFF and put your settings back (Wi-Fi, Bluetooth)`n" +
      "  - remove the Quick Settings disguise, the network hiding, the scheduled tasks`n" +
      "    and the protected copy in Program Files (one Windows prompt)`n" +
      "  - remove the shortcuts, Start with Windows, settings, log and the app itself`n`n" +
      "Smart App Control is not touched. Your phone stays paired.",
      'Stealth Tether', 'YesNo', 'Question')
    if ($a -ne 'Yes') { return }
    $script:Silent = $false; $script:Peek = $false   # the uninstall's own popups must show
    $alsoWh = $false
    if (Test-Path "$script:WhDir\windhawk.exe") {
      $others = @(try { Get-OtherWindhawkMods } catch { Write-Log "Reading Windhawk mods failed: $_" })
      $note = if ($others.Count) { "`n`nNote: Windhawk also has other mods: $($others -join ', '). They would stop working." }
              else { "`n`nStealth Tether's mod is the only one in Windhawk." }
      $w = [System.Windows.Forms.MessageBox]::Show(
        "Also uninstall Windhawk?`n`nWindhawk was installed for the Quick Settings disguise. Choose No if you use it for anything else." + $note,
        'Stealth Tether', 'YesNo', 'Question')
      $alsoWh = ($w -eq 'Yes')
    }
    $script:UninstallDone = $false
    & $runAction { Uninstall-App -AlsoWindhawk:$alsoWh; $script:UninstallDone = $true
      if ($alsoWh) { 'Stealth Tether and Windhawk are uninstalled.' } else { 'Stealth Tether is uninstalled.' } } 'Uninstall'
    if ($script:UninstallDone) {
      Wait-Ui 4000   # let the popup be read
      $ni.Visible = $false; [System.Windows.Forms.Application]::Exit()
    } })
  # Exit = everything off: while Stealth is ON it asks, turns Stealth OFF (with its popups), then quits. (Until
  # 2026-12-05 Exit left Stealth ON; Silent mode now covers "no icon, keep running".)
  $miExit.add_Click({
    if ((Get-Config).StealthOn) {
      if ($script:Busy) { $script:Silent = $false; Show-Step 'Still working on the last step... please wait, then Exit again.'; return }
      if (-not (Show-ExitConfirm)) { return }
      & $doOff
      if ((Get-Config).StealthOn) { return }   # Stealth OFF failed: its red message is up; stay so it can be retried
      Show-Step 'Stealth OFF. Stealth Tether is closing.' -Done
      Wait-Ui 2500
    }
    Write-Log 'Exit'
    $script:Popup.Hide(); $ni.Visible = $false; [System.Windows.Forms.Application]::Exit() })

  # Silent mode way back in: Ctrl+Alt+Shift+S shows/hides the icon; opening the app again shows it
  $script:Hotkey = $null
  try {
    $script:Hotkey = New-Object StealthTether.TrayHotkey
    if (-not $script:Hotkey.Registered) { Write-Log "Shortcut Ctrl+Alt+Shift+S not available (error $($script:Hotkey.RegisterError), probably used by another app); opening Stealth Tether again still shows the icon" }
    $script:Hotkey.add_Pressed({ & $safe {
      if ($script:Silent) { $script:Peek = -not $script:Peek; Write-Log "Silent mode: icon $(if ($script:Peek) {'shown'} else {'hidden'}) (shortcut)"; & $refresh } } 'Shortcut' })
    $script:Hotkey.add_LockPressed({ & $safe {
      $c = Get-Config
      if (-not ($c.StealthOn -and $c.InternetLock)) { Write-Log 'Internet lock shortcut pressed while not in use (ignored)'; return }
      if ($script:Busy) { Show-Step 'Still working on the last step... please wait.'; return }
      $locked = Test-PanUnbound
      Write-Log "Internet lock shortcut: $(if ($locked) {'unlocking'} else {'locking'})"
      & $setLock (-not $locked) } 'Internet lock shortcut' })
    [void](& $applyLockShortcut)
    $script:Hotkey.add_ShowRequested({ & $safe {
      if ($script:Silent) { $script:Peek = $true; Write-Log 'Silent mode: icon shown (app opened again)'; & $refresh }
      else { Show-Step 'Stealth Tether is already running: its icon is near the clock (maybe under the ^ arrow).' -Done } } 'Show icon' })
  } catch { Write-Log "Shortcut setup failed: $_" }

  # left click = toggle
  $ni.add_MouseClick({ param($s, $e)
    if ($e.Button -eq 'Left') { & $safe { if ((Get-Config).StealthOn) { & $doOff } else { & $doOn } } 'Toggle' } })

  # status + auto-reconnect timer
  $timer = New-Object System.Windows.Forms.Timer
  $timer.Interval = 5000
  $timer.add_Tick({
    try {
      & $refresh
      $cfg = Get-Config
      if (-not $cfg.StealthOn) { $script:ReconnectFails = 0 }
      # A newer copy was installed while running (command line `update`, or the downloaded file run again):
      # restart into it. Stealth stays as it is.
      if ($script:EntryScript -eq $script:InstalledScript -and -not $script:Busy) {
        $w = (Get-Item -LiteralPath $script:InstalledScript -ErrorAction SilentlyContinue).LastWriteTimeUtc
        if ($null -eq $script:InstalledStamp) { $script:InstalledStamp = $w }
        elseif ($w -and $w -ne $script:InstalledStamp) {
          $script:InstalledStamp = $w
          $hit = Select-String -LiteralPath $script:InstalledScript -Pattern "^\`$Version = '(.+)'" -ErrorAction SilentlyContinue | Select-Object -First 1
          $nvText = if ($hit) { $hit.Matches[0].Groups[1].Value }
          $nv = ConvertTo-AppVersion $nvText
          $mine = ConvertTo-AppVersion $Version
          if ($nv -and $mine -and $nv -gt $mine) {
            Write-Log "A newer version (v$nvText) was installed: restarting into it"
            $script:RestartTray = $true
            $script:Popup.Hide(); $ni.Visible = $false; [System.Windows.Forms.Application]::Exit()
            return
          }
        }
      }
      # Updates: a background check at most once a day; the popup is shown once per new version
      if ($script:UpdateTask -and $script:UpdateTask.IsCompleted) {
        $t = $script:UpdateTask; $script:UpdateTask = $null
        try {
          if ($t.IsFaulted) { throw $t.Exception.GetBaseException() }
          if ($t.IsCanceled) { throw 'cancelled' }
          $script:UpdateInfo = Read-UpdateCheck $t.Result
          $c = Get-Config; $c.LastUpdateCheck = (Get-Date).ToString('o')
          if ($script:UpdateInfo) {
            Write-Log "Update available: $($script:UpdateInfo.Name) (v$($script:UpdateInfo.Version))"
            if ($c.UpdateNotified -ne $script:UpdateInfo.Version -and -not $script:Silent -and -not $script:Busy) {
              $c.UpdateNotified = $script:UpdateInfo.Version
              Show-Step "Update available: $($script:UpdateInfo.Name). To install it: tray menu > Updates." -Done
            }
          }
          Save-Config $c
          $script:NextUpdateCheck = (Get-Date).AddHours(24)
        } catch {
          Write-Log "Update check failed: $($_.Exception.Message) (next try in 1 h)"
          $script:NextUpdateCheck = (Get-Date).AddHours(1)
        }
      } elseif (-not $script:UpdateTask -and $cfg.CheckUpdates -and -not $script:Busy -and (Get-Date) -ge $script:NextUpdateCheck) {
        $last = $null
        if ($cfg.LastUpdateCheck) { try { $last = [datetime]$cfg.LastUpdateCheck } catch { } }
        if ($last -and $last -le (Get-Date) -and ((Get-Date) - $last).TotalHours -lt 24) { $script:NextUpdateCheck = $last.AddHours(24) }
        else { $script:NextUpdateCheck = (Get-Date).AddHours(1); $script:UpdateTask = Start-UpdateCheck }
      }
      # Dark/light switched while Stealth is ON: the disguise colors are fixed values picked for the theme at the
      # time they're applied, so re-apply them (the task rebuilds them for the new theme; the network is already
      # hidden, so no adapter restart and no internet drop).
      # Internet lock setting switched on by the command line 'lock': register its shortcut here too
      if ([bool]$cfg.InternetLock -ne $script:LastLockSetting) { [void](& $applyLockShortcut); & $refresh }
      $dark = Test-DarkMode
      if ($null -eq $script:LastDark) { $script:LastDark = $dark }
      elseif ($dark -ne $script:LastDark -and -not $script:Busy -and ($workLock = Enter-WorkLock 0)) {
        # (lock busy = a command-line ON/OFF runs: try again on a later tick)
        try {
          $script:LastDark = $dark
          if ((Get-Config).StealthOn) {   # read again: a command-line OFF may have finished meanwhile
            Write-Log "Windows switched to $(if ($dark) {'dark'} else {'light'}) mode: re-applying the disguise colors"
            $script:Busy = $true
            [void](Set-TileDisguise $true)
          }
        } finally { $script:Busy = $false; Exit-WorkLock $workLock }
      }
      if ($cfg.StealthOn -and $cfg.AutoReconnect -and -not $script:Busy -and ($workLock = Enter-WorkLock 0)) {
       # Holding the work lock: a command-line ON/OFF can't run meanwhile (it waits), and while one runs this is
       # skipped. Config read again under the lock: a command-line OFF may have just finished.
       try {
        $cfg = Get-Config
        if (-not ($cfg.StealthOn -and $cfg.AutoReconnect)) { return }
        if ((Get-PanStatus).Up) { $script:DownCount = 0; $script:ReconnectFails = 0 }
        else {
          $script:DownCount++
          # Wait between tries: 20 s after the first failure (right after a drop the phone needs ~20 s before it
          # offers "Access point"; test 2026-12-04 20:47), then 1, 2, 4 min, then every 5 min. Only the SECOND
          # failure shows a message (the first is usually just the phone getting ready); later tries run quietly
          # (red icon + tooltip), so a phone with tethering off doesn't cause a popup every minute.
          $wait = Get-ReconnectWait $script:ReconnectFails
          if ($script:DownCount -ge 2 -and ((Get-Date) - $script:LastReconnect).TotalSeconds -ge $wait) {
            $quiet = $script:ReconnectFails -ne 0
            $script:Busy = $true
            try {
              if ((Get-RadioState Bluetooth) -ne 'On') {
                # Bluetooth got switched off during Stealth (e.g. by hand, or airplane mode toggled): nothing can
                # reconnect until it's back on (test 2026-12-04 20:49: it stayed down for good). Switch it on and
                # connect on a later tick, once the phone has had time to see the PC again.
                Set-RadioState Bluetooth $true
                Write-Log 'Auto-reconnect: Bluetooth was off, switched it back on'
                if ((Get-BtTrayIcon)) { Set-BtTrayIcon $false }
                if (-not $quiet) { & $refresh; Show-Step "Bluetooth was switched off. Switched it back on; reconnecting to $($cfg.PhoneName) in a moment..." }
                $script:ReconnectFails = [Math]::Max(1, $script:ReconnectFails)
                return
              }
              Write-Log "Auto-reconnect: phone link down, reconnecting (try $($script:ReconnectFails + 1))"
              if (-not $quiet) { & $refresh; Show-Step "Phone connection dropped. Reconnecting to $($cfg.PhoneName)..." }
              $r = Connect-PhonePan $cfg.PhoneName
              Write-Log "Auto-reconnect: $r"
              $script:ReconnectFails = 0; $script:DownCount = 0
              Show-Step "Reconnected to $($cfg.PhoneName)." -Done
            } catch {
              $script:ReconnectFails++
              Write-Log "Auto-reconnect failed: $($_.Exception.Message) (next try in $(Get-ReconnectWait $script:ReconnectFails) s)"
              if (-not $quiet) {   # replaces the "Reconnecting..." popup, which would otherwise stay up
                Show-Step "Waiting for $($cfg.PhoneName) to get ready... trying again in $(Get-ReconnectWait $script:ReconnectFails) s." -Done
              } elseif ($script:ReconnectFails -eq 2) {
                Show-Step "Can't reach $($cfg.PhoneName). On the phone, check that Bluetooth AND Bluetooth tethering are on (turning Bluetooth off also turns tethering off). Retrying in the background." -Fail
              }
            } finally {
              $script:Busy = $false; $script:LastReconnect = Get-Date; $script:LastNetCheck = [datetime]::MinValue
              try { & $refresh } catch { Write-Log "Refresh error: $_" }
            }
          }
        }
       } finally { Exit-WorkLock $workLock }
      }
    } catch {
      # The phone's network adapter can vanish between two lines of a check (Stealth OFF restarts it, the phone link
      # drops): Get-NetIPConfiguration then throws "No MSFT_NetIPInterface objects found" (2026-12-06 14:45).
      # Harmless, the next tick (5 s) checks again, so don't log it as an error.
      if ("$_" -notmatch 'MSFT_NetIPInterface|MSFT_NetAdapter') { Write-Log "Timer error: $_" }
    }
  })
  $timer.Start()

  # a lock left over while Stealth is OFF (e.g. the PC lost power while locked): undo it
  if (-not (Get-Config).StealthOn -and (Test-PanUnbound)) {
    Write-Log 'Internet lock left over while Stealth is OFF: unlocking'
    try { Set-InternetLock $false } catch { Write-Log "Unlock failed: $($_.Exception.Message)" }
  }
  # first run: make sure a phone is chosen
  if (-not (Get-Config).PhoneAddress) { [void](Resolve-Phone) }
  & $refresh
  Write-Log "Tray started (v$Version)"

  # Just updated: say so. (A disguise change was already handled by the update; if its prompt was declined, or the
  # update came from the command line, the next Stealth ON does it.)
  $c = Get-Config
  if ($c.UpdatedFrom) {
    Write-Log "Updated from v$($c.UpdatedFrom)"
    $c.UpdatedFrom = $null; Save-Config $c
    $once = New-Object System.Windows.Forms.Timer
    $once.Interval = 1500
    $once.add_Tick({ param($s) $s.Stop(); $s.Dispose()
      & $safe {
        if ($script:Silent) { return }
        Show-Step "Stealth Tether is updated (v$Version)." -Done
      } 'After update' })
    $once.Start()
  }
  [System.Windows.Forms.Application]::Run()
  $timer.Stop(); $ni.Dispose()
  if ($script:Hotkey) { $script:Hotkey.Dispose() }   # frees the shortcut + the "show icon" event for the next instance
  try { $script:Mutex.ReleaseMutex() } catch { }
  $script:Mutex.Dispose()
  if ($script:RestartTray) {
    # after an update: start the new version (the mutex is free now, so it doesn't just signal this one and quit)
    $l = Get-LaunchArgs $script:InstalledScript
    Start-Process -FilePath $l.Target -ArgumentList $l.Args -WorkingDirectory $script:InstallDir
    Write-Log 'Tray exited (restarting into the new version)'
  } else { Write-Log 'Tray exited' }
}

# ---------------- entry ----------------
function Invoke-Main([string]$Action) {
  # no progress bars: nobody sees them (hidden windows), and they make downloads (Windhawk's installer, updates)
  # much slower in Windows PowerShell 5.1
  $ProgressPreference = 'SilentlyContinue'
  # Command-line actions a user types: a failure is logged and shown as one plain line (test 2026-12-15: 'on' with
  # no phone printed a raw PowerShell error and wasn't logged). Exit code 1 as before.
  if ($Action -in 'on', 'off', 'lock', 'unlock', 'status', 'phones', 'install', 'update', 'uninstall', 'uninstall-all') {
    try { Invoke-Action $Action }
    catch {
      Write-Log "Command line '$Action' failed: $($_.Exception.Message)"
      [Console]::Error.WriteLine("Stealth Tether: $($_.Exception.Message)")
      exit 1
    }
    return
  }
  Invoke-Action $Action
}
function Invoke-Action([string]$Action) {
  switch ($Action) {
    ''          { Start-Tray }
    'tray'      { Start-Tray }
    'on'        { Invoke-WithWorkLock { $r = Enable-Stealth -NoUi; "Stealth ON. Internet: $r" } }
    'off'       { Invoke-WithWorkLock { Disable-Stealth; 'Stealth OFF' } }
    'status'    { Get-StatusText }
    'phones'    { Get-NapPhones | Format-Table -AutoSize | Out-String }
    'install'   { Install-App $script:EntryScript; Start-Process $script:DesktopLnk; 'Installed. Shortcuts: Start menu + Desktop.' }
    'update'    { $u = Read-UpdateCheck (Wait-UpdateTask (Start-UpdateCheck) 30)
                  if (-not $u) { "No update: v$Version is the newest." }
                  else { $v = Install-Update $u; "Updated to v$v. A running tray icon restarts into it within a few seconds." } }
    'uninstall' { Uninstall-App; 'Uninstalled.' }
    'uninstall-all' { Uninstall-App -AlsoWindhawk; 'Uninstalled (Windhawk too).' }
    # --- tile disguise ---
    'setup-disguise'     { try { Install-Disguise $script:EntryScript (@(Get-NapPhones) | ForEach-Object Name); 'Disguise set up.' }
                           catch { Write-Log "Disguise setup failed: $($_.Exception.Message)"; throw } }
    'remove-disguise'    { try { Uninstall-Disguise; 'Disguise removed.' }
                           catch { Write-Log "Disguise setup failed: $($_.Exception.Message)"; throw } }
    'remove-disguise-all' { try { Uninstall-Disguise; Uninstall-Windhawk; 'Disguise and Windhawk removed.' }
                            catch { Write-Log "Disguise setup failed: $($_.Exception.Message)"; throw } }
    'disguise-apply-on'  { Set-DisguiseSettings $true }    # run by the elevated scheduled task
    'disguise-apply-off' { Set-DisguiseSettings $false }   # run by the elevated scheduled task
    # like the tray: locking also ticks the Internet lock setting, so its shortcut can unlock (test 2026-12-15:
    # locked from here, the shortcut wasn't registered); a running tray picks the setting up within 5 s
    'lock'               { Invoke-WithWorkLock {
                             $c = Get-Config
                             if (-not $c.StealthOn) { throw 'Stealth is OFF; the Internet lock only works while Stealth is ON.' }
                             if (-not $c.InternetLock) { $c.InternetLock = $true; Save-Config $c; Write-Log 'Internet lock: on (command line)' }
                             Set-InternetLock $true; "Internet locked. $($c.LockShortcut) or 'unlock' unlocks it." } }
    'unlock'             { Invoke-WithWorkLock { Set-InternetLock $false; 'Internet unlocked.' } }
    'lock-apply-on'      { Set-InternetLockBinding $true }    # run by the elevated scheduled task
    'lock-apply-off'     { Set-InternetLockBinding $false }   # run by the elevated scheduled task
    'disguise-on'        { Set-TileDisguise $true }
    'disguise-off'       { Set-TileDisguise $false }
    default     { "Unknown action '$Action'. Use: tray | on | off | status | phones | lock | unlock | install | update | uninstall | setup-disguise | remove-disguise | disguise-on | disguise-off" }
  }
}
