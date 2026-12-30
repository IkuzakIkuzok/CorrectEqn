# Core-only check for issue #60: converts each source, joins runs the way Word does (indexes first,last,keep of the
# m:r elements in document order; the text goes into run keep, which keeps its properties), then calls
# OmmlLatexWriter.Write. -Bin names a folder holding CorrectEqn.Core.dll. Keep this file ASCII: Windows PowerShell 5.1
# reads it as ANSI; non-ASCII characters are built with [char].
param([string]$Bin)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path (Join-Path $Bin 'CorrectEqn.Core.dll')
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
function Show-Runs($math) { (@($math.Descendants($m + 'r')) | ForEach-Object { ($_.ToString('DisableFormatting') -replace ' xmlns:\w+="[^"]*"', '' -replace '</?m:r>', '' -replace 'm:val=', '') }) -join ' ' }
# Merge runs: $spec is 'first,last,keep' indexes into the top-level m:r list; text joined into run 'keep'.
function Merge($math, [int]$first, [int]$last, [int]$keep) {
  $runs = @($math.Descendants($m + 'r'))
  $text = ($runs[$first..$last] | ForEach-Object { $_.Element($m + 't').Value }) -join ''
  $target = $runs[$keep]
  $target.Element($m + 't').Value = $text
  $target.Element($m + 't').SetAttributeValue([Xml.Linq.XNamespace]::Xml + 'space', 'preserve')
  foreach ($i in $first..$last) { if ($i -ne $keep) { $runs[$i].Remove() } }
}
$cases = @(
  @('W1', 'x\in\mathbb{R}\tag{1}', 'Display', @(1,4,2)),
  @('W2', '\mathcal{L}\tag*{(A)}', 'Display', @(0,1,0)),
  @('W3', 'x\in\mathbb{R}', 'Inline', @(1,2,2)),
  @('W4', 'a,\mathbb{R},b', 'Inline', @(1,5,3)),
  @('W11', ('\mathbb{' + [char]0xE9 + '}+\mathcal{L}_{\mathbb{1}}'), 'Inline', $null),
  @('W5', '\mathcal{L}(x)', 'Inline', @(0,1,0)),
  @('W6', '\mathbb{R}^{n}\to\mathbb{R}', 'Inline', $null),
  @('W7', '\mathbb{\in}x', 'Inline', $null),
  @('W8', '\mathbb{A+B}', 'Inline', $null),
  @('W9', '\mathbb{R}\tag{1}', 'Display', $null),
  @('W10', '{\color{red}\mathbb{R}},\tag{1}', 'Display', $null),
  @('W12', '{\color{red}\mathbb{A+B}}', 'Inline', $null),
  @('W13', ('\mathbb{' + [char]::ConvertFromUtf32(0x1D504) + '+B}'), 'Inline', $null),
  @('W14', '\mathsf{a+b}', 'Inline', $null),
  @('W15', '\mathsf{\nabla}', 'Inline', $null),
  @('W16', '\boldsymbol{\mathsf{\nabla}}', 'Inline', $null),
  @('W17', '\mathbf{\mathsf{\partial}}', 'Inline', $null),
  @('W18', 'x\in\mathbb{R}', 'Display', @(1,2,2)),
  @('W19', '\mathbb{1.5}', 'Inline', $null),
  @('W20', '\mathtt{3.14}', 'Display', $null),
  @('W21', '\mathbb{1.}', 'Inline', $null),
  @('W22', '\mathbb{.5}', 'Inline', $null),
  @('W23', '\mathbb{1}.', 'Inline', @(0,1,0)),
  @('W24', '\mathbb{1.5}.', 'Inline', @(0,1,0))
)
foreach ($c in $cases) {
  $x = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($c[1], $c[2]))
  $math = @($x.DescendantsAndSelf($m + 'oMath'))[0]
  "== $($c[0]) $($c[1])"
  "   converter: $(Show-Runs $math)"
  if ($c[3]) { Merge $math $c[3][0] $c[3][1] $c[3][2]; "   merged:    $(Show-Runs $math)" }
  try { $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $c[2]) } catch { $w = "ERROR $($_.Exception.InnerException.Message)" }
  "   write: $w"
}
