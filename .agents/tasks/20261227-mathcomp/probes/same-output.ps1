# Prototype check: does a table symbol give the same OMML as the character typed directly, and an upright Greek
# capital (sty p) the same as \mathrm{…} around it, in the places where number runs and operands can differ?
# \mathsterling (U+00A3) stands for the new text symbols, \Omega for \tcohm / \tcmu. Prints "same" or both outputs.
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll')
function Convert-Latex([string]$text, [string]$mode) {
    try { [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($text, $mode), [CorrectEqn.Core.Latex.LatexMacros]::Empty).ToString() }
    catch { 'error ' + $_.Exception.InnerException.Kind }
}
$pound = [string][char]0xA3
$places = 'X', '5X', 'X5', '5X3', '5.2X', '-5X', 'aX', 'X^2', 'x^X', '5X^2', '\frac{5X}{2}', '\sqrt{X}', '5\,X', '(5X)', 'X_i', '\sum X', '5X+1', '\left(5X\right)', '5\times X'
foreach ($mode in 'Inline', 'Display') {
    foreach ($place in $places) {
        foreach ($pair in @(@('\mathsterling', $pound), @('\Omega', '\mathrm{\Omega}'))) {
            $a = $place.Replace('X', $pair[0] + ' ').Replace('  ', ' '); $b = $place.Replace('X', $pair[1])
            $x = Convert-Latex $a $mode; $y = Convert-Latex $b $mode
            if ($x -eq $y) { "$mode | $a = $b : same" } else { "$mode | $a vs $b : DIFFER`n  $x`n  $y" }
        }
    }
}
