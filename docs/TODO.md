# To do

- [ ] **French / non-English Windows** (postponed: needs a French PC to test). English-only today:
  - Devices and Printers menu texts: "Connect using > Access point", "Disconnect from device network" (Core.ps1)
  - PAN adapter description "*Personal Area Network*" (Core.ps1, Disguise.ps1)
  - Disguise: tile names `AutomationProperties.Name=Bluetooth` and the label text "Bluetooth" (disguise-styles.json)
- [x] ~~Bluetooth tile position on other PCs~~: solved 2026-12-04, the tile is found by name, no position rules.
- [x] ~~Stealth ON reports "failed" too early~~: fixed 2026-12-04 11:12 (v2026.12.04.1112), it keeps trying for 45 s
  and says "Waiting for <phone> to get ready..." meanwhile. Not yet seen in a real Stealth ON.
- [x] ~~"Update tile disguise" after every app update~~: fixed 2026-12-04, compares a disguise-only fingerprint.
- [ ] **Test Uninstall / clean up end to end** (only code-reviewed so far). Needs a re-setup afterwards.
- [ ] Watch a real Stealth ON with a slow phone: it should say "Waiting for <phone> to get ready..." instead of failing.
