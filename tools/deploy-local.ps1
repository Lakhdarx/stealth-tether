# Installs the current build for this user. MUST run outside the Claude app (start it through Explorer), because
# files Claude's shell writes to AppData are redirected to Claude's private storage (only matters when developing from a packaged app such as the Claude desktop app).
#   1. copies dev\mod\*.dll (mod builds Smart App Control already allows) to %LOCALAPPDATA%\StealthTether\prebuilt
#   2. runs `dist\StealthTether.ps1 install` (installed copy + shortcuts; restarts the tray)
# Result: dev\deploy-result.txt
$proj = Split-Path $PSScriptRoot -Parent
$out = Join-Path $proj 'dev\deploy-result.txt'
"Run at $(Get-Date)" | Out-File $out -Encoding UTF8
try {
  $pre = Join-Path $env:LOCALAPPDATA 'StealthTether\prebuilt'
  New-Item -ItemType Directory -Force $pre | Out-Null
  Get-ChildItem $pre -Include *.dll, *.srchash -Recurse -ErrorAction SilentlyContinue | Remove-Item -ErrorAction SilentlyContinue
  foreach ($d in Get-ChildItem (Join-Path $proj 'dev\mod') -Filter *.dll -ErrorAction SilentlyContinue) {
    Copy-Item $d.FullName $pre; "prebuilt: $($d.Name)" | Out-File $out -Append -Encoding UTF8
    if (Test-Path "$($d.FullName).srchash") { Copy-Item "$($d.FullName).srchash" $pre }   # which source it was built from
  }
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -match 'StealthTether\\StealthTether\.ps1' -and $_.ProcessId -ne $PID } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Start-Sleep 1
  $r = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $proj 'dist\StealthTether.ps1') install 2>&1
  ($r | Out-String) | Out-File $out -Append -Encoding UTF8
  "installed: $(Test-Path (Join-Path $env:LOCALAPPDATA 'StealthTether\StealthTether.ps1'))" | Out-File $out -Append -Encoding UTF8
} catch { "FAILED: $_" | Out-File $out -Append -Encoding UTF8 }
'DONE' | Out-File $out -Append -Encoding UTF8
