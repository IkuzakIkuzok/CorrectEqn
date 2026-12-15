<#
.SYNOPSIS
Converts LaTeX samples with a given CorrectEqn.Core.dll and times how long a hidden Word takes to insert, lay out and
render each result.

.DESCRIPTION
The samples file has the format of tools/Invoke-ConversionRender.ps1: one sample per line, an id, Inline or Display,
and the LaTeX body, separated by tabs; blank lines and lines starting with # are skipped. Each sample is converted
with OmmlConverter.Convert (strict) and inserted with Range.InsertXML into its own new document of a separate hidden
Word. Then the script times three steps separately:
- insert: Range.InsertXML;
- layout: Range.Information and Document.ComputeStatistics, which make Word lay the page out;
- render: Range.EnhMetaFileBits of the equation.
Word spends the time of deeply nested equations in layout and rendering, not in InsertXML (docs/WORD-BEHAVIOR.md,
"Nesting depth").

For each sample the script writes one line to the console and to layout.log in OutDir: the start time, the id and
then either the three times or the conversion error. The id is written before the sample is inserted, so a sample that
takes long can be identified while it runs. The rendering is saved as <id>.png in OutDir, so two builds can be
compared pixel by pixel. Inline samples are set between text, as in tools/Invoke-ConversionRender.ps1.

Word must not be running: a second Word.Application can attach to the user's Word, and the script quits the Word it
uses at the end.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/Measure-EquationLayout.ps1 -Samples tools/render-samples/layout-chains.tsv
powershell -ExecutionPolicy Bypass -File tools/Measure-EquationLayout.ps1 -Samples tools/render-samples/layout-chains.tsv `
    -Dll $env:TEMP\base\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll -OutDir $env:TEMP\layout-base
#>
param(
    [Parameter(Mandatory = $true)][string]$Samples,
    # Default: the built Release of this repository.
    [string]$Dll,
    [string]$OutDir = (Join-Path $env:TEMP 'CorrectEqn-layout')
)

$ErrorActionPreference = 'Stop'
# $PSScriptRoot is empty in parameter defaults in Windows PowerShell 5.1.
if (-not $Dll) { $Dll = Join-Path $PSScriptRoot '..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll' }
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Close Word first: the script starts its own hidden Word.' }
if (-not (Test-Path $Dll)) { throw "CorrectEqn.Core.dll not found: $Dll" }
Add-Type -AssemblyName System.Xml.Linq
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Resolve-Path $Dll).Path
New-Item -ItemType Directory -Force $OutDir | Out-Null
Remove-Item (Join-Path $OutDir '*') -Include '*.png', 'layout.log' -ErrorAction SilentlyContinue
$log = Join-Path $OutDir 'layout.log'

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

# Writes the start of a sample's line now and the rest when it is known, to the console and the log.
function Write-Start([string]$text) {
    $line = "$(Get-Date -Format HH:mm:ss) $text"
    Write-Host -NoNewline "$line ... "
    $line
}
function Write-End([string]$start, [string]$result) {
    Write-Host $result
    Add-Content -LiteralPath $log -Value "$start $result" -Encoding UTF8
}
function Format-Seconds([Diagnostics.Stopwatch]$watch) { '{0:0.0} s' -f $watch.Elapsed.TotalSeconds }

function Save-Rendering([byte[]]$bits, [string]$path) {
    $metafile = New-Object System.Drawing.Imaging.Metafile((New-Object IO.MemoryStream(, $bits)))
    $bitmap = New-Object System.Drawing.Bitmap($metafile.Width, $metafile.Height)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.Clear([System.Drawing.Color]::White)
    $graphics.DrawImage($metafile, 0, 0, $metafile.Width, $metafile.Height)
    $graphics.Dispose()
    $bitmap.Save($path)
    $bitmap.Dispose()
    $metafile.Dispose()
}

$word = New-Object -ComObject Word.Application
try {
    if ($word.Documents.Count -ne 0) { throw 'Attached to a Word that has documents open; stopping without quitting it.' }
    foreach ($line in Get-Content $Samples -Encoding UTF8) {
        if ($line.Trim() -eq '' -or $line.StartsWith('#')) { continue }
        $id, $mode, $latex = $line.Split("`t", 3)
        $start = Write-Start "[$id] $mode"
        try {
            $paragraph = [CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($latex, [CorrectEqn.Core.MathMode]$mode)))
        }
        catch {
            $exception = $_.Exception
            while ($exception.InnerException) { $exception = $exception.InnerException }
            Write-End $start "conversion failed: $($exception.Kind) at $($exception.Position)"
            continue
        }
        if ($mode -eq 'Inline') {
            $paragraph.AddFirst((New-TextRun 'text before '))
            $paragraph.Add((New-TextRun ' text after'))
        }
        $doc = $word.Documents.Add()
        try {
            $watch = [Diagnostics.Stopwatch]::StartNew()
            $doc.Range(0, 0).InsertXML($head + $paragraph.ToString([System.Xml.Linq.SaveOptions]::DisableFormatting) + $tail)
            $insert = Format-Seconds $watch
            $watch.Restart()
            $null = $doc.Content.Information(6) # wdVerticalPositionRelativeToPage
            $null = $doc.ComputeStatistics(2) # wdStatisticPages
            $layout = Format-Seconds $watch
            $watch.Restart()
            $bits = $doc.OMaths.Item(1).Range.EnhMetaFileBits
            $render = Format-Seconds $watch
            Save-Rendering $bits (Join-Path $OutDir "$id.png")
            Write-End $start "insert $insert, layout $layout, render $render"
        }
        catch { Write-End $start "Word failed: $($_.Exception.Message)" }
        finally { $doc.Close([ref]0) }
    }
}
finally {
    $word.Quit([ref]0)
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}
