# inspect-quicksettings.ps1: opens Quick Settings (invokes the tray button), dumps the tiles
# (UI Automation: name, AutomationId, class, toggle state), then closes it. Read-only.
param([string]$Out = "$PSScriptRoot\..\test-results\quicksettings-tree.txt")
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$A = [System.Windows.Automation.AutomationElement]
$root = $A::RootElement
$cond = New-Object System.Windows.Automation.PropertyCondition($A::AutomationIdProperty, 'SystemTrayIcon')
$btn = $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $cond)
if (-not $btn) { 'tray button not found'; return }
$btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
Start-Sleep -Milliseconds 2000

$shellHost = (Get-Process ShellHost -ErrorAction SilentlyContinue).Id
$lines = New-Object System.Collections.Generic.List[string]
$walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
function Dump($el, $depth) {
  if ($depth -gt 25) { return }
  try {
    $c = $el.Current
    $tog = ''
    try { $tog = ' toggle=' + $el.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState } catch { }
    $lines.Add(('{0}{1} | name="{2}" | id="{3}" | class="{4}"{5}' -f ('  ' * $depth), $c.ControlType.ProgrammaticName.Replace('ControlType.', ''), ($c.Name -replace "`r?`n", ' / '), $c.AutomationId, $c.ClassName, $tog))
  } catch { }
  $ch = $walker.GetFirstChild($el)
  while ($ch) { Dump $ch ($depth + 1); $ch = $walker.GetNextSibling($ch) }
}
# top-level windows owned by ShellHost
$wins = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
foreach ($w in $wins) { if ($w.Current.ProcessId -in $shellHost) { $lines.Add("=== window: $($w.Current.Name) [$($w.Current.ClassName)]"); Dump $w 0 } }
Set-Content $Out $lines -Encoding UTF8
"$($lines.Count) lines -> $Out"
# close the flyout
Add-Type 'using System; using System.Runtime.InteropServices; public static class Kb { [DllImport("user32.dll")] public static extern void keybd_event(byte v, byte s, uint f, UIntPtr e); }'
[Kb]::keybd_event(0x1B, 0, 0, [UIntPtr]::Zero); [Kb]::keybd_event(0x1B, 0, 2, [UIntPtr]::Zero)
