# How to undo everything

**Easiest:** right-click the tray icon > **Uninstall / clean up...**
- Turns Stealth OFF and restores your settings, then (one Windows prompt) removes the Quick Settings disguise,
  the network hiding, the scheduled tasks and `C:\Program Files\StealthTether`, then the shortcuts,
  start-with-Windows, settings, log and the installed copy.
- A second question asks whether to **also uninstall Windhawk** (it lists any other Windhawk mods first).
  Yes = Windhawk's own uninstaller runs silently; if it had no other mods, its leftover data is deleted too.
- If the Windows prompt is declined or the admin part fails, it **stops** and says why (nothing half-removed).

Or from a terminal: `powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\StealthTether\StealthTether.ps1" uninstall`
(`uninstall-all` = also Windhawk).

## Everything the app touches

| Change | Where | How to undo by hand |
|---|---|---|
| Installed copy of the app (+ `StealthTether.ps1.previous`, kept by an update) | `%LOCALAPPDATA%\StealthTether\` | Delete the folder |
| Shortcuts | Desktop + Start menu "Stealth Tether.lnk" | Delete them |
| Start with Windows (only if ticked) | Startup folder "Stealth Tether.lnk" (`shell:startup`) | Delete it, or untick in the menu |
| Settings + log | `%APPDATA%\StealthTether\` (config.json, log.txt) | Delete the folder |
| Wi-Fi / Bluetooth during Stealth ON | Windows radio settings | Stealth OFF restores what was saved; or use Quick Settings |
| Phone connection | Bluetooth PAN | Stealth OFF disconnects it if it wasn't connected before |
| Bluetooth tray icon hidden during Stealth ON | `HKCU\Control Panel\Bluetooth` value `Notification Area Icon` (1 = show) | Stealth OFF restores it; or Settings > Bluetooth & devices > Devices > "Show Bluetooth icon in the notification area" |
| Windhawk app (if the app installed it) | `C:\Program Files\Windhawk`, `C:\ProgramData\Windhawk`, `HKLM\SOFTWARE\Windhawk` | Uninstall (answer Yes to "Also uninstall Windhawk?"), or Settings > Apps > Windhawk > Uninstall |
| Tile disguise: styler mod registration + DLL | `HKLM\SOFTWARE\Windhawk\Engine\Mods\stealth-tether-styler`, `C:\ProgramData\Windhawk\Engine\Mods\64\stealth-tether-styler_*.dll`, `C:\ProgramData\Windhawk\ModsSource\stealth-tether-styler.wh.cpp` | `StealthTether.ps1 remove-disguise` (admin), or remove the mod in Windhawk |
| Prebuilt mod DLL (optional, speeds up setup) | `%LOCALAPPDATA%\StealthTether\prebuilt\` | Deleted with the installed copy's folder |
| Tile disguise: protected app copy | `C:\Program Files\StealthTether\` | same |
| Bluetooth network hidden from the network list during Stealth ON | `HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}\<nnnn>` (the "Bluetooth Device (Personal Area Network)" one) value `*NdisDeviceType` = 1 | Stealth OFF removes it; or delete the value as admin and restart the adapter (`tools\test-hide-pan.ps1 off`) |
| Tile disguise: scheduled tasks | Task Scheduler > `\StealthTether\Disguise On` / `Disguise Off` / `Internet Lock` / `Internet Unlock` | same |
| Internet lock (only while locked) | TCP/IPv4 and IPv6 unbound from "Bluetooth Network Connection" (adapter properties), list in `C:\Program Files\StealthTether\internet-lock.json` | Unlock (shortcut or menu), Stealth OFF or Uninstall; or by hand: Control Panel > Network Connections > Bluetooth Network Connection > Properties > tick "Internet Protocol Version 4" and "Version 6" |

## Not changed
- Smart App Control: untouched (still ON)
- Execution policy: untouched (the shortcut uses `-ExecutionPolicy Bypass` for that one process only)
- Updates: only download from GitHub (once a day, or when you click) and replace the installed copy; no admin
- Admin rights are only used by the Windhawk installer and the one-time tile disguise setup (each with a Windows prompt)
