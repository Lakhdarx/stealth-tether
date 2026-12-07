# Internet lock (was "browser lock"): design notes

Built 2026-12-07 as the **Internet lock** (tray menu > Internet lock), not tested with the real admin part yet
(docs/TODO.md). How it works now: docs/HOW-IT-WORKS.md. Below: how the design got there.

## What it's for
With Stealth ON the taskbar says "No internet access". If someone else opens a browser and Google loads, the
illusion is gone. The lock makes the browsers show their normal **"No internet"** page while Stealth is ON, until
you unlock them.

## Agreed with the user
- **Tray menu > Internet lock**: a checkmark, like Silent mode. It only acts while Stealth is ON; Stealth OFF
  always means normal browsers. The checkmark stays as you left it.
- **Stealth ON** (with the checkmark on): locked.
- **Shortcut, default Ctrl + Alt + Shift + L**: press it to unlock, press it again to lock. No password.
  **Change shortcut...** in the menu lets you pick your own combo (the default is in the public README).
- **Popup** "Internet unlocked" / "Internet locked"; none in Silent mode.
- **Next Stealth ON**: locked again.
- Dropped: the secret `word.localhost` address.
- **Must**: every browser shows its normal "No internet" page, **never** a "blocked / firewall" message.

## Finding (2026-12-07): a per-browser firewall block shows the wrong page
Checked in Chromium's source (Chrome, Edge and Brave all use it):
- A Windows Firewall block makes the browser's connection fail with "access denied", which Chromium always turns
  into **"Your Internet access is blocked. Firewall or antivirus software may have blocked the connection."**
  (`net/socket/tcp_socket_win.cc`, `MapConnectError`: `WSAEACCES -> ERR_NETWORK_ACCESS_DENIED`).
- The browser's name lookups still work while it's blocked (Windows' own DNS service does them for it, and the
  firewall can't tell which app asked), so it gets that far every time.
- Chromium shows its real **"No internet"** page (with the dinosaur) only when the name lookup itself fails or the
  address is unreachable while Windows says it's offline, or when its own "is there internet?" probe fails
  (`host_resolver_system_task.cc`, `localized_error.cc`).

So a browsers-only block can't give the "No internet" page. Browser settings (proxy, DNS policies) were ruled
out earlier: they show "proxy" errors or "Managed by your organization".

## Proposed instead: make the phone connection carry nothing while locked
- The phone stays connected over Bluetooth, but the PC stops sending anything through it: TCP/IP is unbound from
  the Bluetooth network adapter while locked, and bound again on unlock. (Only removing the route was considered
  first, but the phone's DNS would still answer on its own subnet, and Windows may put the route back.)
- Every browser, Chrome, Edge, Brave, Firefox or any other, then shows its genuine "No internet" page, because
  through the phone there really is no internet. Name lookups fail too, so it never reaches the "blocked" page.
- **Trade-off:** it locks all internet through the phone, not just the browsers. Discord, Steam, OneDrive and so on
  go offline too while locked. That arguably fits the illusion better: the taskbar already says "No internet".
- Ethernet / Wi-Fi are not touched. If one of them is connected, Windows already shows it as connected anyway.
- Admin part: the (un)binding needs admin, done by the app's admin task like the other Stealth ON/OFF parts (no
  prompt after the one-time setup; the update that adds this asks Yes once).

To check in the test:
1. That every browser shows "No internet" (and Firefox its offline page) while locked.
2. That the Bluetooth link stays up while TCP/IP is unbound, and comes back fine after a drop.
3. That auto-reconnect doesn't mistake "locked" for "phone link down" and start reconnecting.
4. That unlocking is instant and pages load right away.

## Test plan (needs you at the PC, about 15 minutes, one Yes prompt)
Stealth ON over the phone, Ethernet unplugged: lock, try Chrome / Edge / Brave, unlock. The full list is in
docs/TODO.md.
