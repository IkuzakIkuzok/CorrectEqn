<#
Probe for task 20261231-display-trailing-text: inserts main's converter output for each case into a hidden Word
(InsertXML, no add-in), reads the equation back through Range.WordOpenXML and saves its m:oMath under -Out.
Close Word first.
#>
param([string]$Dll, [string]$CasesFile, [string]$Out)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
$word = New-Object -ComObject Word.Application
try {
    $word.Visible = $false
    "Word $($word.Build)"
    $i = 0
    foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
        if (-not $text) { continue }; $i++
        $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($text, $true))
        $doc = $word.Documents.Add()
        try {
            $doc.Range(0, 0).InsertXML([CorrectEqn.Core.FlatOpcPackage]::Create($p))
            $xml = [Xml.Linq.XDocument]::Parse($doc.OMaths.Item(1).Range.WordOpenXML)
            $om = @($xml.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
            [IO.File]::WriteAllText("$Out\word-$i.xml", $om.ToString([Xml.Linq.SaveOptions]::DisableFormatting))
            "[$text] OMaths=$($doc.OMaths.Count) type=$($doc.OMaths.Item(1).Type) saved word-$i.xml"
        } finally { $doc.Close([ref]0) }
    }
} finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
[Environment]::Exit(0)
