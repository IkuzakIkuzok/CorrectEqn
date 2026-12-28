# Converts each case with the given CorrectEqn.Core.dll, writes it back (OmmlLatexWriter.Write) and converts the
# result again; reports the read-back and whether the two paragraphs are equal. Results: result-roundtrip-main.txt
# (main 57fb28e/c774979) and result-roundtrip-b.txt (prototype-b.diff).
param([string]$Dll, [string]$Out)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
$cases = @('a\&b', '\&', 'a\;\&\;b', '\&:=b', '1:\&', '\&=b', 'a\&=b', '\&^2', 'x_\&', '\&\&', '\&!', '\mathrm{a\&b}', '\color{red}\&', '\left(\&\right)', '\frac{\&}{2}', '\begin{aligned}a\&b&=c\\dd&=e\end{aligned}', '\begin{aligned}a&=b\&c\\dd&=\&\end{aligned}', '\begin{aligned}a\;\&\;b&=c\end{aligned}', '\begin{gathered}a\&b\\c\end{gathered}', '\begin{cases}a\&b&c\end{cases}', '\begin{aligned}\&&=c\end{aligned}', '\begin{aligned}a&\&=c\end{aligned}', '\begin{aligned}{a\&b}&=c\end{aligned}', '\begin{aligned}\mathrm{a\&b}&=c\end{aligned}', '\begin{aligned}\textcolor{red}{a\&b}&=c\end{aligned}', '\begin{aligned}\mathbf{\&}&=c\end{aligned}', '\begin{aligned}\color{red}a\&b&=c\end{aligned}', '\begin{aligned}\&:=b&=c\end{aligned}', '\begin{aligned}\&\&&=c\end{aligned}', '\begin{aligned}\&^2&=c\end{aligned}', '\begin{aligned}\frac{a\&b}{2}&=c\end{aligned}', '\begin{aligned}{\scriptstyle a\&b}&=c\end{aligned}', '\begin{aligned}\text{a&b}&=c\end{aligned}', '\begin{align}a\&b&=c\label{x}\\d&=e\end{align}', '\begin{split}a\&b&=c\\d&=e\end{split}', '\begin{multline}a\&b\\c\end{multline}', 'a\&b\tag{1}', '\xrightarrow[x]{a\&b}', '\xrightarrow[a\&b]{x}', '\begin{aligned}a\xrightarrow[x]{\&}b&=c\end{aligned}', '\begin{aligned}\begin{aligned}a\&b&=c\end{aligned}&=d\end{aligned}')
$lines = foreach ($b in $cases) { foreach ($mode in 'Inline', 'Display') {
  $md = [CorrectEqn.Core.MathMode]$mode
  try {
    $p = [CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($b, $md)))
    $math = @($p.Descendants($m + 'oMath'))[0]
    $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $md)
    $p2 = [CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($w, $md)))
    $same = [Xml.Linq.XNode]::DeepEquals($p, $p2)
    "$mode`t$b`t$($w -replace "`n", ' / ')`t$(if ($same) { 'same' } else { 'DIFFERENT' })"
  } catch { "$mode`t$b`tERROR $($_.Exception.InnerException.GetType().Name): $($_.Exception.InnerException.Message)" }
} }
$lines | Set-Content -LiteralPath $Out -Encoding UTF8
