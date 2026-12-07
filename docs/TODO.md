# To do

- [x] **Internet lock** (built and tested 2026-12-07, v2026.12.07.1955), all PASS:
  - the update's disguise setup ran after one Windows prompt (state 'old', Yes) and created the two lock tasks
  - lock: Bluetooth link stays Up / Connected, no IP; tray stays green, no reconnect attempts
  - Brave, Chrome, Edge (Ethernet unplugged) show their normal "No internet" page (user checked)
  - unlocked, a request through the phone's address works (HTTP 200); relocked, it fails
  - menu tick while Stealth is ON locks; Ctrl+Alt+Shift+L unlocks and locks again (user, and a real key press)
  - the shortcut is ignored while Stealth is OFF; a press during the ~15 s "unlocking" wait is ignored too
  - Stealth OFF while locked unlocks first (twice: 7 s, and once 51 s, not reproduced)
  - a lock left over while Stealth is OFF is undone at tray start
  - Stealth ON with a leftover lock: unlocks, connects, tests the internet, locks again
  - phone link dropped while locked: auto-reconnect connects (the phone's menu still offers "Access point") and it
    stays locked
  - Change shortcut dialog: too-few-modifiers hint, modifier-only presses ignored, Default, Save, Escape (simulated
    key events in a test harness + a look at the dialog on screen; not opened from the real tray menu)
  - fixed during testing: a Stealth ON that can't reach the phone now still locks (auto-reconnect would otherwise
    have connected later with the internet unlocked); the code path was not run with an unreachable phone
- [ ] **Command line `on` / `off` while the tray runs** (seen 2026-12-07, older than the Internet lock): the tray's
  auto-reconnect can reconnect the phone in the middle of a command-line Stealth OFF (it still sees Stealth ON
  until the very end), so the phone stays connected afterwards. The tray's own ON/OFF is not affected (busy flag).

- [ ] **French / non-English Windows** (postponed: needs a French PC to test). English-only today:
  - Devices and Printers menu texts: "Connect using > Access point", "Disconnect from device network" (Core.ps1)
  - PAN adapter description "*Personal Area Network*" (Core.ps1, Disguise.ps1)
  - Settings page disguise: status texts ("Connected", "Not connected", "Bluetooth is turned off", ...), "Connect"
  - Disguise: tile names `AutomationProperties.Name=Bluetooth` and the label text "Bluetooth" (disguise-styles.json)
- [x] **Light mode**: done 2026-12-06. The light colors were right (user checked the tile and the Settings page).
  Switching dark/light while Stealth is ON now re-applies the colors (tray checks every 5 s; no adapter restart);
  tested both ways, user checked on screen. Not supported: high-contrast themes.
- [x] **Drop airplane mode** (user idea, 2026-12-04 21:46): done 2026-12-05 (v2026.12.05.1445), Stealth no longer
  touches it; the user checked that Windows still looks fully offline.
- [ ] **Task Manager** (postponed 2026-12-04, and again 2026-12-05: "a bit of work"): Performance tab shows "Bluetooth PAN" with the IP address during
  Stealth. Not disguised yet. Probe 2026-12-05: the styler mod does load into Taskmgr.exe (XAML islands), but the
  tree dump finds no root there (`Window::Current()` is null in islands). An island-root dump is parked in
  `dev\taskmgr-island-dump.patch` (build 101949 was still blocked by Smart App Control at 01:35). Next: wait for the
  verdict / a new build, run `tools\test-settings-live.ps1 -ExtraInclude Taskmgr.exe` (one UAC), open Task Manager.
- [ ] **Control Panel > Network Connections** (postponed 2026-12-04): still lists "Bluetooth Network Connection -
  Connected to <phone>". Low priority (rarely opened).
- [x] ~~Bluetooth tile position on other PCs~~: solved 2026-12-04, the tile is found by name, no position rules.
- [x] ~~Stealth ON reports "failed" too early~~: fixed 2026-12-04 11:12 (v2026.12.04.1112), it keeps trying for 45 s
  and says "Waiting for <phone> to get ready..." meanwhile. Not yet seen in a real Stealth ON.
