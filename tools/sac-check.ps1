# Is a DLL allowed by Smart App Control? Loads it without running it (LoadLibraryEx DONT_RESOLVE_DLL_REFERENCES)
# in a fresh process each try. Error 4551 = blocked by Code Integrity / SAC.
#   sac-check.ps1 -Dll <path> [-WaitMinutes 30]
param([Parameter(Mandatory)][string]$Dll, [int]$WaitMinutes = 0)
$code = @'
using System; using System.Runtime.InteropServices;
public static class SacProbe {
  [DllImport("kernel32", SetLastError=true, CharSet=CharSet.Unicode)] static extern IntPtr LoadLibraryExW(string f, IntPtr h, uint fl);
  [DllImport("kernel32")] static extern bool FreeLibrary(IntPtr h);
  public static int Test(string p) { var h = LoadLibraryExW(p, IntPtr.Zero, 1); if (h == IntPtr.Zero) return Marshal.GetLastWin32Error(); FreeLibrary(h); return 0; }
}
'@
$end = (Get-Date).AddMinutes($WaitMinutes)
do {
  $cmd = "Add-Type -TypeDefinition @'`n$code`n'@`n[SacProbe]::Test('$Dll')"
  $r = & powershell.exe -NoProfile -EncodedCommand ([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd)))
  "$(Get-Date -Format HH:mm:ss) result=$r $(if ($r -eq '0') {'ALLOWED'} elseif ($r -eq '4551') {'BLOCKED by Smart App Control'} else {'error'})"
  if ($r -eq '0') { exit 0 }
  if ((Get-Date) -lt $end) { Start-Sleep -Seconds 30 }
} while ((Get-Date) -lt $end)
exit 1
