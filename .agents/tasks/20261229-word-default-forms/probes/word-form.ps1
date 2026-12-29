# The simulated Word form of the converter's m:oMath, shared by writer-sweep.ps1 and word-forms.ps1 (dot-source after
# loading CorrectEqn.Core.dll and System.Xml.Linq). The differences WordOpenXML shows (WORD-BEHAVIOR.md and
# word-forms.ps1): U+2212, U+2217 and U+2032 read as - * ' in math runs outside text runs (m:nor) and the operator name
# proper; default chr U+23DF, pos bot and vertJc top left out of m:groupChrPr, and an m:groupChrPr left empty left out;
# default begChr (, sepChr | and endChr ) left out of m:dPr; pos bot left out of m:barPr.
$m = [CorrectEqn.Core.OpenXmlNamespaces]::Math
# The operator name proper: no m:sub, m:sup or m:lim lies between the run and its m:fName.
function Test-NameRun($t) {
    foreach ($a in $t.Ancestors()) {
        if ($a.Name -eq $m + 'fName') { return $true }
        if ($a.Name.Namespace -eq $m -and $a.Name.LocalName -in 'sub', 'sup', 'lim') { return $false }
    }
    $false
}
function Get-WordForm($o) {
    $x = New-Object Xml.Linq.XElement($o)
    foreach ($t in @($x.Descendants($m + 't'))) {
        $p = $t.Parent.Element($m + 'rPr'); if ($p -and $p.Element($m + 'nor')) { continue }; if (Test-NameRun $t) { continue }
        $t.Value = $t.Value.Replace([string][char]0x2212, '-').Replace([string][char]0x2217, '*').Replace([string][char]0x2032, "'")
    }
    foreach ($d in @(@('groupChrPr', 'chr', [string][char]0x23DF), @('groupChrPr', 'pos', 'bot'), @('groupChrPr', 'vertJc', 'top'), @('dPr', 'begChr', '('), @('dPr', 'sepChr', '|'), @('dPr', 'endChr', ')'), @('barPr', 'pos', 'bot'))) {
        @(@($x.Descendants($m + $d[0])) | ForEach-Object { @($_.Elements($m + $d[1])) } | Where-Object { $_.Attribute($m + 'val').Value -eq $d[2] }) | ForEach-Object { $_.Remove() }
    }
    @($x.Descendants($m + 'groupChrPr') | Where-Object { -not $_.HasElements }) | ForEach-Object { $_.Remove() }
    $x
}
