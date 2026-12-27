# Prototype checks for 20261227-amsmath-names: converts each pair of spellings in every place below, inline and
# display, and reports whether the OMML is the same. -Core: the CorrectEqn.Core.dll to load (main, or a scratch
# prototype); -Group: baseline (main: existing names against their \operatorname spelling) or new (the prototype).
# A third item 'approx' converts the left spelling approximately; 'implies' compares a\And b with a\implies b after
# replacing U+27F9 by &amp; in the OMML. A pair that gives the same error on both sides counts as the same and is listed.
param([string]$Core = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll'),
    [ValidateSet('baseline', 'new')][string]$Group = 'baseline')
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Core
$empty = [CorrectEqn.Core.Latex.LatexMacros]::Empty
function Convert-Latex([string]$text, [string]$mode, [bool]$approximately) {
    try {
        $input = [CorrectEqn.Core.LatexInput]::new($text, $mode)
        if ($approximately) { [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($input, $empty).Paragraph.ToString() }
        else { [CorrectEqn.Core.OmmlConverter]::Convert($input, $empty).ToString() }
    }
    catch { 'error ' + $_.Exception.InnerException.Kind }
}
$thin = [string][char]0x2009
$functionPlaces = 'X', 'X x', 'X(x)', 'X_n a_n', 'X^n a', 'X_n^m a', 'X\limits_n a', 'X\nolimits_n a', 'X x+y', 'a X b',
    '\frac{X x}{2}', 'X{x}', 'X\frac{1}{2}', '2X x', 'X X x', 'x^{X_n a}', '\color{red}X_n a'
$atomPlaces = 'X', 'a X b', 'X^2', 'x_X', '5X', 'X5', '\frac{X}{2}', '\sqrt{X}', '(X)', 'a+X', 'X+b', 'a=X',
    '\left(X\right)', 'X_i^2', '\sum X', '\color{red}X', '{X}', 'X X'
$pairs = if ($Group -eq 'baseline') {
    @(@('\cosh', '\operatorname{cosh}', 'f'), @('\deg', '\operatorname{deg}', 'f'), @('\liminf', '\operatorname*{liminf}', 'f'),
      @('\limsup', '\operatorname*{limsup}', 'f'), @('\varliminf', '\liminf', 'f', 'approx'), @('\varlimsup', '\limsup', 'f', 'approx'))
} else {
    @(@('\coth', '\operatorname{coth}', 'f'), @('\injlim', "\operatorname*{inj${thin}lim}", 'f'), @('\projlim', "\operatorname*{proj${thin}lim}", 'f'),
      @('\operatornamewithlimits{arg\,max}', '\operatorname*{arg\,max}', 'f'), @('\operatornamewithlimits{Tr}', '\operatorname*{Tr}', 'f'),
      @('\varinjlim', '\injlim', 'f', 'approx'), @('\varprojlim', '\projlim', 'f', 'approx'),
      @('\Hat{x}', '\hat{x}', 'a'), @('\Check{x}', '\check{x}', 'a'), @('\Tilde{x}', '\tilde{x}', 'a'), @('\Acute{x}', '\acute{x}', 'a'),
      @('\Grave{x}', '\grave{x}', 'a'), @('\Dot{x}', '\dot{x}', 'a'), @('\Ddot{x}', '\ddot{x}', 'a'), @('\Breve{x}', '\breve{x}', 'a'),
      @('\Bar{x}', '\bar{x}', 'a'), @('\Vec{x}', '\vec{x}', 'a'), @('\Hat x', '\hat x', 'a'), @('\Hat{\Vec{AB}}', '\hat{\vec{AB}}', 'a'),
      @('\hdots', '\ldots', 'a'), @('\And', '\implies', 'a', 'implies'))
}
$same = 0; $differ = 0
foreach ($p in $pairs) {
    $places = if ($p[2] -eq 'f') { $functionPlaces } else { $atomPlaces }
    $pairSame = 0
    foreach ($mode in 'Inline', 'Display') {
        foreach ($place in $places) {
            $a = $place.Replace('X', $p[0]); $b = $place.Replace('X', $p[1])
            $x = Convert-Latex $a $mode ($p[3] -eq 'approx'); $y = Convert-Latex $b $mode $false
            if ($p[3] -eq 'implies') { $y = $y.Replace([string][char]0x27F9, '&amp;') }
            if ($x -eq $y) { $same++; $pairSame++; if ($x.StartsWith('error')) { "$mode | $a and $b : both $x" } }
            else { $differ++; "$mode | $a vs $b : DIFFER`n  $x`n  $y" }
        }
    }
    "{0,-36} {1,-28} {2}/{3} same" -f $p[0], $p[1], $pairSame, (2 * $places.Count)
}
"$Group : $same same, $differ differ"
