# Converts each source with a copied Core, writes the OMML back to LaTeX, converts that again, and reports whether the
# second OMML equals the first exactly (no normalization), and the elements whose control colour differs.
param([string]$Dll, [string]$In, [string]$Out)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
function Convert-One([string]$source, $kind) {
    $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($source, $kind), [CorrectEqn.Core.Latex.LatexMacros]::Empty)
    @($p.Descendants($m + 'oMath'))[0]
}
function Get-Controls($math) {
    $w = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    @($math.Descendants($m + 'ctrlPr') | ForEach-Object {
        $_.Parent.Parent.Name.LocalName + ':' + $_.Element($w + 'rPr').Element($w + 'color').Attribute($w + 'val').Value }) -join ','
}
$lines = foreach ($line in Get-Content -LiteralPath $In -Encoding UTF8) {
    if (!$line -or $line.StartsWith('#')) { continue }
    $source, $mode = $line -split "`t"
    $kind = if ($mode -eq 'display') { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }
    try {
        $a = Convert-One $source $kind
        $written = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($a, $kind)
        $b = Convert-One $written $kind
        $same = [Xml.Linq.XNode]::DeepEquals($a, $b)
        "$source`t$(if ($same) { 'unchanged' } else { 'CHANGED' })`t$($written -replace "`r?`n", "\n")`tfirst[$(Get-Controls $a)]`tsecond[$(Get-Controls $b)]"
    }
    catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "$source`tERR $($e.Message)" }
}
$lines | Set-Content -LiteralPath $Out -Encoding UTF8
