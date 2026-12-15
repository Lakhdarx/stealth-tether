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
- [x] **Command line `on` / `off` while the tray runs** (seen 2026-12-07, older than the Internet lock): the tray's
  auto-reconnect can reconnect the phone in the middle of a command-line Stealth OFF (it still sees Stealth ON
  until the very end), so the phone stays connected afterwards. The tray's own ON/OFF is not affected (busy flag).
  **Fixed 2026-12-08 (v2026.12.08.1249), not yet tested with the phone:** a shared lock (named mutex
  `Local\StealthTetherWork`) around command-line `on` / `off` / `lock` / `unlock`, the tray's menu actions, its
  auto-reconnect and the dark/light re-apply. The command line waits for the tray (3 min at most); the tray skips
  auto-reconnect while the command line works, and reads the config again once it holds the lock. Lock tested
  across processes (free, held 8 s = command line waited 6 s, holder died = lock freed). Still to do with the
  phone: Stealth ON from the tray, drop the link, then `off` from the command line; the phone must stay disconnected.
  **Tested with the phone 2026-12-15: PASS** (see the main-PC retest below).

- [x] **First-run test on a second PC (2026-12-15, release 1.1.1)**: install, no phone, pick phone, setup No/Yes,
  connect, lock/unlock, Stealth OFF, uninstall all worked. Smart App Control was off there; Quick Settings tile and a
  real reboot not checked. Findings:
  - [x] P1 README "Run with PowerShell" fails on a default Windows (scripts blocked): README now gives the
    `powershell -ExecutionPolicy Bypass -File ...` line (no release needed)
  - [x] P2 **auto-reconnect hung ~7 min** on a Windows "Bluetooth Personal Area Network: An unexpected error
    occurred" box (phone tethering off); the connect waits until someone clicks OK. Fixed: while the menu command
    runs, a watcher closes any dialog box of the tray's thread and keeps its text; the connect then fails at once
    with that text (and retries as before). Tested with a look-alike box (closed in 2 s, text kept); **not yet with
    the phone's tethering off**
  - [x] P3 **Settings > Home "Bluetooth devices" card** shows the phone "Connected, using Personal Area Network" and
    its battery %; the Bluetooth page shows the battery % too. Fixed from the laptop's XAML tree (UWPSpy, Windows
    26200): the battery sits in the row's InlineContentPresenter (whose own Visibility the row's visual states set
    back), so the ContentControl inside is hidden; same on the Bluetooth page card and the Devices list; that card's
    hover tooltip ("<phone> / Connected, using Personal Area Network") now reads "Bluetooth is turned off" like with
    Bluetooth really off. Laptop test 4: PASS on all three pages
  - [x] P4/P6 setup popup said "up to 2 minutes" (took 4 min 48 s) and didn't say Settings gets closed: fixed text
  - [x] P5 big blue admin PowerShell window during setup: now hidden, progress bars off (faster downloads).
    Not yet seen with a real prompt
  - [x] P7 CLI `lock` didn't tick the Internet lock setting, so the shortcut couldn't unlock: it does now (refuses
    while Stealth is OFF); a running tray registers the shortcut within 5 s. Tray side not yet run
  - [x] P8 uninstall with Windhawk left `HKLM\SOFTWARE\Windhawk` (+ WOW6432Node): also removed now; if the still
    loaded engine writes it again, a one-time SYSTEM startup task deletes it and itself (dry run tested; a real
    uninstall + restart still to do). The leftover engine DLL is the known delete-at-restart
  - [x] P10 CLI errors printed a raw PowerShell error and weren't logged: now one line + log, exit 1
  - P9 (elevated log lines missing) and the leftover log.txt: confirmed a test-setup artifact (laptop test 3): the
    tester started the tray from its own MSIX-packaged shell, so the tray's log went to a redirected copy
  - #2 below (unpaired phone still offered): not reproduced, unpairing removed every PnP entry there
  - **Retest on the main PC 2026-12-15 (v2026.12.15.1737)**: update setup with one Yes, no console window, kept the
    mod build (PASS); #1 command-line OFF right after a drop (tray didn't reconnect) and while the tray was
    reconnecting (command line waited 4 s, then OFF; phone stayed disconnected) (PASS); P7 untick -> shortcut freed,
    CLI `lock` -> tray registered it again within 8 s; `lock` waited for a tray reconnect (PASS); P2: tethering off
    gave no error box on this PC (normal 25 s timeouts), so the fix is only proven with the look-alike box; P3: the
    Home card here is clean (Windows 26300, phone battery not reported). P2, P3, P8 and a fresh setup go to a second
    laptop test (package in Documents\stealth-tether-laptop-test)
  - **Laptop tests 2-4 (2026-12-15, Windows 26200, Smart App Control off)**: README install line, setup with a hidden
    admin window (3-6 min, popup now says "up to 6 minutes"), CLI `lock` while OFF = one clean line + exit 1 (PASS).
    Found and fixed: N1 the tray's lock/unlock (shortcut, menu) failed with "Cannot convert System.Threading.Mutex to
    Boolean" (the work-lock variable `$lock` shadowed `$setLock`'s `$Lock` parameter; renamed `$workLock`), retested
    PASS on the main PC; N4 the Windhawk key came back later than the 3 s check, so the cleanup task is now always
    registered, and it ran only on AC power (default task settings) so it now allows batteries: test 4 on battery,
    after a restart nothing left (PASS). P2's error box didn't appear on the laptop either (5 failed tries ended
    cleanly in ~35 s each, backoff OK, reconnected once tethering was back)
  - [ ] Minor giveaways left (laptop test 4): Devices list row "Connect a new device to <PC name>" with an enabled
    "Add device" (real Bluetooth off: just "Add device"); UI Automation names still say "Battery 40%, State
    Connected" (screen readers only); Swift Pair switch drawn Off (check what real Bluetooth off draws)
  - [x] Found in the main PC's log (2026-12-12): after 28 failed auto-reconnects in a row, `Get-ReconnectWait`
    overflowed ([Math]::Min int overload), so every timer tick failed and auto-reconnect stopped for good. Exponent
    capped; values checked 0..1000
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
- [x] (done 2026-12-15: a fresh copy of a prebuilt build gets ~40 s before compiling, error codes logged)
  Setup said "Prebuilt ... is blocked by Smart App Control" for a build SAC allowed minutes before (2026-12-05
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
- [x] **No "Set up tile disguise" menu item any more** (2026-12-06; tested with real prompts 2026-12-08 and on the
  second PC 2026-12-15, log text already fixed): the first Stealth ON does the setup, an update that
  changes the disguise does it in the same click. Not tested yet with a real prompt (needs a PC without the setup,
  or the next disguise change). With the next disguise change, also fix the log text in `Set-TileDisguise`
  ("menu: Set up tile disguise...").
- [ ] **Discuss: auto-reconnect cooldowns** (user, 2026-12-05, discuss later, don't change yet). Today 30 s after a drop,
  then 20 s, 1, 2, 4 min, then every 5 min (`Get-ReconnectWait`). In the Silent mode test, tethering came back on but
  the reconnect waited ~4 min for the next retry.
