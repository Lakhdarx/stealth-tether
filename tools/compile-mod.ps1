# Compiles a Windhawk mod source exactly like the Windhawk UI 1.7.3 (same flags as Install-StylerMod), no admin.
#   compile-mod.ps1 -Source src\mod\stealth-tether-styler.wh.cpp -OutDll <path>
param([Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$OutDll)
$ErrorActionPreference = 'Stop'
$wh = "$env:ProgramFiles\Windhawk"
$ini = Get-Content "$wh\windhawk.ini" -Raw
$engineRel = [regex]::Match($ini, 'EnginePath=(.+)').Groups[1].Value.Trim()
$src = [IO.File]::ReadAllText((Resolve-Path $Source))
$id  = [regex]::Match($src, '//\s*@id\s+(\S+)').Groups[1].Value
$ver = [regex]::Match($src, '//\s*@version\s+(\S+)').Groups[1].Value
$opts = [regex]::Match($src, '//\s*@compilerOptions\s+(.+)').Groups[1].Value.Trim() -split '\s+' | Where-Object { $_ }
$a = @('-std=c++23', '-O2', '-shared', '-DUNICODE', '-D_UNICODE',
  '-DWINVER=0x0A00', '-D_WIN32_WINNT=0x0A00', '-D_WIN32_IE=0x0A00', '-DNTDDI_VERSION=0x0A000008',
  '-D__USE_MINGW_ANSI_STDIO=0', '-DWH_MOD', "-DWH_MOD_ID=L`"$id`"", "-DWH_MOD_VERSION=L`"$ver`"",
  "$wh\$engineRel\64\windhawk.lib", '-x', 'c++', '-', '-include', 'windhawk_api.h',
  '-target', 'x86_64-w64-mingw32', '-Wl,--export-all-symbols', '-o', $OutDll) + $opts
$psi = New-Object Diagnostics.ProcessStartInfo "$wh\Compiler\bin\clang++.exe"
$psi.Arguments = ($a | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
$psi.WorkingDirectory = "$wh\Compiler"
$psi.UseShellExecute = $false; $psi.RedirectStandardInput = $true; $psi.RedirectStandardError = $true; $psi.RedirectStandardOutput = $true
$t0 = Get-Date
$p = [Diagnostics.Process]::Start($psi)
$p.StandardInput.Write($src); $p.StandardInput.Close()
$err = $p.StandardError.ReadToEndAsync(); [void]$p.StandardOutput.ReadToEndAsync()
$p.WaitForExit()
"id=$id version=$ver exit=$($p.ExitCode) time=$([int]((Get-Date)-$t0).TotalSeconds)s"
if ($p.ExitCode -ne 0) { $err.Result; exit 1 }
# <dll>.srchash = which source this build came from (setup only reuses a prebuilt build of the current source;
# same normalisation as Get-SourceHash in src\Disguise.ps1)
$sha = [Security.Cryptography.SHA256]::Create()
$h = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($src -replace "`r`n", "`n"))) | ForEach-Object { $_.ToString('x2') })
Set-Content "$OutDll.srchash" $h -Encoding ASCII
Get-Item $OutDll | Select-Object Name, Length
