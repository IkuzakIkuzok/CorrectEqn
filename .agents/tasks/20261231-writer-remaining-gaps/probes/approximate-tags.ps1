<#
Converts inner environments holding \tag approximately (display) with the given Core and prints the result or the
error (result-approximate-tags.txt).
#>
param([string]$Dll)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -Path $Dll
foreach ($s in @('x\begin{aligned}a&=b\tag{1}\end{aligned}', '\begin{aligned}a&=b\tag{1}\end{aligned}x', '\begin{align}a&=\begin{aligned}b\tag{1}\end{aligned}\end{align}')) {
  $in = New-Object CorrectEqn.Core.LatexInput($s, [CorrectEqn.Core.MathMode]::Display)
  try { $r = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($in, [CorrectEqn.Core.Latex.LatexMacros]::Empty); "OK $s" }
  catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "ERR $s $($e.Kind) $($e.Position) [$($e.Detail)] $($e.Message)" }
}
[Environment]::Exit(0)
