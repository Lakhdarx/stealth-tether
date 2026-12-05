# To do

- [ ] **French / non-English Windows** (postponed: needs a French PC to test). English-only today:
  - Devices and Printers menu texts: "Connect using > Access point", "Disconnect from device network" (Core.ps1)
  - PAN adapter description "*Personal Area Network*" (Core.ps1, Disguise.ps1)
  - Settings page disguise: status texts ("Connected", "Not connected", "Bluetooth is turned off", ...), "Connect"
  - Disguise: tile names `AutomationProperties.Name=Bluetooth` and the label text "Bluetooth" (disguise-styles.json)
- [ ] **Light mode** (all work so far was tuned in dark mode). Rework and test everything in light mode: the Quick
  Settings tile (the user says it differs in light mode) and the Settings page disguise (switch colors: light values are Windows' standard ones, untested).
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
  - Uninstall / clean up end to end (only code-reviewed so far), then reinstall + "Set up tile disguise"
  - Uninstall that also removes Windhawk
  - Fresh-PC first run: no phone chosen yet / no paired phone (needs a second PC or unpairing the phone)
  - Start with Windows after a reboot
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
- [ ] **Silent mode** (built and tested 2026-12-05, docs/TEST-REPORT.md): user tested Exit > Cancel and unticking
  Silent mode. Still to try: the new Exit (turns Stealth OFF, then closes) and a real reboot with Start with Windows.
- [ ] **Discuss: auto-reconnect cooldowns** (user, 2026-12-05, discuss later, don't change yet). Today 30 s after a drop,
  then 20 s, 1, 2, 4 min, then every 5 min (`Get-ReconnectWait`). In the Silent mode test, tethering came back on but
  the reconnect waited ~4 min for the next retry.
