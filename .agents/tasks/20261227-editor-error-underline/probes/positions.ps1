Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll')
$cases = '\alhpa + x', 'a}b', '\color{blah}{x}', 'x^', "x^`n", "x^`ny", '\frac{a}', '{x', '\begin{foo}x\end{foo}', 'x^2^3', '\left( x', '\sqrt[3', 'x \alhpa*', '\,\alhpa', ([char]::ConvertFromUtf32(0x1D465) + '}'), '\%}', 'x%c', '\begin{equation}x', '$x$ $y', 'a & b', '\\x', '\mathbb{\alpha}', '\label{a}\label{a}', '\textcolor{blah}{x}', '\sqrt[\uproot{2}3]{x}', 'x}%', '\left(x\right]'
foreach ($t in $cases) {
  $r = [CorrectEqn.Core.EquationSource]::Read($t, [Func[bool]]{ $false }, [CorrectEqn.Core.Latex.LatexMacros]::Empty)
  $p = $r.ErrorPosition
  $c = if ($r.Error -and $p -lt $t.Length) { [int][char]$t[$p] } else { '-' }
  "{0,-28} {1,-12} {2,-24} pos {3} char {4}" -f ($t -replace "`n",'\n'), $r.Kind, $r.Error.Kind, $p, $c
}
