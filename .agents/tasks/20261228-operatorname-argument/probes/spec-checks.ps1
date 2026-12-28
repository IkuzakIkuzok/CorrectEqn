# Checks for spec rows of 20261228-operatorname-argument not covered by names.ps1, run against the prototype's
# CorrectEqn.Core.dll (-Dll). Output: one line per check.
param([Parameter(Mandatory = $true)][string]$Dll)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$empty = [CorrectEqn.Core.Latex.LatexMacros]::Empty
function Convert-Latex([string]$latex, [string]$mode, $macros = $empty) { [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($latex, $mode), $macros) }
function Name-Of($p) { (@($p.Descendants($m + 'fName')) | Select-Object -First 1).Descendants($m + 't') | Select-Object -First 1 }
function Show([string]$t) { ($t.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
function Round-Trip($p, [string]$mode) {
    $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write(@($p.Descendants($m + 'oMath'))[0], [CorrectEqn.Core.MathMode]::$mode)
    $again = Convert-Latex $w $mode
    '{0}  same OMML: {1}' -f $w, [Xml.Linq.XNode]::DeepEquals($p, $again)
}
# P3
foreach ($c in @(@('\DeclareMathOperator{\x}{a\,b}', '\x y', '\operatorname{a\,b}y', 'Inline'), @('\DeclareMathOperator*{\x}{a\,b}', '\x_n y', '\operatorname*{a\,b}_n y', 'Display'))) {
    $macros = [CorrectEqn.Core.Latex.LatexMacros]::Parse($c[0])
    $a = Convert-Latex $c[1] $c[3] $macros; $b = Convert-Latex $c[2] $c[3]
    'P3 {0} | {1} vs {2}: same {3}, name [{4}]' -f $c[0], $c[1], $c[2], [Xml.Linq.XNode]::DeepEquals($a, $b), (Show (Name-Of $a).Value)
}
# P4
$approx = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately([CorrectEqn.Core.LatexInput]::new('\operatorname{arg\,max}x', 'Inline'), $empty).Paragraph
'P4 approximate equals strict: {0}, name [{1}]' -f [Xml.Linq.XNode]::DeepEquals($approx, (Convert-Latex '\operatorname{arg\,max}x' Inline)), (Show (Name-Of $approx).Value)
# P2 display
foreach ($s in '\operatorname{a\backslash b}x', '\operatorname{\backslash}x') { 'P2 display {0}: name [{1}]' -f $s, (Name-Of (Convert-Latex $s Display)).Value }
# W2
foreach ($s in '\operatorname*{arg\,max}_x f', '\operatorname*{a\backslash b}_x f') { 'W2 display {0} -> {1}' -f $s, (Round-Trip (Convert-Latex $s Display) Display) }
# W3 / W4 / W5 procedure
foreach ($c in @(@('\operatorname*{z}_x f', 'arg\,max'), @('\operatorname{z}x', 'a b'), @('\operatorname{z}y', '\{x\}\#\%\&\_\$'), @('\operatorname*{z}_n a', '\mathrm{y}'),
    @('\operatorname{z}x', '\backslash'), @('\operatorname{z}x', 'a:b|c/d<e\colon f\vert g'), @('\operatorname{z}x', 'a~b'), @('\operatorname{z}x', 'a^b'))) {
    $p = Convert-Latex $c[0] Inline
    (Name-Of $p).Value = $c[1]
    try {
        $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write(@($p.Descendants($m + 'oMath'))[0], [CorrectEqn.Core.MathMode]::Inline)
        $again = Convert-Latex $w Inline
        'W3 {0} name [{1}] -> {2}  same OMML: {3}, reread name [{4}]' -f $c[0], $c[1], $w, [Xml.Linq.XNode]::DeepEquals($p, $again), (Name-Of $again).Value
    } catch { 'W3 {0} name [{1}] -> {2}' -f $c[0], $c[1], $_.Exception.InnerException.GetType().Name }
}
# E1 extra
foreach ($s in '\operatorname{\operatorname{x}}x') {
    try { $null = Convert-Latex $s Inline; "E1 $s converts" } catch { $e = $_.Exception.InnerException; 'E1 {0}: {1} at {2}, [{3}]' -f $s, $e.Kind, $e.Position, $e.Detail }
}
# E2
$r = [CorrectEqn.Core.EquationSource]::Read('\operatorname{\alhpa}x', { $true }, $empty)
'E2 correction: {0} -> {1}, text {2}' -f $r.Correction.Original, $r.Correction.Replacement, $r.Correction.Text
# W6: the documented rewrite of an old name, display
$p = Convert-Latex '\operatorname*{z}_x f' Display
(Name-Of $p).Value = 'arg\,max'
$w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write(@($p.Descendants($m + 'oMath'))[0], [CorrectEqn.Core.MathMode]::Display)
$edited = $w.Replace('\backslash,', '\,')
'W6 old arg\,max display -> {0}; edited {1}: same OMML as \operatorname*{{arg\,max}}_x f: {2}' -f $w, $edited, [Xml.Linq.XNode]::DeepEquals((Convert-Latex $edited Display), (Convert-Latex '\operatorname*{arg\,max}_x f' Display))
# A1: \& in a name inside an alignment row (issue #37), converter and writer only
foreach ($s in '\begin{aligned}\operatorname{a\&b}x&=c\end{aligned}', '\begin{aligned}\operatorname{a\&b}x&=c\\d&=e\end{aligned}') {
    try { $p = Convert-Latex $s Display; 'A1 {0}: name [{1}] -> {2}' -f $s, (Name-Of $p).Value, ((Round-Trip $p Display) -replace "`r?`n", ' | ') }
    catch { 'A1 {0}: {1}' -f $s, $_.Exception.InnerException.Message }
}
# E1: every error row in both conversions, and what EquationSource.Read offers (whole paragraph)
foreach ($s in '\operatorname{a^b}x', '\operatorname{a_b}x', '\operatorname{a&b}x', '\operatorname{a#b}x', '\operatorname{a$b}x', '\operatorname{a\\b}x',
    '\operatorname{\mathrm{y}}x', '\operatorname{\frac12}x', '\operatorname{\sum}x', '\operatorname{\text{a}}x', '\operatorname{\color{red}a}x', '\operatorname{\limits}x',
    '\operatorname{\operatorname{x}}x', '\operatorname{\alhpa}x', '\operatorname{\rm a}x', '\operatorname{\@}x', '\operatorname{\varinjlim}x', '\operatorname{a', '\operatorname*{x', '\operatorname x') {
    $in = [CorrectEqn.Core.LatexInput]::new($s, 'Inline')
    $strict = try { $null = [CorrectEqn.Core.OmmlConverter]::Convert($in, $empty); 'converts' } catch { $e = $_.Exception.InnerException; '{0} at {1} [{2}]' -f $e.Kind, $e.Position, $e.Detail }
    $approx = try { $null = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($in, $empty); 'converts' } catch { $e = $_.Exception.InnerException; '{0} at {1} [{2}]' -f $e.Kind, $e.Position, $e.Detail }
    $read = [CorrectEqn.Core.EquationSource]::Read('$' + $s + '$', { $true }, $empty)
    'E1 {0,-36} strict: {1}; approximate: {2}; Read: {3}, approximation {4}, correction {5}' -f $s, $strict, $approx, $read.Kind,
        $(if ($read.Approximation) { 'yes' } else { 'none' }), $(if ($read.Correction) { $read.Correction.Text } else { 'none' })
}
