# Prototype check for 20261227-amsmath-names: converts each source and writes it back with OmmlLatexWriter (the
# LaTeX editor's read-back), in display and inline mode. -Core: the CorrectEqn.Core.dll to load. Characters above
# U+007E in the result are shown as U+XXXX.
param([string]$Core = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll'))
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Core
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
function Show-Chars([string]$text) { ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
$thin = [string][char]0x2009
foreach ($source in '\liminf_n a_n', '\liminf\nolimits_n a', '\injlim_n A_n', '\projlim_{n} A_n', "\operatorname*{inj${thin}lim}_n A", '\coth x', '\operatorname{coth}x',
    '\operatornamewithlimits{arg\,max}_x f', '\Hat{x}', '\Vec x', '\hdots', 'a,\hdots,b', '\injlim\nolimits_n A',
    '\boldsymbol{\injlim}_n A', '\color{red}\injlim_n A') {
    foreach ($mode in 'Display', 'Inline') {
        try {
            $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($source, $mode), [CorrectEqn.Core.Latex.LatexMacros]::Empty)
            $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write(@($p.Descendants($m + 'oMath'))[0], [CorrectEqn.Core.MathMode]::$mode)
        } catch { $back = 'error ' + $_.Exception.InnerException.Message }
        "{0,-8} {1,-40} -> {2}" -f $mode, (Show-Chars $source), (Show-Chars $back)
    }
}
