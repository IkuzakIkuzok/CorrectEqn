<#
Writes back hand-built m:oMath elements in the forms Word stores (word-roundtrip.ps1 of task
20261231-writer-roundtrip-gaps, result-word-*.txt here): Word drops m:sty "i" from every math run, also from function
names, and merges a bold number separator into the bold row text before it. Uses the given Core. Prints the case
name, then the written text or the writer's failure.
#>
param([string]$Dll)
Add-Type -Path $Dll
$ns = 'xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"'
function New-Run([string]$text, [string]$rPr = '') { if ($rPr) { "<m:r><m:rPr>$rPr</m:rPr><m:t>$text</m:t></m:r>" } else { "<m:r><m:t>$text</m:t></m:r>" } }
# An empty operand is <m:e/>, as Word and the converter write it.
function Func([string]$name, [string]$operand) { $e = if ($operand) { "<m:e>$operand</m:e>" } else { '<m:e/>' }; "<m:func><m:fName>$name</m:fName>$e</m:func>" }
$bold = '<m:sty m:val="b"/>'
$cases = [ordered]@{
    'G1 \mathit{\sin x}' = @('Inline', (Func (New-Run 'sin') (New-Run 'x')))
    'G2 \mathbf{\sin\mathit{x}}' = @('Inline', (Func (New-Run 'sin' $bold) (New-Run 'x')))
    'G3 \mathtt{\liminf\alpha}' = @('Inline', (Func (New-Run "lim$([char]0x2009)inf" '<m:scr m:val="monospace"/>') (New-Run ([string][char]0x3B1))))
    'G4 \mathit{\sin \mathrm{\liminf}}' = @('Inline', (Func (New-Run 'sin') (Func (New-Run "lim$([char]0x2009)inf" '<m:sty m:val="p"/>') '')))
    'G5 \mathit{\lim_{x}}' = @('Inline', (Func ('<m:sSub><m:e>' + (New-Run 'lim') + '</m:e><m:sub>' + (New-Run 'x') + '</m:sub></m:sSub>') ''))
    'G6 \mathit{\operatorname{foo}}' = @('Inline', (Func (New-Run 'foo') ''))
    'G7 \mathit{\sin x\mathbb{:=}y}' = @('Inline', (Func (New-Run 'sin') ((New-Run 'x') + '<m:box><m:e>' + (New-Run ':') + '</m:e></m:box><m:box><m:e>' + (New-Run '=') + '</m:e></m:box>' + (New-Run 'y'))))
    'G8 \mathit{1}' = @('Inline', (New-Run '1'))
    'G9 \mathbf{\begin{aligned}a&=b\tag{1}\end{aligned}} (display)' = @('Display',
        ('<m:eqArr><m:eqArrPr><m:maxDist m:val="1"/></m:eqArrPr><m:e>' + (New-Run 'a&amp;=b#(' $bold) + (New-Run '1' '<m:nor/>') + (New-Run ')' $bold) + '</m:e></m:eqArr>'))
}
foreach ($name in $cases.Keys) {
    $mode, $content = $cases[$name]
    $om = [Xml.Linq.XElement]::Parse("<m:oMath $ns>$content</m:oMath>")
    try { "$name -> [$([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, $mode) -replace "`n", ' ')]" }
    catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "$name -> FAIL $($e.Message)" }
}
[Environment]::Exit(0)
