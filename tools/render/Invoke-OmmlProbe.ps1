<#
.SYNOPSIS
Renders hand-written OMML cases in a hidden Word and checks which properties survive insertion and a save and reopen
(the probe behind docs/OMML-COVERAGE.md).

.DESCRIPTION
tools/render/omml-probe-cases.py writes the cases (Python 3 must be on PATH). Each case is inserted with Range.InsertXML into
a new document of a separate hidden Word, so the add-in is not involved. The script writes to OutDir:
- sheet<n>.png: contact sheets of each case's rendering (Range.EnhMetaFileBits), labeled with the case id;
- probe.docx: the document after insertion, saved and reopened for the second check;
- report.txt: one line per case after insertion and after reopening, naming the expected XML fragments Word dropped
  ("missing: none" when all were kept), and the cases Word refused to insert.
Word must not be running. Manual math breaks (m:brk) are kept but do not show in this hidden Word's rendering or in
PDF export, so check them by eye in a visible Word.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/render/Invoke-OmmlProbe.ps1
powershell -ExecutionPolicy Bypass -File tools/render/Invoke-OmmlProbe.ps1 -OutDir artifacts\omml -ShowXml BRK2,PRE
#>
param(
    [string]$OutDir = (Join-Path $env:TEMP 'CorrectEqn-omml-probe'),
    # Case ids whose OMML after reopening is printed in report.txt.
    [string[]]$ShowXml = @(),
    # Render the case<n>.xml and cases.json already in OutDir instead of generating the probe cases
    # (used by tools/render/Invoke-ConversionRender.ps1).
    [switch]$UseExistingCases
)

$ErrorActionPreference = 'Stop'
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Close Word first: the probe starts its own hidden Word.' }
New-Item -ItemType Directory -Force $OutDir | Out-Null
Remove-Item (Join-Path $OutDir '*') -Include 'sheet*.png', 'probe.docx', 'report.txt' -ErrorAction SilentlyContinue
if (-not $UseExistingCases) {
    Remove-Item (Join-Path $OutDir '*') -Include 'case*.xml' -ErrorAction SilentlyContinue
    & python (Join-Path $PSScriptRoot 'omml-probe-cases.py') $OutDir
    if ($LASTEXITCODE -ne 0) { throw 'omml-probe-cases.py failed.' }
}

Add-Type -AssemblyName System.Drawing
$cases = Get-Content (Join-Path $OutDir 'cases.json') -Raw -Encoding UTF8 | ConvertFrom-Json

# The w:body part of a range's XML, where the case's OMML is.
function Get-BodyXml($range) {
    $xml = $range.WordOpenXML
    $start = $xml.IndexOf('<w:body>')
    $xml.Substring($start, $xml.IndexOf('</w:body>') - $start)
}

function Get-MissingKeys($case, [string]$body) {
    $missing = @($case.keys | Where-Object { $body -notmatch [regex]::Escape($_) })
    if ($missing) { $missing -join ', ' } else { 'none' }
}

$word = New-Object -ComObject Word.Application
$report = @()
try {
    $doc = $word.Documents.Add()
    # Paragraph number of each inserted case's label paragraph; its equation paragraph follows it.
    $index = @{}
    for ($i = 0; $i -lt $cases.Count; $i++) {
        $part = Get-Content (Join-Path $OutDir "case$i.xml") -Raw -Encoding UTF8
        # Into a fresh empty last paragraph: the package's first paragraph merges with the paragraph it goes into.
        if ($doc.Paragraphs.Item($doc.Paragraphs.Count).Range.Text -ne "`r") { $doc.Content.InsertParagraphAfter() }
        $last = $doc.Paragraphs.Count
        try { $doc.Range($doc.Content.End - 1, $doc.Content.End - 1).InsertXML($part); $index[$cases[$i].id] = $last }
        catch { $report += "$($cases[$i].id): InsertXML refused: $($_.Exception.Message)" }
    }

    $images = @()
    foreach ($c in $cases) {
        if (-not $index.ContainsKey($c.id)) { continue }
        $label = $doc.Paragraphs.Item($index[$c.id]).Range
        if (-not $label.Text.StartsWith($c.id + ':')) { $report += "$($c.id): label paragraph not found"; continue }
        $p = $doc.Paragraphs.Item($index[$c.id] + 1).Range
        $report += "$($c.id): omaths $($p.OMaths.Count); missing after insert: $(Get-MissingKeys $c (Get-BodyXml $p))"
        $stream = New-Object IO.MemoryStream(, [byte[]]$p.EnhMetaFileBits)
        $images += , @($c, (New-Object System.Drawing.Imaging.Metafile($stream)))
    }

    # Contact sheets: the case label, then its rendering scaled to fit the row.
    $perSheet = 12; $width = 900; $rowHeight = 150
    $font = New-Object System.Drawing.Font('Segoe UI', 10)
    for ($s = 0; $s * $perSheet -lt $images.Count; $s++) {
        $sheetHeight = $perSheet * $rowHeight
        $bmp = New-Object System.Drawing.Bitmap($width, $sheetHeight)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.Clear([System.Drawing.Color]::White)
        $g.SmoothingMode = 'AntiAlias'
        for ($k = 0; $k -lt $perSheet -and $s * $perSheet + $k -lt $images.Count; $k++) {
            $c, $meta = $images[$s * $perSheet + $k]
            $y = $k * $rowHeight
            $g.DrawString("$($c.id): $($c.label)", $font, [System.Drawing.Brushes]::DarkBlue, 4, $y + 2)
            $scale = [Math]::Min(2.0, [Math]::Min(($width - 8) / [double]$meta.Width, ($rowHeight - 26) / [double]$meta.Height))
            $g.DrawImage($meta, 4, $y + 22, [int]($meta.Width * $scale), [int]($meta.Height * $scale))
            $g.DrawLine([System.Drawing.Pens]::LightGray, 0, $y + $rowHeight - 1, $width, $y + $rowHeight - 1)
        }
        $bmp.Save((Join-Path $OutDir "sheet$s.png"), [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose()
    }

    $path = Join-Path $OutDir 'probe.docx'
    $doc.SaveAs2([string]$path, 16)
    $doc.Close([ref]0)
    $reopened = $word.Documents.Open([string]$path)
    foreach ($c in $cases) {
        if (-not $index.ContainsKey($c.id)) { continue }
        $body = Get-BodyXml $reopened.Paragraphs.Item($index[$c.id] + 1).Range
        $report += "$($c.id) reopened: missing: $(Get-MissingKeys $c $body)"
        if ($c.id -in $ShowXml) { $report += "  xml: $([regex]::Match($body, '<m:oMathPara.*</m:oMathPara>|<m:oMath>.*</m:oMath>').Value)" }
    }
    $reopened.Close([ref]0)
}
finally { $word.Quit([ref]0) }

[IO.File]::WriteAllLines((Join-Path $OutDir 'report.txt'), $report, (New-Object Text.UTF8Encoding($false)))
$report | Where-Object { $_ -notmatch 'missing( after insert)?: none$' -and $_ -notmatch '^  xml' }
"Output: $OutDir"
