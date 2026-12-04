# wait-dump-quicksettings.ps1: waits (up to $WaitSec) for the USER to open Quick Settings (Win + A),
# then dumps its UI Automation tree (name, AutomationId, class, toggle state). Read-only.
# Windows blocks opening Quick Settings from a background process, so a person has to open it.
# Quick Settings is NOT a top-level UIA window: it's a hidden ShellHost "Windows.UI.Core.CoreWindow"
# that becomes visible when opened, so we watch window visibility and read it by handle.
param([string]$Out = "$PSScriptRoot\..\test-results\quicksettings-tree.txt", [int]$WaitSec = 300)
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class QsWin {
  delegate bool P(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(P p, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  public static List<IntPtr> Visible(uint[] pids) {
    var r = new List<IntPtr>();
    EnumWindows((h, l) => { uint pid; GetWindowThreadProcessId(h, out pid);
      if (Array.IndexOf(pids, pid) >= 0 && IsWindowVisible(h)) r.Add(h); return true; }, IntPtr.Zero);
    return r; } }
'@
$A = [System.Windows.Automation.AutomationElement]
$walker = [System.Windows.Automation.TreeWalker]::RawViewWalker
$lines = New-Object System.Collections.Generic.List[string]

function Dump($el, $depth) {
  if ($depth -gt 40) { return }
  try {
    $c = $el.Current
    $tog = ''
    try { $tog = ' toggle=' + $el.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState } catch { }
    $lines.Add(('{0}{1} | name="{2}" | id="{3}" | class="{4}"{5}' -f ('  ' * $depth), $c.ControlType.ProgrammaticName.Replace('ControlType.', ''), ($c.Name -replace "`r?`n", ' / '), $c.AutomationId, $c.ClassName, $tog))
  } catch { }
  $ch = $walker.GetFirstChild($el)
  while ($ch) { Dump $ch ($depth + 1); $ch = $walker.GetNextSibling($ch) }
}

$deadline = (Get-Date).AddSeconds($WaitSec)
$found = $false
while ((Get-Date) -lt $deadline -and -not $found) {
  $pids = [uint32[]]@((Get-Process ShellHost, ShellExperienceHost -ErrorAction SilentlyContinue).Id)
  foreach ($h in [QsWin]::Visible($pids)) {
    Start-Sleep -Milliseconds 1200   # let the tiles render
    $lines.Clear()
    $lines.Add("=== hwnd $h at $(Get-Date -f HH:mm:ss)")
    try { Dump ($A::FromHandle($h)) 0 } catch { $lines.Add("error: $($_.Exception.Message)") }
    if ($lines.Count -gt 10) { $found = $true; break }
  }
  if (-not $found) { Start-Sleep -Milliseconds 300 }
}
if ($found) { Set-Content $Out $lines -Encoding UTF8; "FOUND: $($lines.Count) lines -> $Out" } else { 'TIMEOUT: Quick Settings was not opened' }
