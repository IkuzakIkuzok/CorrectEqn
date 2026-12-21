param([string]$Core)
$a = [Reflection.Assembly]::LoadFrom($Core)
$src = $a.GetType('CorrectEqn.Core.EquationSource')
$macros = $a.GetType('CorrectEqn.Core.Latex.LatexMacros')::Empty
$cover = [Func[bool]] { $true }
$samples = @(
  ('$$\begin{aligned}a&=b\\' + "`n" + 'c&=d\end{aligned}$$'),
  ('$$\begin{cases}x & y\\' + "`n" + '  z & w\end{cases}$$'),
  ('$$a +' + "`n" + '\frac{1}{$$'),
  ('$$x' + "`n" + '% comment' + "`n" + '+y$$')
)
foreach ($s in $samples) {
  $r1 = $src::Read($s.Replace("`n", "`r`n"), $cover, $macros)
  $r2 = $src::Read($s, $cover, $macros)
  $p = $r1.PSObject.Properties.Name -join ','
  $o1 = ($r1 | Format-List * | Out-String); $o2 = ($r2 | Format-List * | Out-String)
  $lc1 = if ($r1.Error) { $src::LineAndColumn($s.Replace("`n", "`r`n"), $r1.ErrorPosition) } else { '' }
  $lc2 = if ($r2.Error) { $src::LineAndColumn($s, $r2.ErrorPosition) } else { '' }
  "{0}`n  CRLF kind={1} error={2} at {3}`n  LF   kind={4} error={5} at {6}`n  identical omml: {7}" -f ($s -replace "`n",'\n'), $r1.Kind, $r1.Error.Message, $lc1, $r2.Kind, $r2.Error.Message, $lc2, ([string]$r1.Paragraph -eq [string]$r2.Paragraph)
}
"props: " + ($r1.PSObject.Properties.Name -join ',')