- [x] ~~"Update tile disguise" after every app update~~: fixed 2026-12-04, compares a disguise-only fingerprint.
- [ ] **Tests left after the 2026-12-04 session** (docs/TEST-REPORT.md), postponed:
  - ~~Uninstall / clean up end to end, then reinstall + first Stealth ON~~: done 2026-12-07 (PASS: everything
    removed except our mod DLL, still loaded in ShellExperienceHost; fixed, see below. First Stealth ON: No =
    "declined, nothing was changed", Stealth stays OFF; Yes = setup + connected; Internet lock works)
  - ~~Uninstall that also removes Windhawk~~: done 2026-12-07/08 (PASS after fixes). Found and fixed:
    - uninstall left our mod DLL behind (in use): now disables the mod first, restarts the shell processes that had
      it loaded if needed, else Windows deletes it at the next restart
    - command-line uninstall left the tray running (from the deleted folder, which then couldn't be removed): it
      now closes the tray first
    - reinstalling Windhawk once hung for hours (`Start-Process -Wait` on its installer): now waits for the
      installer itself, 20 minutes at most. The retry installed it in 90 s
    - with the user's other mods kept, their shared `libc++.whl` / `libunwind.whl` were loaded, so the setup
      failed copying over them: now keeps the existing copy
    - the user's other mods (kept data) came back and load after the Windhawk reinstall
  - **Full retest 2026-12-08 00:20-00:48, installed like a GitHub download (no prebuilt mod DLLs): all PASS.**
    - Test 3 (uninstall, keep Windhawk, from the command line with the tray running): tray closed, everything
      removed, our mod DLL deleted at once, the user's mods and Windhawk untouched
    - Test 4 (fresh install + first Stealth ON): No = declined message, Stealth OFF; Yes = mod compiled from
      scratch in 40 s, connected, Internet True; Internet lock / unlock OK
    - Test 5 (uninstall with Windhawk) found 3 more problems, fixed and retested:
      - Windhawk's uninstaller once left its service running and windhawk.exe in use (3-minute wait, then
        failure): Windhawk is now stopped first, and anything its uninstaller leaves is removed by us
      - stopping a service already marked for deletion threw: caught
      - "delete at the next restart" never worked: PowerShell passed `$null` as "" to MoveFileEx; now
        `[NullString]::Value`. Windhawk's engine DLLs, still loaded in running programs after its uninstaller,
        are now queued (seen in PendingFileRenameOperations)
      - final run: uninstall with Windhawk in 24 s, nothing left except the queued engine files
    - Test 5b (reinstall + Stealth ON, Windhawk reinstalled from GitHub): 90 s install, compiled, connected
    - After a restart (2026-12-08 00:50) the queued Windhawk files and folder were gone; the user's mod data kept
  - Fresh-PC first run: no phone chosen yet / no paired phone (needs a second PC or unpairing the phone)
  - ~~Start with Windows after a reboot~~: done 2026-12-05 (with Silent mode, PASS)
- [x] ~~Watch a real Stealth ON with a slow phone~~: seen 2026-12-04 21:25 (tethering off): waits, retries, then a clear message.
- [ ] **Unpaired phone may still be offered**: `Get-NapPhones` uses `Get-PnpDevice` without `-PresentOnly`, so a phone
  removed from Bluetooth may still be listed and "Saved phone is no longer paired" never triggers. Needs a test with
  an unpaired phone before changing (Bluetooth-off devices must still be found).
- [ ] **Screen readers still see the real state** (UI Automation): the Bluetooth switch reports "On" and device rows
  "State Connected" (docs/TEST-REPORT.md, finding 3). Minor; user: fine as is.
- [ ] Setup said "Prebuilt ... is blocked by Smart App Control" for a build SAC allowed minutes before (2026-12-05
  00:46), then compiled a new one (30 s, worked). Likely the freshly copied file was still being scanned (seen in
  testing: LoadLibrary error 126 for a few minutes). Log the error code and retry the prebuilt briefly
  (Wait-SacAllowsDll) before compiling. Changes the disguise fingerprint, so bundle it with the next disguise change.
- [ ] Hardware and connection properties: the **Copy** button still copies the Bluetooth adapter's details. User: fine as is.
- [ ] Elevated runs compile the C# parts with Add-Type, which uses the user's TEMP folder. Low risk (short window),
  but the elevated tasks could load precompiled types instead.
- [x] **Silent mode**: built and fully tested 2026-12-05 with the user, incl. the new Exit and a real reboot (docs/TEST-REPORT.md).
- [x] **Updates**: built 2026-12-06 (signed GitHub releases, daily check, no admin). Tested with a fake local
  release and the command line. Still to click once for real: tray menu > Updates > Install update, with the first
  real release after v1.0.
- [ ] **No "Set up tile disguise" menu item any more** (2026-12-06): the first Stealth ON does the setup, an update that
  changes the disguise does it in the same click. Not tested yet with a real prompt (needs a PC without the setup,
  or the next disguise change). With the next disguise change, also fix the log text in `Set-TileDisguise`
  ("menu: Set up tile disguise...").
- [ ] **Discuss: auto-reconnect cooldowns** (user, 2026-12-05, discuss later, don't change yet). Today 30 s after a drop,
  then 20 s, 1, 2, 4 min, then every 5 min (`Get-ReconnectWait`). In the Silent mode test, tethering came back on but
  the reconnect waited ~4 min for the next retry.
