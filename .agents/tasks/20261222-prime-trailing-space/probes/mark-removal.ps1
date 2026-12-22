# Probe (normal build; close Word first): after InsertXML at position 4 of "see  here" (which leaves the inserted
# paragraph's mark before " here", see result-insertxml-space.txt), remove that mark as InsertionState does
# (Range.Delete) and by setting the range's text to "", and print the document text with spaces as '_'. Also
# reports Options.SmartCutPaste (read only, never changed).
param([string]$ResultFile = 'result-mark-removal.txt')
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
$null = [Reflection.Assembly]::LoadFrom((Join-Path $root 'CorrectEqn\bin\Release\CorrectEqn.Core.dll'))
function Show([string]$s) { ($s.ToCharArray() | ForEach-Object { if ($_ -eq ' ') { '_' } elseif ($_ -eq "`r") { '<P>' } elseif ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
$out = New-Object System.Collections.Generic.List[string]
$word = New-Object -ComObject Word.Application
try {
    $out.Add("Options.SmartCutPaste $($word.Options.SmartCutPaste)")
    foreach ($source in 'f', "f'", "f''", "f'b", 'f-', 'f,', 'f)') {
        foreach ($how in 'Delete', 'Text') {
            $paragraph = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($source, [CorrectEqn.Core.MathMode]::Inline))
            $doc = $word.Documents.Add()
            try {
                $doc.Content.Text = "see  here"
                $package = [CorrectEqn.Core.FlatOpcPackage]::Create($paragraph, $doc.Paragraphs.Item(1).Range.WordOpenXML)
                $doc.Range(4, 4).InsertXML($package)
                $mark = $doc.Paragraphs.Item(1).Range.End - 1
                $range = $doc.Range($mark, $mark + 1)
                if ($how -eq 'Delete') { $null = $range.Delete() } else { $range.Text = '' }
                $line = "[$source] $how | $(Show $doc.Content.Text)"
                $out.Add($line); Write-Host $line
            }
            finally { $doc.Close([ref]0) }
        }
    }
}
finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
