# Ideas for later (not being worked on)

## "Super stealth" browser lock (user idea, 2026-12-03): built as the Internet lock on 2026-12-07
See docs/BROWSER-LOCK-DESIGN.md and HOW-IT-WORKS.md. The notes below are the original idea.

- Optional feature, **off by default**, switch on/off from the app.
- When on: the main web browser acts as if there is no internet (searches/pages don't load),
  until a password is entered. Everything else keeps working normally.
- Possible approaches to look at later:
  - Windows Firewall outbound block rule for the browser's exe, removed when the password is entered
    (needs admin once; clean and fully reversible)
  - Browser policy (e.g. proxy set to a dead address) toggled by the app
- Not started. The user said to ignore it for now.
