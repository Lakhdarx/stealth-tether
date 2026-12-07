# Decisions

| Date | Decision | Why |
|---|---|---|
| 2026-12-03 | ~~Use airplane mode + Bluetooth re-enabled, instead of faking the network icon~~ (dropped 2026-12-05) | Windows allows Bluetooth on during airplane mode, and the taskbar then shows the airplane icon |
| 2026-12-03 | ~~Taskbar part needs no work~~ (then hidden by `*NdisDeviceType`, see below) | User tested: airplane icon shows even while connected over Bluetooth |
| 2026-12-03 | Bluetooth tile must look **OFF** (not hidden) | User's choice |
| 2026-12-03 | Connecting must be one click, no Settings | User's choice. Desktop shortcut first, tray app later |
| 2026-12-03 | Everything must be reversible, ideally one on/off switch | User's choice |
| 2026-12-03 | End product = one portable tray app (single exe) | User wants to copy it to other PCs easily |
| 2026-12-03 | Phone identified by its Bluetooth address, picked on first run from paired devices that can share internet | Names can change; the address doesn't. Pairing is per-PC, so it can't be baked into the exe |
| 2026-12-03 | ~~C# / .NET single-file exe~~ (replaced, see next row) | Was: runs on other PCs with nothing installed |
| 2026-12-03 (night) | **App = one PowerShell file (`StealthTether.ps1`) with the C# parts embedded**, compiled in memory at start | Smart App Control is ON and blocks unsigned exes. Turning SAC off is permanent, so not an option without the user. Scripts made on the PC run fine. Still one file, still nothing to install |
| 2026-12-03 (night) | Launch through `conhost.exe --headless powershell.exe ...` shortcut | No console window flashing |
| 2026-12-03 (night) | Radios: airplane via IRadioManager COM (C#), Wi-Fi/Bluetooth via WinRT from PowerShell | Add-Type can't reference WinRT metadata; PowerShell can use WinRT directly |
| 2026-12-03 (night) | Connect method A1 (Devices and Printers menu from code) chosen first | Menu readable from code on this build; "Disconnect from device network" present |
| 2026-12-03 (night) | Windhawk NOT installed overnight | Downloading/installing software needs the user's OK. The app has a hook for it; it's skipped until installed |

| 2026-12-03 | Install Windhawk (with the user's OK) for the tile disguise | Windows has no setting to restyle Quick Settings |
| 2026-12-03 | Hide the Bluetooth network with `*NdisDeviceType = 1` during Stealth ON | Only way found to make the taskbar tooltip show no connection |
| 2026-12-04 | Ship our own copy of the Notification Center Styler with a `[has:]` matcher | The ">" and label of the tile can only be found through their parent slot; matching by position breaks on PCs with other tiles |
| 2026-12-04 | No position-based tile rules at all | A wrong position would disguise and freeze a different tile |
| 2026-12-04 | Open source (GPL-3.0), private GitHub repo for now | The embedded mod is GPL-3.0; the user wants change tracking |
| 2026-12-07 | Internet lock instead of a browsers-only "browser lock": unbind TCP/IP from the phone adapter while locked | A per-browser firewall block shows "Your Internet access is blocked" in Chromium (checked in its source); only a real "no internet" gives every browser its normal offline page. User OK'd that all phone internet pauses, not just browsers |
| 2026-12-07 | Internet lock: one shortcut locks and unlocks, no password; changeable (default Ctrl + Alt + Shift + L) | User's choice: simpler than a secret `word.localhost` address. The default is public, so it can be changed |
| 2026-12-05 | Stealth no longer switches airplane mode on | With the Bluetooth network hidden the taskbar already shows "No internet access"; Wi-Fi is left as the user had it |

## Answered questions
- The "Access point" shell verb still exists on build 26300 (needs ~20 s after Bluetooth turns on).
- Windhawk + the styler mod work on build 26300's Quick Settings.
- The Bluetooth tile shows the phone name when connected, so the label is forced to "Bluetooth".
