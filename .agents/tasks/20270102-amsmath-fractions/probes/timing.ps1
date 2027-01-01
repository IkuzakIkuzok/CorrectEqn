# Times display conversion of deep, wide and long inputs with a copied Core (-Dll).
param([string]$Dll)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
function T([string]$name, [string]$s) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  try { $null = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($s, [CorrectEqn.Core.MathMode]::Display), [CorrectEqn.Core.Latex.LatexMacros]::Empty); $r = 'ok' } catch { $e=$_.Exception; while($e.InnerException){$e=$e.InnerException}; $r = "ERR $($e.Kind)" }
  "{0,-34} len={1,6} {2,8} ms {3}" -f $name, $s.Length, $sw.ElapsedMilliseconds, $r
}
$wide = 'x+' * 40
T 'deep 200, infix at bottom' (('{' + $wide) * 200 + 'a\over b' + ('}' * 200))
T 'deep 200, no infix' (('{' + $wide) * 200 + 'a' + ('}' * 200))
T 'deep 200, infix at top' ('c\over ' + ('{' + $wide) * 200 + 'a' + ('}' * 200))
T 'deep 200, infix in every group' (('{' + $wide + 'q\over ') * 200 + 'a' + ('}' * 200))
T 'flat 20000 items + over' (('x+' * 10000) + '\over b')
T 'flat 20000 items' (('x+' * 10000) + 'b')
T 'deep 200, \frac in every group' (('{' + $wide + '\frac{q}{') * 200 + 'a' + ('}}' * 200))
T 'deep 100, infix in every group' (('{' + $wide + 'q\over ') * 100 + 'a' + ('}' * 100))
T 'deep 100, \frac in every group' (('{' + $wide + '\frac{q}{') * 100 + 'a' + ('}}' * 100))
# Strict and approximate conversion of very deep and very long inputs (TA: name, source, approximate).
function TA([string]$name, [string]$s, [bool]$approx) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $i = [CorrectEqn.Core.LatexInput]::new($s, [CorrectEqn.Core.MathMode]::Display)
  try { if ($approx) { $null = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($i, [CorrectEqn.Core.Latex.LatexMacros]::Empty).Paragraph } else { $null = [CorrectEqn.Core.OmmlConverter]::Convert($i) }; $r='ok' } catch { $e=$_.Exception; while($e.InnerException){$e=$e.InnerException}; $r = "ERR $($e.Kind)@$($e.Position)" }
  "{0,-40} approx={1} {2,8} ms {3}" -f $name, $approx, $sw.ElapsedMilliseconds, $r
}
foreach ($a in $false, $true) {
  TA '100000 { + a\over b' (('{' * 100000) + 'a\over b' + ('}' * 100000)) $a
  TA '100000 x\over{ ' (('x\over{' * 100000) + 'a' + ('}' * 100000)) $a
  TA '100000 \left( + a\over b' (('\left(' * 100000) + 'a\over b' + ('\right)' * 100000)) $a
  TA '100000 \root{ ' (('\root{' * 100000) + '3}\of x') $a
  TA '30000 {a\over b}' (('{a\over b}' * 30000)) $a
  TA '30000 \root 3\of x' (('\root 3\of x' * 30000)) $a
}
TA '30000 {\frac{a}{b}}' (('{\frac{a}{b}}' * 30000)) $false
TA '30000 \sqrt[3]{x}' (('\sqrt[3]{x}' * 30000)) $false
