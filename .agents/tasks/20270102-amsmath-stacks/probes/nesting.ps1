# Nesting probe for 20270102-amsmath-stacks with a copied Core (-Dll): n nested \substack, smallmatrix and subarray
# in a subscript (x_{...}), and n times "\substack " before b, for the counts below. Prints, for strict conversion,
# "converts" or the error (kind@position detail).
param([string]$Dll)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
function Probe([string]$name, [string]$source) {
  try { $null = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($source, [CorrectEqn.Core.MathMode]::Inline), [CorrectEqn.Core.Latex.LatexMacros]::Empty); "$name`tconverts" }
  catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "$name`tERR $($e.Kind)@$($e.Position) $($e.Detail)" }
}
foreach ($n in 70, 85, 130, 300, 2000) {
  Probe "$n substack" ('x_{' + ('\substack{a\\' * $n) + 'b' + ('}' * $n) + '}')
  Probe "$n smallmatrix" ('x_{' + ('\begin{smallmatrix}a\\' * $n) + 'b' + ('\end{smallmatrix}' * $n) + '}')
  Probe "$n subarray" ('x_{' + ('\begin{subarray}{c}a\\' * $n) + 'b' + ('\end{subarray}' * $n) + '}')
  Probe "$n unbraced" ('x_{' + ('\substack ' * $n) + 'b}')
}
