<#
.SYNOPSIS
Converts LaTeX samples with the built converter and renders the results in a hidden Word, to check by eye how
equations look (the render checks of the task specs).

.DESCRIPTION
The samples file has one sample per line: an id, Inline or Display, and the LaTeX body, separated by tabs. Blank lines
and lines starting with # are skipped. Each sample is converted with OmmlConverter.Convert from the built
CorrectEqn.Core.dll (strict conversion; a sample that fails stops the script). Inline samples get text before and
after them, so Word sets them as inline math.

The results are rendered by tools/Invoke-OmmlProbe.ps1, which writes sheet<n>.png (each sample labeled with its id and
LaTeX) and probe.docx to OutDir. Word must not be running. Manual math breaks do not show in the hidden Word's
rendering (see Invoke-OmmlProbe.ps1).

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/Invoke-ConversionRender.ps1 -Samples tools/render-samples/style-switches.tsv
#>
param(
    [Parameter(Mandatory = $true)][string]$Samples,
    [string]$Configuration = 'Release',
    [string]$OutDir = (Join-Path $env:TEMP 'CorrectEqn-conversion-render')
)

$ErrorActionPreference = 'Stop'
$dll = Join-Path $PSScriptRoot "..\CorrectEqn.Core\bin\$Configuration\net472\CorrectEqn.Core.dll"
if (-not (Test-Path $dll)) { throw "Build CorrectEqn.Core ($Configuration) first: $dll not found." }
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path (Resolve-Path $dll).Path
New-Item -ItemType Directory -Force $OutDir | Out-Null
Remove-Item (Join-Path $OutDir '*') -Include 'case*.xml', 'cases.json' -ErrorAction SilentlyContinue

$w = [System.Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
function New-TextRun([string]$text) {
    $t = New-Object System.Xml.Linq.XElement(($w + 't'), $text)
    $t.SetAttributeValue([System.Xml.Linq.XNamespace]::Xml + 'space', 'preserve')
    New-Object System.Xml.Linq.XElement(($w + 'r'), $t)
}

$head = '<?xml version="1.0" standalone="yes"?><pkg:package xmlns:pkg="http://schemas.microsoft.com/office/2006/xmlPackage">' +
    '<pkg:part pkg:name="/_rels/.rels" pkg:contentType="application/vnd.openxmlformats-package.relationships+xml"><pkg:xmlData>' +
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" ' +
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>' +
    '</Relationships></pkg:xmlData></pkg:part><pkg:part pkg:name="/word/document.xml" ' +
    'pkg:contentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"><pkg:xmlData>' +
    '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" ' +
    'xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"><w:body>'
$tail = '</w:body></w:document></pkg:xmlData></pkg:part></pkg:package>'

$cases = @()
foreach ($line in Get-Content $Samples -Encoding UTF8) {
    if ($line.Trim() -eq '' -or $line.StartsWith('#')) { continue }
    $id, $mode, $latex = $line.Split("`t", 3)
    $paragraph = [CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($latex, [CorrectEqn.Core.MathMode]$mode)))
    if ($mode -eq 'Inline') {
        $paragraph.AddFirst((New-TextRun 'text before '))
        $paragraph.Add((New-TextRun ' text after'))
    }
    $label = "<w:p><w:r><w:t xml:space=`"preserve`">${id}: $([Security.SecurityElement]::Escape($latex))</w:t></w:r></w:p>"
    $xml = $head + $label + $paragraph.ToString([System.Xml.Linq.SaveOptions]::DisableFormatting) + $tail
    [IO.File]::WriteAllText((Join-Path $OutDir "case$($cases.Count).xml"), $xml, (New-Object Text.UTF8Encoding($false)))
    $cases += [pscustomobject]@{ id = $id; label = "$mode  $latex"; keys = @() }
}
[IO.File]::WriteAllText((Join-Path $OutDir 'cases.json'), (ConvertTo-Json @($cases)), (New-Object Text.UTF8Encoding($false)))

& (Join-Path $PSScriptRoot 'Invoke-OmmlProbe.ps1') -OutDir $OutDir -UseExistingCases
