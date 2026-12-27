# Prototype check for 20261227-amsmath-names: read-back of function names written with \operatorname / \operatorname*
# (with or without the star the name usually has), and whether the written text converts to the same OMML.
# -Core: the CorrectEqn.Core.dll to load. Characters above U+007E are shown as <U+XXXX>.
param([string]$Core = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll'))
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Core
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$empty = [CorrectEqn.Core.Latex.LatexMacros]::Empty
function Show-Chars([string]$text) { ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
$thin = [string][char]0x2009
foreach ($source in "\operatorname{inj${thin}lim}_n A", "\operatorname*{inj${thin}lim}_n A", "\operatorname{proj${thin}lim}_n A",
    '\operatorname*{coth}_n A', '\operatorname{coth}_n A', '\coth_n A', '\injlim\limits_n A', '\liminf_n a', '\operatorname{liminf}_n a') {
    foreach ($mode in 'Display', 'Inline') {
        $latex = [CorrectEqn.Core.LatexInput]::new($source, $mode)
        try { $p = [CorrectEqn.Core.OmmlConverter]::Convert($latex, $empty) } catch { "{0,-8} {1,-38} -> error {2}" -f $mode, (Show-Chars $source), $_.Exception.InnerException.Kind; continue }
        $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write(@($p.Descendants($m + 'oMath'))[0], [CorrectEqn.Core.MathMode]::$mode)
        $again = try { [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($back, $mode), $empty).ToString() } catch { 'error' }
        "{0,-8} {1,-38} -> {2,-34} same OMML: {3}" -f $mode, (Show-Chars $source), (Show-Chars $back), ($again -eq $p.ToString())
    }
}
