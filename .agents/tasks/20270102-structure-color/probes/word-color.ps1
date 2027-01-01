<#
Probe for task 20270102-structure-color: inserts the converter's output for each case into a hidden Word (InsertXML,
no add-in), one paragraph per case. A case line is "<LaTeX as for LatexInputReader.Read(text, true)>", optionally
followed by a tab and an action: red (Font.Color red on the whole equation, as the Font Color button does on a
selected equation), red-ab (the same on the characters "ab" only) or auto-ab (Automatic colour on "ab"). The document
is saved as .docx, closed and reopened; each equation's m:oMath (Range.WordOpenXML) is saved as word-<n>.xml under
-Out, with the mode in mode-<n>.txt, and the structures holding an m:ctrlPr colour are printed. Write them back with
word-writeback.ps1. Close Word first.
#>
param([string]$Dll, [string]$CasesFile, [string]$Out)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
$w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
$lines = @([IO.File]::ReadAllLines($CasesFile) | Where-Object { $_ -and -not $_.StartsWith('#') })
$null = New-Item -ItemType Directory -Force -Path $Out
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
            $r = $math
            if ($parts[1].EndsWith('-ab')) {
                $start = $math.Text.IndexOf('ab')
                $r = $doc.Range($math.Start + $start, $math.Start + $start + 2)
            }
            # wdColorRed and wdColorAutomatic.
            $r.Font.Color = if ($parts[1].StartsWith('auto')) { -16777216 } else { 255 }
        }
    }
    "inserted $($lines.Count) cases, $($doc.OMaths.Count) equations"
    $folder = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-color-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $folder
    $file = Join-Path $folder 'color.docx'
    $doc.SaveAs2([string]$file, 16)
    $doc.Close([ref]0)
    $doc = $word.Documents.Open([string]$file)
    try {
        "reopened: $($doc.OMaths.Count) equations"
        for ($i = 1; $i -le $doc.OMaths.Count; $i++) {
            $xml = [Xml.Linq.XDocument]::Parse($doc.OMaths.Item($i).Range.WordOpenXML)
            $om = @($xml.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
            [IO.File]::WriteAllText("$Out\word-$i.xml", $om.ToString([Xml.Linq.SaveOptions]::DisableFormatting))
            $controls = @($om.Descendants([Xml.Linq.XName]::Get('ctrlPr', $m)) | ForEach-Object {
                $color = @($_.Descendants([Xml.Linq.XName]::Get('color', $w)))
                if ($color) { $_.Parent.Parent.Name.LocalName + ':' + $color[0].Attribute([Xml.Linq.XName]::Get('val', $w)).Value } }) -join ','
            $runs = @($om.Descendants([Xml.Linq.XName]::Get('r', $m)) | ForEach-Object {
                $color = @($_.Elements([Xml.Linq.XName]::Get('rPr', $w)).Elements([Xml.Linq.XName]::Get('color', $w)))
                $_.Value + '=' + $(if ($color) { $color[0].Attribute([Xml.Linq.XName]::Get('val', $w)).Value } else { '-' }) }) -join ' '
            "[$($lines[$i - 1] -replace "`t", ' ')] control[$controls] runs[$runs]"
        }
    } finally { $doc.Close([ref]0); Remove-Item -Recurse -Force $folder }
} finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
[Environment]::Exit(0)
