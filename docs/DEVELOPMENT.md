# Development notes

## Build
`.\build.ps1` concatenates `src\*.cs` (each wrapped in `Add-Type`), the gzip+base64 mod source, `src\Core.ps1`,
`src\Disguise.ps1`, `src\Update.ps1` and `src\App.ps1` into `dist\StealthTether.ps1`, then parses it to catch syntax errors.

It also stamps `$DisguiseVersion`, a fingerprint of the code the protected disguise copy runs (C#, Core, Disguise,
mod). An update redoes the disguise setup (one Windows prompt) only when that changes, not after every app update.

## Install locally
`dist\StealthTether.ps1 install`, or `tools\deploy-local.ps1` (also copies prebuilt mod DLLs from `dev\mod\` so
setup doesn't need to compile). If you develop from a **packaged (MSIX) app** (for example the Claude desktop app),
start these through Explorer: Windows redirects AppData writes from packaged apps to the package's private storage,
so an install made from there is invisible to your own shortcuts.

## Releases and updates
The app updates itself from GitHub releases (`src\Update.ps1`): it reads
`https://api.github.com/repos/Lakhdarx/stealth-tether/releases/latest`, and installs only a `StealthTether.ps1` whose
`StealthTether.ps1.sig` (RSA-SHA256, base64) matches the public key embedded in `Update.ps1` and whose own `$Version`
is newer than the running one.

Publish a release:
```powershell
.\tools\publish-release.ps1 -Title 'Stealth Tether 1.1' -NotesFile notes.md            # build + sign, check dist\
.\tools\publish-release.ps1 -Title 'Stealth Tether 1.1' -NotesFile notes.md -Publish   # + gh release create v<version>
```
- The private key is `private\release-signing-key.xml` (git-ignored). **Keep a backup** somewhere safe and private: without
  it, installed copies can't be updated any more (a new key would need a manual reinstall by every user). Never
  commit or share it.
- Mark nothing as "pre-release": the API's "latest" skips pre-releases and drafts.
- After publishing, install the release build on your own PC too (a local build with a later time of day would
  otherwise count as "newer" than the release).
- Testing against a fake release: put `"UpdateApi": "http://127.0.0.1:8765/latest.json"` in `config.json` and serve a
  JSON with `tag_name` + the two assets (`python -m http.server 8765 --bind 127.0.0.1`). The signature check still
  applies.

## The Windhawk mod
- `tools\make-patched-styler.ps1` regenerates `src\mod\stealth-tether-styler.wh.cpp` from the original
  Notification Center Styler 1.8 source (it refuses other versions; every patch anchor must match exactly once).
- `tools\compile-mod.ps1 -Source ... -OutDll ...` compiles it with Windhawk's own clang and flags (no admin).
- `tools\sac-check.ps1 -Dll ...` tells whether Smart App Control allows a DLL (error 4551 = blocked). A new build
  is often blocked until SAC's reputation check returns, minutes later.
- `tools\dbwin-listen.ps1` captures the mod's log (`Wh_Log`) from ShellHost.exe (needs LoggingEnabled=1).

## Test scripts (change the connection, run them when you can lose internet for a minute)
| Script | What |
|---|---|
| `tools\probe.ps1` | loads the C# parts and lists radios, devices, NAP phones, a device's menu |
| `tools\test-reconnect.ps1 -Phone <name>` | disconnect + reconnect from code, self-healing |
| `tools\test-cycle.ps1 -Phone <name>` | full Stealth ON/OFF cycle, then restores the start state |
| `tools\test-hide-pan.ps1 on/off` (admin) | hide/unhide the Bluetooth network from the network list |
| `tools\test-hide-cycle.ps1` | Stealth OFF/ON with the installed app, recording the network list each step |
| `tools\inspect-quicksettings.ps1`, `tools\wait-dump-quicksettings.ps1` | dump Quick Settings via UI Automation |
| `tools\test-full.ps1 -Step <step>` | one step of the full test (snap, on, off, prep-..., drop-link, radio-off/on) with checks; never turns Wi-Fi off |
| `tools\test-settings-live.ps1 -Dll <build>` (admin) | 45-min live session: test build of the mod, logging, tree dump, test rules from a JSON file; `-ExtraInclude Taskmgr.exe` probes another app |
| `tools\dump-settings-page.ps1` | dump the open Settings page via UI Automation |

Results go to `test-results\` (git-ignored: they contain your phone name and network details).

## Rules of thumb
- Everything the app changes must be undone by Stealth OFF or Uninstall, and listed in [UNDO.md](../UNDO.md).
- Tell the user what is happening (status popup) during every step that takes more than a moment.
- Never match Quick Settings tiles by position: other PCs have other tiles.
