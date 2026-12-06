# Test report

## 2026-12-04 21:00, full test session (v2026.12.04.2033 -> 2059), dark mode, English Windows 11 26300
Tool: `tools/test-full.ps1` (one step at a time, checks every value; log in `test-results\test-full.txt`).
The PC stayed on Wi-Fi the whole time; "internet through the phone" was checked with `curl --interface <PAN IP>`.

### Stealth ON / OFF
| Case | Result |
|---|---|
| OFF from ON (saved: airplane off, Bluetooth off) | 8/8 PASS, 15 s: airplane, Wi-Fi, Bluetooth, BT tray icon restored; mod unloaded; network not hidden; Settings closed |
| ON from a normal PC (airplane off, Bluetooth off) | 10/10 PASS, 21 s: airplane on, Bluetooth on, internet through the phone, network hidden, tray icon hidden, mod loaded (32 rules), saved state right |
| ON again while ON | 10/10 PASS, 9 s: saved state kept from the first ON |
| ON when already tethered (airplane on, Bluetooth on, phone connected) | 10/10 PASS, 17 s |
| OFF after that | 9/9 PASS, 21 s: the phone link is put back (it drops when the network is un-hidden) |
| OFF when already OFF (no saved state) | PASS: only switches the disguise off, logs "No saved state" |
| Tray left-click OFF, then ON (real user path, started through Explorer) | PASS: 8 s / 18 s, BT tray icon really hidden/shown (checked outside Claude's package) |
| Wi-Fi during all of this | never turned off (Windows remembers Wi-Fi on in airplane mode on this PC) |

### Link problems while ON (tray running, auto-reconnect on)
| Case | Before | After fix (v2059) |
|---|---|---|
| Phone link dropped | back after ~75 s (1st try: phone not ready, 2nd after 60 s) | back after 29 s |
| PC's Bluetooth radio switched off | **never came back** (kept trying with Bluetooth off; message told to check the phone) | Bluetooth switched back on, link back after 40 s |
| Airplane mode toggled off and on by hand | link survived (Windows keeps Bluetooth on) | same |

### Disguise (checked with UI Automation dumps, Stealth ON)
- Settings > Bluetooth & devices: switch shows Off, "Bluetooth is turned off" under it and on every Bluetooth device,
  2.4 GHz keyboard untouched. PASS
- Settings > Home, "Bluetooth devices" card: same. PASS
- Settings > Network & internet > Advanced network settings: only Ethernet and Wi-Fi listed. PASS
- After OFF: Settings shows the real state (Bluetooth really off). PASS
- Not checked by me: the Quick Settings tile (the user asked me not to test it myself).

### Other
- CLI: `status`, `phones`, unknown action: PASS. Build + syntax check: PASS.
- Starting the tray a second time: exits ("Tray already running"). PASS
- config.json missing / broken JSON -> defaults (logged); unknown saved phone -> falls back to the paired one;
  extra keys kept. PASS. Note: a broken config also loses the saved state (writes are atomic, so unlikely).

### Findings
1. FIXED: auto-reconnect never switched Bluetooth back on (see above).
2. FIXED: first retry after a drop waited 60 s; the red "can't reach" popup appeared even though the phone only needed
   ~20 s. Now 20 s, and the popup waits for the second failure.
3. Open, minor: UI Automation (screen readers, Narrator) still reads the real values: the Bluetooth switch reports
   "On", device rows say "State Connected". The styler only changes what is drawn. Only a giveaway for someone using a
   screen reader or an inspection tool.
4. Test-only: Claude's shell is a packaged app, so its HKCU writes are virtualized; the BT tray icon value it sees is
   not the real one. Check from a process started through Explorer.

### With the user (21:05-21:13)
- Quick Settings tile (Stealth ON): looks off, label "Bluetooth", tile and ">" ignore clicks. PASS
- Tray menu: item states, Open log, Auto-reconnect toggle, Start with Windows toggle, Choose phone (Cancel),
  Reconnect now: all PASS.
- Tethering off on the phone: popups "Phone connection dropped...", "Waiting for ... to get ready", then red
  "Can't reach ..." and a red icon, as designed. Tethering back on + Reconnect now: connected. PASS
- FIXED (v2026.12.04.2113): the red "Can't reach" message was cut after 2 lines; the popup now grows to fit the text.

- Phone Bluetooth off (= out of range), Stealth ON: popups as designed, reconnected by itself once Bluetooth and
  tethering were back on. PASS
- Stealth ON while tethering is off: works (retries, fails with a message, auto-reconnect connects once tethering is
  on), but the popups were wrong. FIXED (v2026.12.04.2129):
  - "Waiting... (try 2, up to 15 s more)": the countdown was stale (one try can take ~30 s). Now just "(try 2)".
  - the red message showed the technical reason ("Clicked 'Connect using > Access point' but..."). Now plain words;
    the reason stays in the log.
  - 2 s later auto-reconnect replaced it with "Phone connection dropped" (the link was never up). Now auto-reconnect
    starts quietly ~20 s later after a failed Stealth ON.

## 2026-12-05 15:02, without airplane mode (v2026.12.05.1445)
- Stealth ON from airplane off, Wi-Fi on, Bluetooth off: airplane mode stayed off, Bluetooth on, network hidden,
  disguise on. The phone's tethering was switched on during the tries: Stealth ON gave up after 2 tries with the
  plain message, auto-reconnect connected 23 s later (as designed). PASS
- User check: Windows looks fully offline (taskbar, Quick Settings, Settings). PASS

## 2026-12-05 15:46-15:56, Silent mode (v2026.12.05.1542)
Real tray, clicks on the tray icon, screenshots of the clock area, log checked after each step.
| Case | Result |
|---|---|
| App opened again while running, not silent (Stealth OFF) | popup "already running: its icon is near the clock". PASS |
| Stealth ON with Silent mode ticked (tray click) | popups "Switching on Bluetooth...", "Connecting...", "Connected. Waiting for the internet...", green icon + "Stealth ON. You're online", then "Silent mode on: hiding the icon and popups. Press Ctrl+Alt+Shift+S...", then icon and popups gone (6 s after connecting). PASS |
| Phone link dropped while silent | no popup, reconnected by itself in 12 s. PASS |
| Bluetooth radio switched off while silent | no popup, Bluetooth switched back on, link back in 33 s. PASS |
| App opened again while silent | icon back (green), tooltip "Stealth Tether: ON (<phone>) \| silent", no popup. PASS |
| Link dropped while the icon is showing (silent) | icon red then green, still no popups. PASS |
| Left-click the shown icon | Stealth OFF with its popups, grey icon stays. PASS |
| App restarted while Stealth ON + silent (same launch as Start with Windows) | started hidden, no icon flash; reconnected a dropped link in 14 s with no popup. PASS |
| Stealth OFF from the command line while silent | icon came back by itself (grey). PASS |
| Settings > Taskbar > Other system tray icons | listed only as "Windows PowerShell" (no app name). Not a giveaway |
| Shortcut Ctrl+Alt+Shift+S show/hide, Exit > Hide the icon, ticking Silent mode (first-time message) | tested by the user 15:42-15:44 (log). PASS |
| Failed Stealth ON in Silent mode (tethering off on the phone, 15:59) | normal popups, 3 tries, red "Couldn't connect..." shown 8 s, then "Silent mode on", then hidden. Background retries failed with no popup (the red "Can't reach" one is silenced too). Tethering back on: reconnected by itself at the next retry (16:08, the wait between retries had grown to 4 min), no popup. PASS |
| With the user (16:11-16:16) | Exit > Cancel, unticking and re-ticking Silent mode, Exit > Quit anyway: PASS. Then the Desktop shortcut started the app hidden (log 16:15:34, ready 16:15:41) but the shortcut keys seemed not to bring the icon back; a second double-click did. Likely pressed before the app was ready (it takes up to ~10 s to start, nothing shows meanwhile) |
| Change (v2026.12.05.1620) | user's call: Exit now turns Stealth OFF first (asks "Turn off and exit" / Cancel), then closes. The "Hide the icon / Quit anyway" window is gone; Silent mode covers that |
| New Exit (user, 16:23) | Exit > Cancel: nothing changed. Exit > Turn off and exit: Stealth OFF (Bluetooth back off), then the app closed. PASS |
| Real reboot, Stealth ON + Silent mode + Start with Windows (user, 16:24-16:29) | after sign-in the app started hidden (16:26:14), no icon, no popups; phone link back by itself 20 s later; internet through the phone; the shortcut brought the green icon back. PASS |

## 2026-12-06 14:42-14:53, light mode (v2026.12.06.1449)
- Stealth ON in light mode: Quick Settings tile and Settings > Bluetooth & devices look like real Bluetooth off (user
  screenshots). PASS
- Theme switched while Stealth ON: light -> dark (script, 14:50) and dark -> light (user, in Settings, 14:52): the tray
  noticed within ~10 s and re-applied the disguise with the new theme's colors (mod settings checked); phone link stayed
  up; user checked both on screen. PASS
- The harmless "Timer error: No MSFT_NetIPInterface objects..." at Stealth OFF (adapter vanishing mid-check) is no
  longer logged.

## 2026-12-06 15:10-15:15, updater (v2026.12.06.1700 -> 1701, fake release on 127.0.0.1)
- Function tests: same version = no update; tampered file = refused ("not signed"), installed copy untouched; good
  release = installed, `.previous` kept; older signed file under a newer tag = refused; 404 = error, nothing changed;
  real GitHub API reachable (404 while the repository was private). PASS
- Real tray: found the update 93 s after start ("Update available" popup). `StealthTether.ps1 update` installed it
  (signature OK); the running tray noticed within 5 s, restarted itself into 1701 and logged "Updated from". Stealth
  stayed ON. PASS
- Not clicked yet: tray menu > Updates > Install update (needs right-click on the tray icon; same install code).

## Not covered yet (needs the user)
- Uninstall / clean up end to end (Windows prompts), and uninstall that also removes Windhawk.
- Fresh-PC first run; Start with Windows after a reboot.
