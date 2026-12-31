<#
Probe for task 20261231-writer-remaining-gaps: inserts the converter's output for each case into a hidden Word
(InsertXML, no add-in), one paragraph per case, and prints each equation's Range.Text as code points and whether its
m:oMath (Range.WordOpenXML) has an m:sty, right after insertion and after saving and reopening. Shows whether Word
keeps an italic style that WordOpenXML leaves out. Close Word first.
#>
param([string]$Dll, [string]$CasesFile)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
$lines = @([IO.File]::ReadAllLines($CasesFile) | Where-Object { $_ -and -not $_.StartsWith('#') })
function Show-Text([string]$text) { ($text.ToCharArray() | ForEach-Object { 'U+{0:X4}' -f [int]$_ }) -join ' ' }
function Show-Equations($doc, [string]$when) {
    for ($i = 1; $i -le $doc.OMaths.Count; $i++) {
        $range = $doc.OMaths.Item($i).Range
        $xml = [Xml.Linq.XDocument]::Parse($range.WordOpenXML)
        $om = @($xml.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
        $styles = @($om.Descendants([Xml.Linq.XName]::Get('sty', $m)) | ForEach-Object { $_.Attribute([Xml.Linq.XName]::Get('val', $m)).Value })
        "$when [$($lines[$i - 1])] text: $(Show-Text $range.Text); m:sty: [$($styles -join ',')]"
    }
}
$word = New-Object -ComObject Word.Application
try {
    $word.Visible = $false
    "Word $($word.Build)"
    $doc = $word.Documents.Add()
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $input = [CorrectEqn.Core.LatexInputReader]::Read($lines[$i], $true)
        $p = [CorrectEqn.Core.OmmlConverter]::Convert($input)
        $end = $doc.Content.End - 1
        if ($i -gt 0) { $doc.Range($end, $end).InsertParagraphAfter(); $end = $doc.Content.End - 1 }
        $doc.Range($end, $end).InsertXML([CorrectEqn.Core.FlatOpcPackage]::Create($p))
    }
    Show-Equations $doc 'inserted'
    # Saved under TEMP, as the Word checks do.
    $folder = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-italic-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $folder
    $file = Join-Path $folder 'italic.docx'
    $doc.SaveAs2([string]$file, 16)
    $doc.Close([ref]0)
    $doc = $word.Documents.Open([string]$file)
    try { Show-Equations $doc 'reopened' } finally { $doc.Close([ref]0); Remove-Item -Recurse -Force $folder }
} finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
[Environment]::Exit(0)
