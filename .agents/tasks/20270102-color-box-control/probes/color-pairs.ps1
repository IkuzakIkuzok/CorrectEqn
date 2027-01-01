# For each body X, converts \textcolor{red}{X} and \color{red}X with a copied Core and reports where their OMML differs
# (the elements whose properties hold a control colour in one and not the other), plus the writer's read-back of each.
param([string]$Dll, [string]$In, [string]$Out)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
function Convert-One([string]$source, [string]$mode) {
    $kind = if ($mode -eq 'display') { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }
    $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($source, $kind), [CorrectEqn.Core.Latex.LatexMacros]::Empty)
    $math = @($p.Descendants($m + 'oMath'))[0]
    $written = try { [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $kind) } catch { 'WRITE-ERR ' + $_.Exception.InnerException.Message }
    [pscustomobject]@{ Math = $math; Written = $written }
}
function Get-Controls($math) {
    @($math.Descendants($m + 'ctrlPr') | ForEach-Object { $_.Parent.Parent.Name.LocalName }) -join ','
}
$lines = foreach ($line in Get-Content -LiteralPath $In -Encoding UTF8) {
    if (!$line -or $line.StartsWith('#')) { continue }
    $body, $mode = $line -split "`t"
    try {
        $a = Convert-One "\textcolor{red}{$body}" $mode
        $b = Convert-One "\color{red}$body" $mode
        $same = [Xml.Linq.XNode]::DeepEquals($a.Math, $b.Math)
        "$body`t$(if ($same) { 'same' } else { 'DIFF' })`ttextcolor[$(Get-Controls $a.Math)]`tcolor[$(Get-Controls $b.Math)]`t$($a.Written)`t$($b.Written)"
    }
    catch { "$body`tERR $($_.Exception.InnerException.Message)" }
}
$lines | Set-Content -LiteralPath $Out -Encoding UTF8
