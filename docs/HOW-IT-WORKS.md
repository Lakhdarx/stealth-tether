# How it works

## Finding the phone
Each paired Bluetooth device exposes its "services" as Plug and Play devices. Phones that can share internet expose
the **NAP service** `{00001116-0000-1000-8000-00805F9B34FB}`; its InstanceId ends with the phone's Bluetooth
address (`...&<ADDRESS>_C00000000`). Headphones, mice etc. don't have it, so they are filtered out.
Code: `Get-NapPhones` in `src/Core.ps1`. The address (not the name) is saved, because names can change.

## Connect / disconnect
The classic "Devices and Printers" shell folder (`shell:::{A8A91A66-3A7D-4424-8D24-04E180695C7A}`) still exists on
Windows 11. The phone's right-click menu is read and invoked from code (`src/ShellDeviceMenu.cs`, IShellItem +
IContextMenu):
- disconnected: `Connect using > Access point`
- connected: `Disconnect from device network`

Right after Bluetooth turns on, the phone needs ~20 s before "Access point" appears (the menu shows only
"Direct connection"), so Stealth ON keeps trying for up to 45 s.

## Airplane mode
Not used by Stealth any more (2026-12-05); only Stealth OFF still uses it, to undo a state saved by an older version.
Undocumented COM interface `IRadioManager` {DB3AFBFB-08E6-46C6-AA70-BF9A34C30AB7}, class `RadioManagementAPI`
{581333F6-28DB-41BE-BC7A-FF201F12F3F6}. `SetSystemRadioState(0)` = airplane ON, `(1)` = OFF.
Layout source: github.com/fafalone/RadioMan. Code: `src/Radios.cs`.

## Wi-Fi / Bluetooth radios
Public WinRT API `Windows.Devices.Radios`, called directly from PowerShell (Add-Type can't reference `.winmd`).

## Hiding the Bluetooth network
`*NdisDeviceType = 1` on the "Bluetooth Device (Personal Area Network)" adapter's class key marks it as an endpoint
device (the trick VM software uses). After an adapter restart, the taskbar tooltip and Settings stop listing it;
traffic still flows. Side effect: apps that ask Windows "am I online?" may say offline. Removed on Stealth OFF.

## Quick Settings tile disguise
See [TILE-DISGUISE.md](TILE-DISGUISE.md).

## Internet lock
Optional (tray menu > Internet lock), only while Stealth is ON. Locked, the phone stays connected over Bluetooth but
TCP/IP (IPv4 and IPv6) is unbound from the Bluetooth network adapter, so nothing goes through it: no address, no
route, no DNS. Every app, browsers included, sees a real "no internet", and browsers show their own normal offline
page. A firewall block was ruled out: Chromium (Chrome, Edge, Brave) turns it into "Your Internet access is blocked"
(see [BROWSER-LOCK-DESIGN.md](BROWSER-LOCK-DESIGN.md)).

The shortcut (default Ctrl + Alt + Shift + L, changeable) locks and unlocks; unlocking re-binds TCP/IP and the phone
hands out the address again within seconds. The (un)binding needs admin: two more scheduled tasks ("Internet Lock",
"Internet Unlock") created by the disguise setup, so no prompt day to day. The binding is a lasting setting, so
Stealth OFF, Exit, Uninstall, and a tray start while Stealth is OFF all undo it; only what the lock turned off is
turned back on (`C:\Program Files\StealthTether\internet-lock.json`). Ethernet and Wi-Fi are not touched.

## Updates
Once a day (and from the tray menu) the tray asks GitHub for the latest release, in the background. A release carries
`StealthTether.ps1` and `StealthTether.ps1.sig`, an RSA-SHA256 signature made with a private key that only the
developer has. The app installs the download only if the signature matches the public key built into it and the
file's own version is newer, so neither a changed file nor an older signed release can be slipped in. It then
replaces `%LOCALAPPDATA%\StealthTether\StealthTether.ps1` (the old one is kept as `.previous`). If the new
version's disguise fingerprint differs, the same click also redoes the disguise setup (admin, one Windows prompt;
declined = the next Stealth ON does it). Then the tray restarts. It never installs by itself.

The disguise setup itself has no menu item (since 2026-12-06): the first Stealth ON runs it.

## Why one PowerShell file and not an .exe
Smart App Control blocks unsigned, unknown executables, and turning it off is permanent. Scripts created or
unblocked on the PC run normally, and Add-Type compiles the C# parts in memory. Gotchas:
- each `.cs` file is compiled separately (concatenating breaks `using` order)
- C# 5 only (no `$"..."`, no `?.`)
- a signed .exe would need a code-signing certificate Microsoft trusts
