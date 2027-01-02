# Render probe for 20270102-amsmath-alignments. Like tools/render/Invoke-ConversionRender.ps1, but each sample can
# change the converted OMML before it is rendered, to build the forms an implementation would write:
#   nogap   - remove the U+2003 runs that align puts before every second "&" (the alignat form);
#   maxdist - give every m:eqArr an m:eqArrPr with m:maxDist 1 (as numbered arrays have), without a number.
# Lines: id <TAB> mode (Inline/Display) <TAB> transforms (comma-separated, or -) <TAB> LaTeX.
# Uses the Core copied to -Dll; renders with tools/render/Invoke-OmmlProbe.ps1 -UseExistingCases into -OutDir.
param([string]$Dll, [string]$Samples, [string]$OutDir)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
. (Join-Path $repo 'tools\harness\FlatOpc.ps1')
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
$w = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
New-Item -ItemType Directory -Force $OutDir | Out-Null
Remove-Item (Join-Path $OutDir '*') -Include 'case*.xml', 'cases.json' -ErrorAction SilentlyContinue
function New-TextRun([string]$text) { New-Object Xml.Linq.XElement(($w + 'r'), (New-Object Xml.Linq.XElement(($w + 't'), $text))) }
$cases = @()
foreach ($line in Get-Content $Samples -Encoding UTF8) {
    if ($line.Trim() -eq '' -or $line.StartsWith('#')) { continue }
    $id, $mode, $transforms, $latex = $line.Split("`t", 4)
    $paragraph = [CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($latex, [CorrectEqn.Core.MathMode]$mode)))
    foreach ($transform in $transforms.Split(',')) {
        switch ($transform) {
            'nogap' {
                foreach ($t in @($paragraph.Descendants($m + 't'))) { if ($t.Value -eq [string][char]0x2003 -and $t.Parent.Parent.Name -eq ($m + 'e') -and $t.Parent.Parent.Parent.Name -eq ($m + 'eqArr')) { $t.Parent.Remove() } }
            }
            'maxdist' {
                foreach ($array in @($paragraph.Descendants($m + 'eqArr'))) {
                    if (-not $array.Element($m + 'eqArrPr')) { $array.AddFirst((New-Object Xml.Linq.XElement(($m + 'eqArrPr')))) }
                    $properties = $array.Element($m + 'eqArrPr')
                    if (-not $properties.Element($m + 'maxDist')) { $properties.Add((New-Object Xml.Linq.XElement(($m + 'maxDist'), (New-Object Xml.Linq.XAttribute(($m + 'val'), '1'))))) }
                }
            }
            '-' { }
            default { throw "Unknown transform $transform" }
        }
    }
    if ($mode -eq 'Inline') { $paragraph.AddFirst((New-TextRun 'text before ')); $paragraph.Add((New-TextRun ' text after')) }
    $label = "<w:p><w:r><w:t xml:space=`"preserve`">${id}: [$transforms] $([Security.SecurityElement]::Escape($latex))</w:t></w:r></w:p>"
    $xml = New-FlatOpcPackage ($label + $paragraph.ToString([Xml.Linq.SaveOptions]::DisableFormatting))
    [IO.File]::WriteAllText((Join-Path $OutDir "case$($cases.Count).xml"), $xml, (New-Object Text.UTF8Encoding($false)))
    $cases += [pscustomobject]@{ id = $id; label = "$mode [$transforms] $latex"; keys = @() }
}
[IO.File]::WriteAllText((Join-Path $OutDir 'cases.json'), (ConvertTo-Json @($cases)), (New-Object Text.UTF8Encoding($false)))
& (Join-Path $repo 'tools\render\Invoke-OmmlProbe.ps1') -OutDir $OutDir -UseExistingCases
