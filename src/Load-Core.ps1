# Dev loader: compiles src\*.cs in memory via Add-Type (the final single-file app embeds the same code).
$srcDir = $PSScriptRoot
if (-not ('StealthTether.Radios' -as [type])) {
  # Each .cs file is self-contained, so each is compiled separately.
  Get-ChildItem $srcDir -Filter *.cs | Sort-Object Name | ForEach-Object {
    $code = Get-Content $_.FullName -Raw
    if ($code -match '^// refs:\s*(.+)') { Add-Type -TypeDefinition $code -Language CSharp -ReferencedAssemblies ($Matches[1].Trim() -split '\s*,\s*') }
    else { Add-Type -TypeDefinition $code -Language CSharp }
  }
}
