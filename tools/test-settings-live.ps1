# test-settings-live.ps1 (run as admin, Stealth ON): a live test session for disguising the Settings app, one prompt.
#   - registers a test build of the styler mod (-Dll, e.g. a new version), turns on its logging and the
#     "stDumpTree" diagnostic, adds SystemSettings.exe to the mod's Include
#   - reads test rules from -Rules (JSON: [{ "T": target, "S": [styles] }, ...]) and appends them to the current
#     disguise styles
#   - then loops: test-results\live-apply.flag = re-read the rules and re-apply (also logs a new tree dump);
#     test-results\live-undo.flag (or 45 min) = put everything back (mod build, logging, Include, styles)
# Test tool only: the rules file is user-writable, so this session is temporary and ends by itself.
param([Parameter(Mandatory)][string]$Dll, [string]$Rules, [string]$Out, [string]$ExtraInclude)   # e.g. -ExtraInclude Taskmgr.exe (probe another app)
$ErrorActionPreference = 'Stop'
# (defaults here: with a Mandatory parameter, $PSScriptRoot was empty in the param block defaults)
$root = Split-Path $PSScriptRoot -Parent
if (-not $Rules) { $Rules = "$root\test-results\settings-rules.json" }
if (-not $Out) { $Out = "$root\test-results\settings-live.txt" }
$env:PSModulePath = "$PSHOME\Modules;$env:ProgramFiles\WindowsPowerShell\Modules"
$tr = Split-Path $Out
function Write-Out($m) { "$(Get-Date -Format HH:mm:ss)  $m" | Out-File $Out -Append -Encoding utf8 }
$mk = 'HKLM:\SOFTWARE\Windhawk\Engine\Mods\stealth-tether-styler'
$skRel = 'SOFTWARE\Windhawk\Engine\Mods\stealth-tether-styler\Settings'
try {
  $ini = Get-Content "$env:ProgramFiles\Windhawk\windhawk.ini" -Raw
  $modsDir = [Environment]::ExpandEnvironmentVariables([regex]::Match($ini, 'AppDataPath=(.+)').Groups[1].Value.Trim()) + '\Engine\Mods\64'
  $orig = Get-ItemProperty $mk
  # restore to what the app registers (since 2026-12-04 it always includes the Settings app); an earlier version
  # of this script restored it WITHOUT SystemSettings.exe, which switched the Settings disguise off
  $origInclude = ($orig.Include -replace '\|SystemSettings\.exe', '') + '|SystemSettings.exe'

  # test rules are recognised by a marker style "//st-test" (styles starting with // are ignored by the mod)
  function Remove-TestStyles {
    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($skRel, $true)
    $names = $k.GetValueNames()
    $idx = $names | Where-Object { $_ -match '^controlStyles\[(\d+)\]\.styles\[\d+\]$' -and "$($k.GetValue($_))" -eq '//st-test' } |
      ForEach-Object { [regex]::Match($_, '\[(\d+)\]').Groups[1].Value } | Select-Object -Unique
    foreach ($i in $idx) { $names | Where-Object { $_.StartsWith("controlStyles[$i].") } | ForEach-Object { $k.DeleteValue($_) } }
    $k.Close(); @($idx).Count
  }
  function Add-TestStyles {
    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($skRel, $true)
    $n = (@($k.GetValueNames() | Where-Object { $_ -match '^controlStyles\[(\d+)\]\.target$' } |
      ForEach-Object { [int]([regex]::Match($_, '\[(\d+)\]').Groups[1].Value) }) | Measure-Object -Maximum).Maximum + 1
    $list = @(Get-Content $Rules -Raw | ConvertFrom-Json | ForEach-Object { $_ })   # PS 5: unroll the JSON array
    foreach ($r in $list) {
      $k.SetValue("controlStyles[$n].target", [string]$r.T)
      $j = 0
      foreach ($s in @($r.S) + '//st-test') { $k.SetValue("controlStyles[$n].styles[$j]", [string]$s); $j++ }
      $n++
    }
    $k.Close(); $list.Count
  }
  function Set-Dump([int]$v) { $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($skRel, $true); $k.SetValue('stDumpTree', $v, 'DWord'); $k.Close() }
  function Update-Mod([switch]$Reload, [switch]$RestartSettings) {
    Set-ItemProperty $mk -Name SettingsChangeTime -Value ([int]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -band 0x7FFFFFFF)) -Type DWord
    if ($Reload) {
      Set-ItemProperty $mk -Name Disabled -Value 1 -Type DWord; Start-Sleep 3
      Set-ItemProperty $mk -Name Disabled -Value 0 -Type DWord; Start-Sleep 2
    }
    if ($RestartSettings) { Get-Process SystemSettings -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue }
  }

  Remove-Item "$tr\live-apply.flag", "$tr\live-undo.flag" -ErrorAction SilentlyContinue
  $name = Split-Path $Dll -Leaf
  # already there (e.g. loaded from an earlier session): keep it if it's the same file, it may be in use
  if (-not (Test-Path "$modsDir\$name") -or (Get-FileHash "$modsDir\$name").Hash -ne (Get-FileHash $Dll).Hash) {
    Copy-Item $Dll "$modsDir\$name" -Force
  }
  $ver = [regex]::Match($name, '_(\d+\.\d+\.\d+)_').Groups[1].Value
  Write-Out "start: build $($orig.LibraryFileName) ($($orig.Version)) -> $name ($ver); removed $(Remove-TestStyles) old test rules"
  Set-ItemProperty $mk -Name LibraryFileName -Value $name -Type String
  Set-ItemProperty $mk -Name Version -Value $ver -Type String
  Set-ItemProperty $mk -Name LoggingEnabled -Value 1 -Type DWord
  Set-ItemProperty $mk -Name Include -Value ($origInclude + $(if ($ExtraInclude) { "|$ExtraInclude" })) -Type String
  Set-Dump 1
  Write-Out "applied $(Add-TestStyles) test rules"
  Update-Mod -Reload -RestartSettings

  $end = (Get-Date).AddMinutes(45)
  while ((Get-Date) -lt $end -and -not (Test-Path "$tr\live-undo.flag")) {
    if (Test-Path "$tr\live-apply.flag") {
      Remove-Item "$tr\live-apply.flag" -ErrorAction SilentlyContinue
      # live-dll.txt = switch to another test build (file name only, taken from the project's dev\mod folder)
      $swap = "$tr\live-dll.txt"
      if (Test-Path $swap) {
        $nm = (Get-Content $swap -Raw).Trim(); Remove-Item $swap -ErrorAction SilentlyContinue
        $p = Join-Path "$root\dev\mod" $nm
        if ($nm -match '^stealth-tether-styler_\d+\.\d+\.\d+_\d+\.dll$' -and (Test-Path $p)) {
          if (-not (Test-Path "$modsDir\$nm")) { Copy-Item $p "$modsDir\$nm" }
          Set-ItemProperty $mk -Name LibraryFileName -Value $nm -Type String
          Set-ItemProperty $mk -Name Version -Value ([regex]::Match($nm, '_(\d+\.\d+\.\d+)_').Groups[1].Value) -Type String
          Write-Out "switched to build $nm"
          Update-Mod -Reload -RestartSettings
        } else { Write-Out "live-dll.txt: not a build in dev\mod: $nm" }
      }
      $null = Remove-TestStyles
      try { Write-Out "re-applied $(Add-TestStyles) test rules" } catch { Write-Out "rules error: $_" }
      $restart = (Get-Content "$tr\live-apply.flag.restart" -ErrorAction SilentlyContinue) -eq '1'
      Update-Mod -RestartSettings:$restart
    }
    Start-Sleep 1
  }
  Write-Out ("undo (" + $(if (Test-Path "$tr\live-undo.flag") { 'flag' } else { 'timeout' }) + ")")
} catch { Write-Out "ERROR: $_" }
finally {
  try {
    Write-Out "removed $(Remove-TestStyles) test rules"
    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($skRel, $true); $k.DeleteValue('stDumpTree', $false); $k.Close()
    Set-ItemProperty $mk -Name LibraryFileName -Value $orig.LibraryFileName -Type String
    Set-ItemProperty $mk -Name Version -Value $orig.Version -Type String
    Set-ItemProperty $mk -Name LoggingEnabled -Value $orig.LoggingEnabled -Type DWord
    Set-ItemProperty $mk -Name Include -Value $origInclude -Type String
    Update-Mod -Reload -RestartSettings
    Remove-Item "$tr\live-undo.flag" -ErrorAction SilentlyContinue
    Write-Out "restored: $((Get-ItemProperty $mk).LibraryFileName), Include='$((Get-ItemProperty $mk).Include)'"
  } catch { Write-Out "RESTORE ERROR: $_" }
}
