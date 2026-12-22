# Probe (normal build; close Word first): is the space after an inline equation lost by Range.InsertXML itself?
# In a new document "see  here", inserts at position 4 (between the two spaces) the converter's paragraph for each
# source, packed by FlatOpcPackage.Create (as LatexSelectionConverter does), and prints the document text (paragraph marks as <P>) right
# after InsertXML, with spaces shown as '_'. Variants: the converter's OMML, and the same with the last m:t's final
# U+2032 replaced by U+0027, by U+2019, or followed by an empty run.
param([string]$ResultFile = 'result-insertxml-space.txt')
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
$core = Join-Path $root 'CorrectEqn\bin\Release\CorrectEqn.Core.dll'
$null = [Reflection.Assembly]::LoadFrom($core)
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
function Show([string]$s) { ($s.ToCharArray() | ForEach-Object { if ($_ -eq ' ') { '_' } elseif ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
$out = New-Object System.Collections.Generic.List[string]
$word = New-Object -ComObject Word.Application
try {
    foreach ($source in 'f', "f'", "f''", "f'b", 'f^{\prime}', 'f-') {
        foreach ($variant in 'converter', 'U+0027', 'U+2019', 'empty run after') {
            $paragraph = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($source, [CorrectEqn.Core.MathMode]::Inline))
            $last = @($paragraph.Descendants($m + 't'))[-1]
            $value = $last.Value
            if ($variant -ne 'converter' -and -not ($value.EndsWith([string][char]0x2032) -or $value.EndsWith([string][char]0x2033))) { continue }
            switch ($variant) {
                'U+0027' { $last.Value = $value.Substring(0, $value.Length - 1) + "'" }
                'U+2019' { $last.Value = $value.Substring(0, $value.Length - 1) + [char]0x2019 }
                'empty run after' { $last.Parent.AddAfterSelf([Xml.Linq.XElement]::new($m + 'r', [Xml.Linq.XElement]::new($m + 't', ''))) }
            }
            $doc = $word.Documents.Add()
            try {
                $doc.Content.Text = "see  here"
                $package = [CorrectEqn.Core.FlatOpcPackage]::Create($paragraph, $doc.Paragraphs.Item(1).Range.WordOpenXML)
                $doc.Range(4, 4).InsertXML($package)
                $text = $doc.Content.Text -replace "`r", "<P>"
                $line = "[$source] $variant | last m:t [$(Show $last.Value)] | after InsertXML [$(Show $text)] | equations $($doc.OMaths.Count)"
                $out.Add($line); Write-Host $line
            }
            finally { $doc.Close([ref]0) }
        }
    }
}
finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
