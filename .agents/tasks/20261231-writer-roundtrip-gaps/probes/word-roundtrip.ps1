<#
Probe for task 20261231-writer-roundtrip-gaps: inserts the converter's output for each case into a hidden Word
(InsertXML, no add-in), one paragraph per case. A case line is "<LaTeX as for LatexInputReader.Read(text, true)>",
optionally followed by a tab and an action on the characters "ab" of the equation: +bold, +italic, +bolditalic or
-bold (Font.Bold / Font.Italic, as the Bold and Italic buttons do). The document is saved as .docx, closed and
reopened, and each equation's m:oMath (Range.WordOpenXML) is saved as word-<n>.xml under -Out, with the mode in
mode-<n>.txt. Write them back with core-writeback-saved.ps1. Close Word first.
#>
param([string]$Dll, [string]$CasesFile, [string]$Out)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
$lines = @([IO.File]::ReadAllLines($CasesFile) | Where-Object { $_ -and -not $_.StartsWith('#') })
$word = New-Object -ComObject Word.Application
try {
    $word.Visible = $false
    "Word $($word.Build)"
    $doc = $word.Documents.Add()
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $parts = $lines[$i].Split("`t")
        "$(Get-Date -Format T) case $($i + 1)"
        $input = [CorrectEqn.Core.LatexInputReader]::Read($parts[0], $true)
        [IO.File]::WriteAllText("$Out\mode-$($i + 1).txt", $input.Mode.ToString())
        $p = [CorrectEqn.Core.OmmlConverter]::Convert($input)
        $end = $doc.Content.End - 1
        if ($i -gt 0) { $doc.Range($end, $end).InsertParagraphAfter(); $end = $doc.Content.End - 1 }
        $doc.Range($end, $end).InsertXML([CorrectEqn.Core.FlatOpcPackage]::Create($p))
        if ($parts.Count -gt 1) {
            $math = $doc.OMaths.Item($doc.OMaths.Count).Range
            $start = $math.Text.IndexOf('ab')
            $r = $doc.Range($math.Start + $start, $math.Start + $start + 2)
            switch ($parts[1]) {
                '+bold' { $r.Font.Bold = -1 }
                '-bold' { $r.Font.Bold = 0 }
                '+italic' { $r.Font.Italic = -1 }
                '+bolditalic' { $r.Font.Bold = -1; $r.Font.Italic = -1 }
            }
        }
    }
    $count = $doc.OMaths.Count
    "inserted $($lines.Count) cases, $count equations"
    # Saved under TEMP, as the Word checks do.
    $folder = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-roundtrip-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $folder
    $file = Join-Path $folder 'roundtrip.docx'
    "$(Get-Date -Format T) saving"
    $doc.SaveAs2([string]$file, 16)
    "$(Get-Date -Format T) saved"
    $doc.Close([ref]0)
    $doc = $word.Documents.Open([string]$file)
    try {
        "reopened: $($doc.OMaths.Count) equations"
        for ($i = 1; $i -le $doc.OMaths.Count; $i++) {
            $xml = [Xml.Linq.XDocument]::Parse($doc.OMaths.Item($i).Range.WordOpenXML)
            $om = @($xml.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
            [IO.File]::WriteAllText("$Out\word-$i.xml", $om.ToString([Xml.Linq.SaveOptions]::DisableFormatting))
        }
    } finally { $doc.Close([ref]0); Remove-Item -Recurse -Force $folder }
} finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
[Environment]::Exit(0)
