# (Copied from 20270102-amsmath-fractions.) Converts each line of a case file with a copied Core (-Dll): input <TAB> equivalent spelling <TAB> mode (inline when
# empty). Prints, for strict (S) and approximate (A) conversion, SAME/DIFF against the equivalent spelling (XNode.DeepEquals
# of the m:oMath), the approximation list (Original->Replacement(Kind)), or the error (kind@position detail); W is the
# writer's read-back of the strict result, and R whether strict conversion of that read-back gives the same m:oMath
# (added in 20270102-amsmath-stacks). -Macros: macro definitions (LatexMacros.Parse) used for every case.
param([string]$Dll, [string]$In, [string]$Macros = '')
[Console]::OutputEncoding = [Text.Encoding]::UTF8 # added in 20270102-amsmath-stacks: keep "…" in redirected output
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
$macroSet = if ($Macros) { [CorrectEqn.Core.Latex.LatexMacros]::Parse($Macros) } else { [CorrectEqn.Core.Latex.LatexMacros]::Empty }
function Conv([string]$s, $kind, [bool]$approx) {
  $i = [CorrectEqn.Core.LatexInput]::new($s, $kind)
  if ($approx) { $r = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($i, $macroSet); @($r.Paragraph.Descendants($m + 'oMath'))[0], $r.Approximations }
  else { @(([CorrectEqn.Core.OmmlConverter]::Convert($i, $macroSet)).Descendants($m + 'oMath'))[0], $null }
}
function Err($e) { while ($e.InnerException) { $e = $e.InnerException }; if ($e.Kind) { "ERR $($e.Kind)@$($e.Position) $($e.Detail)" } else { "ERR $($e.GetType().Name) $($e.Message)" } }
foreach ($line in Get-Content -LiteralPath $In -Encoding UTF8) {
  if (!$line -or $line.StartsWith('#')) { continue }
  $f = $line -split "`t"; $src = $f[0]; $same = if ($f.Count -gt 1) { $f[1] } else { '' }; $mode = if ($f.Count -gt 2 -and $f[2] -eq 'display') { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }
  $out = "$src"
  foreach ($approx in $false, $true) {
    try {
      $a, $list = Conv $src $mode $approx
      $tag = if ($approx) { 'A' } else { 'S' }
      if ($approx -and $list) { $out += "`t${tag}:approx[" + (($list | ForEach-Object { $_.Original + "->" + $_.Replacement + "(" + $_.Kind + ")" }) -join ';') + "]" }
      if ($same) {
        try { $b, $null = Conv $same $mode $approx; $out += "`t${tag}:" + $(if ([Xml.Linq.XNode]::DeepEquals($a, $b)) { 'SAME' } else { 'DIFF' }) } catch { $out += "`t${tag}:same-side " + (Err $_.Exception) }
      }
      if (!$approx) {
        try {
          $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($a, $mode); $out += "`tW=" + ($w -replace "`r?`n", '\n')
          try { $r, $null = Conv $w $mode $false; $out += "`tR=" + $(if ([Xml.Linq.XNode]::DeepEquals($a, $r)) { 'SAME' } else { 'DIFF' }) } catch { $out += "`tR=" + (Err $_.Exception) }
        } catch { $out += "`tW=" + (Err $_.Exception) }
      }
    } catch { $out += "`t" + $(if ($approx) { 'A:' } else { 'S:' }) + (Err $_.Exception) }
  }
  $out
}
