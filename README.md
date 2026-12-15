# Stealth Tether

Use your phone's internet over **Bluetooth tethering** on Windows 11 while Windows **looks offline**.

| | Really | Looks like |
|---|---|---|
| Bluetooth | ON, connected to your phone | **OFF**, everywhere Windows shows it (Quick Settings, Settings, tray) |
| Internet | working, through the phone | **offline**: "No internet access" in the taskbar, no network listed |

One click on the tray icon turns it on, another puts everything back the way it was.

> Only what's **shown** changes. Websites still see you online. Some apps that ask Windows "am I online?" may think
> you are offline (browsers work fine).

## Install (5 minutes)
You need: **Windows 11** (English) and a **phone that can share its internet over Bluetooth** ("Bluetooth
tethering"; tested with an Android phone).

1. **Download** `StealthTether.ps1` from the [latest release](https://github.com/Lakhdarx/stealth-tether/releases/latest)
   (under *Assets*; you don't need the `.sig` file).
2. **Pair your phone** with the PC once (Windows Settings > Bluetooth & devices > Add device), then on the phone
   turn on **Bluetooth tethering** (on Samsung: Settings > Connections > Mobile Hotspot and Tethering).
3. **Run it**: open the Start menu, type `PowerShell`, open **Windows PowerShell**, paste this line and press
   **Enter**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\Downloads\StealthTether.ps1"
   ```
   (If you saved the file somewhere else, change the path. Right-click > *Run with PowerShell* doesn't work on a
   standard Windows, which blocks scripts by default; this line allows it for this one run only.)
   It installs itself, puts **Stealth Tether** on your Desktop and in the Start menu, and a grey dot appears in the
   tray near the clock (maybe under the **^** arrow). You can close the PowerShell window.
4. **Turn it on**: left-click the grey dot. The first time only, Windows asks for permission: click **Yes** and
   wait up to 6 minutes while it sets itself up (it installs [Windhawk](https://windhawk.net), which does the
   "looks off" part; a Settings window you have open gets closed). The dot turns **green** when you're online
   through the phone.

That's it. From now on, one click on the dot turns Stealth ON or OFF, with no more Windows prompts.
New versions: the app lets you know, then tray menu > **Updates** > **Install update** (one click).

You can delete the downloaded file afterwards; the app runs from its own copy.

## Using it
- **Left-click** the dot: Stealth ON / OFF.
- **Dot color**: grey = off, green = on and online, yellow = working, red = on but the phone link is down
  (it reconnects by itself).
- Small **popups** above the tray tell you what's happening and, if something fails, what to do.
- **Right-click** the dot for the menu:

| Item | What it does |
|---|---|
| Stealth ON / Stealth OFF | same as left-clicking the dot |
| Reconnect now | connect to the phone again right away |
| Choose phone... | pick another paired phone |
| Auto-reconnect | reconnect by itself when the phone link drops (on by default) |
| Start with Windows | start Stealth Tether when you sign in |
| Silent mode (no popups) | while Stealth is ON: no dot and no popups at all (see below) |
| Internet lock | lock the internet while Stealth is ON (see below); lock / unlock now; change the shortcut |
| Updates | check for a new version / install it, check automatically once a day, this version's number |
| Open log | what the app did, for troubleshooting |
| Uninstall / clean up... | turns Stealth OFF and removes everything the app added |
| Exit | turns Stealth OFF (everything back to normal) and closes the app |

## Features
- **One click** ON/OFF; Wi-Fi, Bluetooth and the phone link are put back exactly as they were.
- **Finds your phone** by itself: any paired phone that can share internet over Bluetooth.
- **Auto-reconnect**: if the phone link drops, it reconnects quietly; if Bluetooth gets switched off, it switches it
  back on.
- **Silent mode**: no tray dot and no popups while Stealth is ON. **Ctrl + Alt + Shift + S** shows the dot again
  (press again to hide it), and so does opening Stealth Tether from the Desktop or Start menu. Works with
  Start with Windows too.
- **Internet lock** (off by default): while Stealth is ON, the internet through the phone is paused, so anyone who
  opens a browser gets its normal "No internet" page, matching the taskbar. **Ctrl + Alt + Shift + L** unlocks it
  (press again to lock); pick your own shortcut in the menu. Stealth OFF always unlocks.
- **Dark and light mode**, any accent color; switching while Stealth is ON is followed within seconds.
- **Safe to remove**: Uninstall takes everything away again ([UNDO.md](UNDO.md)).
- **One small script**, no .exe: works with Smart App Control left ON.

## What looks offline
| Where | Normally shows | With Stealth ON |
|---|---|---|
| Taskbar network icon + tooltip | "Bluetooth Network Connection, Internet access" | no connection, "No internet access" |
| Bluetooth icon near the clock | Bluetooth icon | hidden |
| Quick Settings > Bluetooth tile | blue (on), phone name | grey (off), "Bluetooth"; clicking it does nothing, so you can't cut your own internet by accident |
| Settings > Bluetooth & devices | switch On, phone "Connected" | switch Off, "Bluetooth is turned off" on every Bluetooth device |
| Settings > Home, "Bluetooth devices" card | Connected | "Bluetooth is turned off" |
| Settings > Network & internet (+ Advanced network settings, Hardware and connection properties) | Bluetooth connection / adapter | not listed |

Wi-Fi and airplane mode are **not touched**: if Wi-Fi is connected, Windows shows that as usual.

Still shows the connection: **Task Manager > Performance** ("Bluetooth PAN"), **Control Panel > Network
Connections**, the **Copy** button in Hardware and connection properties, and screen readers.

## Troubleshooting
- **"Couldn't connect to <phone>"**: on the phone, turn on Bluetooth **and** Bluetooth tethering (turning Bluetooth
  off also turns tethering off). Right after Bluetooth comes on, a phone needs about 20 s before it accepts a
  connection; the app keeps trying.
- **Connected but no internet**: check mobile data on the phone.
- **Can't find the dot**: open Stealth Tether from the Desktop or Start menu; in Silent mode press
  **Ctrl + Alt + Shift + S**.
- **Clicked No on the Windows prompt**: nothing was changed; click the dot again to retry.
- Anything else: tray menu > **Open log**.

## Limits
- English Windows 11 only for now.
- The "looks off" part depends on Windhawk and on how Windows draws its screens; a Windows update can break parts of
  it (they then simply look normal again).
- High-contrast themes are not supported.

## For developers
- How it works: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) and [docs/TILE-DISGUISE.md](docs/TILE-DISGUISE.md).
  In short: the phone is connected with Windows' own "Connect using > Access point" command; the Bluetooth network
  adapter is marked as an "endpoint device" (`*NdisDeviceType = 1`) so Windows' network UI ignores it while traffic
  still flows; our Windhawk mod restyles Quick Settings and Settings; two scheduled tasks (created once, admin) let
  Stealth ON/OFF do the admin parts without prompts.
- Build: edit `src\`, run `.\build.ps1` (writes the single file `dist\StealthTether.ps1`).
  `.\StealthTether.dev.ps1 [status|phones|on|off|tray]` runs straight from `src\`. Releases are signed:
  [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
- Command line: `powershell -ExecutionPolicy Bypass -File StealthTether.ps1 [tray|on|off|status|phones|lock|unlock|install|update|uninstall]`
- More: [DECISIONS.md](DECISIONS.md) · [docs/TODO.md](docs/TODO.md) · [docs/TEST-REPORT.md](docs/TEST-REPORT.md) ·
  [docs/IDEAS.md](docs/IDEAS.md)

| Path | What |
|---|---|
| `src\Core.ps1`, `src\*.cs` | radios, phone discovery, connect/disconnect, status popup |
| `src\Disguise.ps1` | Windhawk + disguise rules + network-list hiding (admin parts) |
| `src\Update.ps1` | update check, download, signature check |
| `src\App.ps1` | tray app, Stealth ON/OFF, auto-reconnect, install/uninstall |
| `src\mod\stealth-tether-styler.wh.cpp` | our Windhawk mod |
| `tools\` | test scripts, `publish-release.ps1` (build + sign + publish) |

## License and credits
GPL-3.0 ([LICENSE](LICENSE)).
`src/mod/stealth-tether-styler.wh.cpp` is based on
[Windows 11 Notification Center Styler](https://github.com/ramensoftware/windhawk-mods) 1.8 by m417z (GPL-3.0),
with additions (the `[has:]` and `[after:]` matchers, re-checks for late properties, Settings app support).
[Windhawk](https://windhawk.net) is by Ramen Software.
