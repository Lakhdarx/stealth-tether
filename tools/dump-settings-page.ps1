# dump-settings-page.ps1: opens a Settings page (ms-settings: URI) and dumps its UI Automation tree
# (control type, class, AutomationId, name, toggle state) to a file. Read-only.
#   dump-settings-page.ps1 -Uri ms-settings:bluetooth -Out ..\test-results\settings-bluetooth.txt
param([string]$Uri = 'ms-settings:bluetooth', [string]$Out = "$PSScriptRoot\..\test-results\settings-dump.txt", [int]$MaxDepth = 40)
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Start-Process $Uri
Start-Sleep 4
$root = [Windows.Automation.AutomationElement]::RootElement
$cond = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ClassNameProperty, 'ApplicationFrameWindow')
$win = $root.FindAll([Windows.Automation.TreeScope]::Children, $cond) | Where-Object { $_.Current.Name -match 'Settings' } | Select-Object -First 1
if (-not $win) { 'Settings window not found'; exit 1 }
$walker = [Windows.Automation.TreeWalker]::RawViewWalker
$lines = New-Object Collections.Generic.List[string]
function Walk($el, $depth) {
  if ($depth -gt $MaxDepth) { return }
  $c = $el.Current
  $toggle = ''
  try { $tp = $el.GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern); $toggle = " toggle=$($tp.Current.ToggleState)" } catch { }
  $lines.Add(('{0}{1} [{2}] id="{3}" name="{4}"{5}' -f ('  ' * $depth), $c.ControlType.ProgrammaticName.Replace('ControlType.', ''), $c.ClassName, $c.AutomationId, $c.Name, $toggle))
  $ch = $walker.GetFirstChild($el)
  while ($ch) { Walk $ch ($depth + 1); $ch = $walker.GetNextSibling($ch) }
}
Walk $win 0
New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
$lines | Set-Content $Out -Encoding UTF8
"$($lines.Count) elements -> $Out"
