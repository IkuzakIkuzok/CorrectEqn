# Converts each line of an input file with the given CorrectEqn.Core.dll (strict, -Mode, default Display) and prints
# the input, the math children (r(text nor sty b), box, boxPr, structures), the read-back (OmmlLatexWriter.Write; LF for
# newlines) and whether converting the read-back again gives the same paragraph. A copy of the 20261228-text-escapes
# script, used for 20261228-tag-escapes with main and probes/prototype.diff (output read in the terminal).
param([string]$Dll, [string]$InputFile, [string]$Mode = 'Display', [switch]$Approx)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
$w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
function Show-Chars([string]$t) { ($t.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or [int]$_ -lt 32) { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join '' }
function D($n) {
    $name = $n.Name.LocalName
    if ($name -eq 'r') {
        $p = @()
        if ($n.Descendants([Xml.Linq.XName]::Get('nor', $m)).Count) { $p += 'nor' }
        $sty = @($n.Descendants([Xml.Linq.XName]::Get('sty', $m)))[0]; if ($sty) { $p += 'sty=' + $sty.Attributes().Value }
        if ($n.Descendants([Xml.Linq.XName]::Get('b', $w)).Count) { $p += 'b' }
        if ($n.Attributes().Count) { $p += 'ATTR' }
        return 'r(' + (Show-Chars $n.Value) + $(if ($p) { ' ' + ($p -join ' ') } else { '' }) + ')'
    }
    if ($name.EndsWith('Pr')) { if ($name -eq 'boxPr') { return 'boxPr' } else { return '' } }
    $inner = (@($n.Elements()) | ForEach-Object { D $_ } | Where-Object { $_ }) -join ' '
    return "$name($inner)"
}
foreach ($latex in Get-Content -LiteralPath $InputFile -Encoding UTF8) {
    if (-not $latex -or $latex.StartsWith('#')) { continue }
    try {
        $source = [CorrectEqn.Core.LatexInput]::new($latex, $Mode)
        $p = if ($Approx) { [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($source, [CorrectEqn.Core.Latex.LatexMacros]::Empty).Paragraph } else { [CorrectEqn.Core.OmmlConverter]::Convert($source) }
        $math = @($p.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
        $dump = (@($math.Elements()) | ForEach-Object { D $_ } | Where-Object { $_ }) -join ' '
        $back = try { [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $Mode) } catch { 'REFUSED ' + $_.Exception.InnerException.Message }
        $again = try { $q = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($back, $Mode)); if ([Xml.Linq.XNode]::DeepEquals($q, $p)) { 'same' } else { 'DIFFERENT' } } catch { 'n/a' }
        "$latex`t$dump`t" + ($back -replace "`n", ' LF ') + "`t$again"
    } catch { "$latex`tERROR " + $(if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }) }
}
