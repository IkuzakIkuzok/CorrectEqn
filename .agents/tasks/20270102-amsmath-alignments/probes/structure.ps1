# Probe for 20270102-amsmath-alignments: the OMML of alignat* / alignedat / xalignat*, the read-back of split with two
# pairs, and LatexInputReader.Read of the new display environments (covering whole paragraphs or not), with a copied
# Core (-Dll). Each line prints the result or the error (kind@position).
param([string]$Dll)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
function Err($e) { while ($e.InnerException) { $e = $e.InnerException }; if ($e.Kind) { "ERR $($e.Kind)@$($e.Position) $($e.Detail)" } else { "ERR $($e.GetType().Name) $($e.Message)" } }
function Om([string]$s, $kind) { @(([CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($s, $kind), [CorrectEqn.Core.Latex.LatexMacros]::Empty)).Descendants($m + 'oMath'))[0] }
function Xml($o) { $o.ToString([Xml.Linq.SaveOptions]::DisableFormatting) -replace ' xmlns(:\w+)?="[^"]*"', '' }
$d = [CorrectEqn.Core.MathMode]::Display; $i = [CorrectEqn.Core.MathMode]::Inline
$om = @{}
foreach ($c in @(@('alignat*', '\begin{alignat*}{2}a&=b&c&=d\end{alignat*}', $d), @('alignedat', '\begin{alignedat}{2}a&=b&c&=d\end{alignedat}', $i), @('xalignat*', '\begin{xalignat*}{2}a&=b&c&=d\end{xalignat*}', $d))) {
  try { $om[$c[0]] = Om $c[1] $c[2]; "$($c[1]) ($($c[2])) => $(Xml $om[$c[0]])" } catch { "$($c[1]) ($($c[2])) => $(Err $_.Exception)" }
}
if ($om['alignat*'] -and $om['alignedat']) { "alignat* and alignedat eqArr equal: " + [Xml.Linq.XNode]::DeepEquals(@($om['alignat*'].Elements())[0], @($om['alignedat'].Elements())[0]) }
foreach ($s in @('\begin{split}a&=b&c&=d\end{split}', '\begin{equation}\begin{split}a&=b&c&=d\end{split}\end{equation}', '\begin{split}a&=b\\c&=d\end{split}')) {
  try { "$s (Display) => " + [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write((Om $s $d), $d) } catch { "$s (Display) => $(Err $_.Exception)" }
}
foreach ($t in @('\begin{alignat*}{2}a&=b\end{alignat*}', '\begin{flalign}a&=b\end{flalign}', '\begin{xxalignat}{1}a&=b\end{xxalignat}')) {
  foreach ($w in @($true, $false)) {
    try { $r = [CorrectEqn.Core.LatexInputReader]::Read($t, $w); "Read $t covers=$w => $($r.Mode) [$($r.Body)]" } catch { "Read $t covers=$w => $(Err $_.Exception)" }
  }
}
