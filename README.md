# Stealth Tether

Use your phone's internet over **Bluetooth tethering** on Windows 11 while Windows **looks offline**.

One click in the tray and:

| | Really | Looks like |
|---|---|---|
| Bluetooth | ON, connected to your phone | **OFF**, everywhere Windows shows it (Quick Settings, Settings, tray) |
| Internet | working, through the phone | **offline**: "No internet access" in the taskbar, no network listed |

Another click puts everything back the way it was.

> Only what's **shown** changes. Websites still see you online. Some apps that ask Windows "am I online?" may think
> you are offline (browsers work fine).

## What looks offline (Stealth ON)
| Where | Normally shows | With Stealth ON |
|---|---|---|
| Taskbar network icon + tooltip | "Bluetooth Network Connection, Internet access" | no connection, "No internet access" |
| Bluetooth icon near the clock | Bluetooth icon | hidden |
| Quick Settings > Bluetooth tile | blue (on), phone name | grey (off), label "Bluetooth"; the tile and its ">" ignore clicks, so you can't cut your own internet by accident. Found by name, so it works wherever the tile is, on any page |
| Settings > Bluetooth & devices (+ "View more devices") | switch On, "<phone> Connected, using Personal Area Network", green dots | exactly like real Bluetooth off: switch Off (ignores clicks and the keyboard), "Bluetooth is turned off" on every Bluetooth device, no green dots, Connect buttons greyed. Non-Bluetooth devices are left alone |
| Settings > Home, "Bluetooth devices" card | Connected | "Bluetooth is turned off" |
| Settings > Network & internet | Bluetooth connection | not listed |
| Settings > Network & internet > Advanced network settings | "Bluetooth Network Connection" adapter | not listed |
| ... > Hardware and connection properties | a Bluetooth adapter block (MAC, IP, DNS) | not listed |

