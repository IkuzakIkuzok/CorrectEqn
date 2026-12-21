param([string]$Dll, [string]$Cases)
Add-Type -AssemblyName System.Windows.Forms
Add-Type -Path (Join-Path $PSScriptRoot 'EditorDiff.cs') -ReferencedAssemblies System.Windows.Forms
"base: " + [EditorDiff]::Load($Dll)
foreach ($line in Get-Content $Cases) {
  $id, $script = $line -split "`t", 2
  "## $id  $script"
  [EditorDiff]::Run($script)
}
