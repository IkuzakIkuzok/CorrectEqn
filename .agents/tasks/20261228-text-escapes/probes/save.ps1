# Saves the math of each input (display, strict) converted by the given CorrectEqn.Core.dll, one line per input:
# the LaTeX, a tab, the m:oMath XML. Used with main for result-legacy.txt (20261228-text-escapes).
param([string]$Dll, [string]$InputFile, [string]$Out)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
$lines = foreach ($latex in Get-Content -LiteralPath $InputFile -Encoding UTF8) {
    if (-not $latex -or $latex.StartsWith('#')) { continue }
    $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($latex, 'Display'))
    $latex + "`t" + @($p.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0].ToString([Xml.Linq.SaveOptions]::DisableFormatting)
}
$lines | Set-Content -LiteralPath $Out -Encoding UTF8
