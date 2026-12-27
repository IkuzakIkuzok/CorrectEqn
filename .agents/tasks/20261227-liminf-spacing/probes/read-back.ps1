# Prototype check for 20261227-liminf-spacing: converts each source with -Old (main) and -New (the prototype), then
# writes each OMML back with the prototype's OmmlLatexWriter, and reports whether the written text converts (with the
# prototype) to the same OMML. "old OMML" stands for equations already in documents. Characters above U+007E are shown
# as <U+XXXX>. Both DLLs are loaded into separate PowerShell processes; text crosses between them as Base64 UTF-8.
param([string]$Old, [string]$New, [string]$Which, [string]$Mode, [string]$Source)
if ($Which) {
    Add-Type -AssemblyName System.Xml.Linq
    Add-Type -Path $(if ($Which -eq 'old') { $Old } else { $New })
    $text = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($Source, $Mode), [CorrectEqn.Core.Latex.LatexMacros]::Empty).ToString([Xml.Linq.SaveOptions]::DisableFormatting)
    [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($text))
    return
}
function Show-Chars([string]$text) { ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
$writer = {
    param($New, $Mode, $Xml)
    Add-Type -AssemblyName System.Xml.Linq
    Add-Type -Path $New
    $m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
    $Xml = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Xml))
    function Show-Chars([string]$text) { ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
    $p = [Xml.Linq.XElement]::Parse($Xml)
    try {
        $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write(@($p.Descendants($m + 'oMath'))[0], [CorrectEqn.Core.MathMode]::$Mode)
        $again = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($back, $Mode), [CorrectEqn.Core.Latex.LatexMacros]::Empty)
        $name = (@($p.Descendants($m + 'fName'))[0].Descendants($m + 't') | ForEach-Object { $_.Value }) -join ''
        @((Show-Chars $back), ($again.ToString([Xml.Linq.SaveOptions]::DisableFormatting) -eq $Xml), (Show-Chars $name))
    } catch { @('refused: ' + $_.Exception.InnerException.Message, $false, '') }
}
foreach ($source in '\liminf_n a_n', '\limsup_{n} a_n', '\liminf\nolimits_n a', '\limsup\limits_n a', '\operatorname*{liminf}_n a', '\operatorname{limsup}x', '\boldsymbol{\liminf}_n a') {
    foreach ($mode in 'Display', 'Inline') {
        foreach ($which in 'old', 'new') {
            $xml = powershell -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -Old $Old -New $New -Which $which -Mode $mode -Source $source
            $r = powershell -NoProfile -Command $writer -args $New, $mode, ($xml -join '')
            "{0,-8} {1,-28} {2} OMML name [{3}] -> {4}  same OMML: {5}" -f $mode, $source, $which, $r[2], $r[0], $r[1]
        }
    }
}