Still shows the connection (not done, see [docs/TODO.md](docs/TODO.md)): **Task Manager > Performance** ("Bluetooth
PAN"), **Control Panel > Network Connections**, the **Copy** button on Hardware and connection properties, and screen
readers / UI Automation (they read the real state).

Airplane mode and Wi-Fi are **not touched**: Wi-Fi stays as you had it. If Wi-Fi is connected to a network, Windows
shows that (honestly) as usual.

## Features
- **One-click tray app**: left-click toggles Stealth ON/OFF; the icon color shows the state
  (grey = off, green = on + internet OK, yellow = working, red = on but phone link down).
- **Status popups** above the tray tell you each step ("Connecting to <phone>...", "Waiting for <phone> to get
  ready...") and, in plain words, what to do if something fails.
- **Finds your phone automatically**: any paired phone that can share internet (Bluetooth NAP).
  Right after Bluetooth turns on a phone needs ~20 s before it accepts a connection, so Stealth ON keeps trying for
  up to 45 s.
- **Auto-reconnect** (on by default): if the phone link drops it reconnects by itself (first try after ~30 s, then
  20 s, 1, 2, 4 min, then every 5 min). If Bluetooth gets switched off it switches it back on. Only the second
  failure shows a message; after that it keeps trying quietly (red icon), so a phone with tethering off doesn't
  cause a popup every minute.
- **Silent mode (no popups)** (optional): while Stealth is ON, no tray icon and no popups at all; auto-reconnect
  keeps working quietly. Stealth ON still shows its usual popups, then a short "Silent mode on" note, then everything
  disappears. **Ctrl + Alt + Shift + S** shows the icon again (press again to hide it), and so does opening Stealth
  Tether again from the Desktop or Start menu. With Start with Windows, the app starts already hidden after a
  restart. Popups come back with Stealth OFF or when you untick Silent mode.
- **Updates** (on by default): once a day the app checks GitHub for a new release and tells you once ("Update
  available"). Nothing installs by itself: tray menu > **Updates** > **Install update** downloads it, checks that it
  is signed by Stealth Tether (a file that isn't signed with the project's key is refused), replaces the app and
  restarts it (Stealth stays as it is). No admin needed. If the new version also changes the tile disguise, it then
  asks "Update the disguise now?" (one Windows prompt).
- **Remembers and restores** Wi-Fi, Bluetooth, the Bluetooth tray icon and the phone link exactly as they were.
- **Portable**: one PowerShell file, nothing to compile on the target PC; no unsigned .exe, so Smart App Control
  (which stays ON) doesn't block it.
- **Fully reversible**: Uninstall / clean up removes everything it added ([UNDO.md](UNDO.md)).

## Requirements
- Windows 11 (tested on build 26300, English UI, dark and light mode, any accent color; see
  [docs/TODO.md](docs/TODO.md) for other languages)
- A phone with **Bluetooth tethering**, paired with the PC once
- For the disguise (Quick Settings and Settings): [Windhawk](https://windhawk.net) (the app offers to install it)
  and one admin prompt for the one-time setup

## Install
1. Build it (see below) or download `StealthTether.ps1` from a release.
   If it came from the internet: right-click > Properties > tick **Unblock**.
2. Turn on Bluetooth tethering on the phone and pair it with the PC (Windows Bluetooth settings).
3. Right-click `StealthTether.ps1` > **Run with PowerShell**. It installs itself for your user
   (`%LOCALAPPDATA%\StealthTether`), adds Desktop and Start menu shortcuts, and starts the tray icon.
4. Tray menu > **Set up tile disguise...** (installs Windhawk if needed; one Windows prompt).
   After an app update that changes the disguise, the app asks to update it, and the menu says
   **Update tile disguise...** until you do (one prompt again).

Later versions come through the app itself (tray menu > **Updates**); no need to download them again.

**Update vs. Set up tile disguise**: *Update* replaces the app in your user folder (no admin). *Set up tile
disguise* is the admin part: Windhawk + our mod, the protected copy in Program Files and the two scheduled tasks that
let Stealth ON/OFF work without prompts. You need it once; an update only asks for it again when the disguise itself
changed.

## Tray menu
| Item | What it does |
|---|---|
| Stealth ON / Stealth OFF | same as left-clicking the icon |
| Choose phone... | pick another paired phone |
| Auto-reconnect | reconnect by itself when the phone link drops |
| Start with Windows | start the tray icon at sign-in |
| Silent mode (no popups) | hide the icon and every popup while Stealth is ON (see Features) |
| Set up / Update tile disguise... | one-time admin setup of the disguise (Windhawk, mod, scheduled tasks; one Windows prompt) |
| Updates | **Check for updates now** / **Install update** (when one is found), **Check automatically (once a day)**, and this version's number |
| Open log | `%APPDATA%\StealthTether\log.txt` |
| Uninstall / clean up... | turns Stealth OFF, removes everything (one prompt), optionally Windhawk too |
| Exit | turns everything off and closes the app. While Stealth is ON it asks first ("Turn off and exit" / Cancel), then turns Stealth OFF (everything back to how it was) and closes. To keep Stealth running without the icon, use Silent mode instead |

Command line: `powershell -ExecutionPolicy Bypass -File StealthTether.ps1 [tray|on|off|status|phones|install|update|uninstall]`
(`update` installs the newest signed release; a running tray icon restarts into it by itself)

## How it works (short)
- **Radios**: Wi-Fi/Bluetooth through WinRT.
- **Connecting**: the phone's "Connect using > Access point" command from the classic Devices and Printers folder,
  invoked from code (no Settings window).
- **Looking offline**: during Stealth ON the Bluetooth network adapter is marked as an "endpoint device"
  (`*NdisDeviceType = 1`), so Windows' network UI ignores it while traffic still flows. That alone makes the
  taskbar show no connection (airplane mode was used until 2026-12-05 and turned out not to be needed).
- **Disguise**: our own copy of a Windhawk styler mod restyles Quick Settings and the Settings app so Bluetooth looks
  off and the Bluetooth adapter isn't listed. See [docs/TILE-DISGUISE.md](docs/TILE-DISGUISE.md).
- **No prompts day to day**: the one-time setup creates two scheduled tasks; Stealth ON/OFF just start them.

More: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) · [DECISIONS.md](DECISIONS.md) · [UNDO.md](UNDO.md) ·
[docs/TODO.md](docs/TODO.md) · [docs/TEST-REPORT.md](docs/TEST-REPORT.md) · [docs/IDEAS.md](docs/IDEAS.md)

## Build and develop
- Edit the files in `src\`, then run `.\build.ps1`. It writes the single file `dist\StealthTether.ps1`
  (C# sources embedded and compiled in memory at start, plus the mod source) and checks the syntax.
- `.\StealthTether.dev.ps1 [status|phones|on|off|tray]` runs straight from `src\`.
- `tools\`: test and research scripts (results go to `test-results\`, which git ignores). See
  [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

| Path | What |
|---|---|
| `src\Core.ps1`, `src\*.cs` | radios, phone discovery, connect/disconnect, status popup |
| `src\Disguise.ps1` | Windhawk + disguise rules + network-list hiding (admin parts) |
| `src\Update.ps1` | update check, download, signature check |
| `src\App.ps1` | tray app, Stealth ON/OFF, auto-reconnect, install/uninstall |
| `src\mod\stealth-tether-styler.wh.cpp` | our Windhawk mod |
| `tools\publish-release.ps1` | build + sign + publish a release (needs the private signing key) |

## Limits
- The disguise depends on Windhawk and on Windows' internal layouts; a Windows update can break parts of it (they
  then simply look normal again).
- English Windows only for now.
- Dark and light mode both work, also when you switch while Stealth is ON (the colors follow within ~10 s).
  High-contrast themes are not supported (the disguise would look wrong there).

## License and credits
GPL-3.0 ([LICENSE](LICENSE)).
`src/mod/stealth-tether-styler.wh.cpp` is based on
[Windows 11 Notification Center Styler](https://github.com/ramensoftware/windhawk-mods) 1.8 by m417z (GPL-3.0),
with additions (the `[has:]` and `[after:]` matchers, re-checks for late properties, Settings app support).
[Windhawk](https://windhawk.net) is by Ramen Software.
