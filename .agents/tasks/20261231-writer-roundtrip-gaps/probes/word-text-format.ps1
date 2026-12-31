<#
Probe for task 20261231-writer-roundtrip-gaps (issue #44): inserts the converter's output for each case into a
hidden Word (InsertXML, no add-in) and prints the w:rPr of every run of the equation as Word stores it
(Range.WordOpenXML). Then, for the cases marked "+bold" / "+italic", sets Font.Bold / Font.Italic on the equation's
characters "ab" through the object model, as the Bold / Italic buttons do, and prints the runs again.
Close Word first.
#>
param([string]$Dll)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
$wns = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
function Show-Runs($range) {
    $xml = [Xml.Linq.XDocument]::Parse($range.WordOpenXML)
    $om = @($xml.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
    foreach ($r in $om.Descendants([Xml.Linq.XName]::Get('r', $m))) {
        $mp = $r.Element([Xml.Linq.XName]::Get('rPr', $m)); $wp = $r.Element([Xml.Linq.XName]::Get('rPr', $wns))
        $ms = if ($mp) { ($mp.Elements() | ForEach-Object { $_.Name.LocalName + $(if ($_.Attributes().Count) { '=' + $_.Attributes()[0].Value } else { '' }) }) -join ',' } else { '' }
        $ws = if ($wp) { ($wp.Elements() | ForEach-Object { $_.Name.LocalName + $(if ($_.Attribute([Xml.Linq.XName]::Get('val', $wns))) { '=' + $_.Attribute([Xml.Linq.XName]::Get('val', $wns)).Value } else { '' }) }) -join ',' } else { '' }
        "    r t='$($r.Value)' m:rPr[$ms] w:rPr[$ws]"
    }
}
$cases = @(
    @('\textbf{ab}', ''), @('\textit{ab}', ''), @('\text{ab}', ''), @('\color{red}\textbf{ab}', ''),
    @('x\text{ab}y', '+bold'), @('x\text{ab}y', '+italic'), @('x\textbf{ab}y', '-bold'), @('x\textit{ab}y', '+bold'),
    @('xaby', '+bold')
)
$word = New-Object -ComObject Word.Application
try {
    $word.Visible = $false
    "Word $($word.Build)"
    foreach ($case in $cases) {
        $text = $case[0]; $action = $case[1]
        $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($text, [CorrectEqn.Core.MathMode]::Inline))
        $doc = $word.Documents.Add()
        try {
            $doc.Range(0, 0).InsertXML([CorrectEqn.Core.FlatOpcPackage]::Create($p))
            $math = $doc.OMaths.Item(1).Range
            "[$text] inserted"
            Show-Runs $math
            if ($action) {
                $start = $math.Text.IndexOf('ab')
                $r = $doc.Range($math.Start + $start, $math.Start + $start + 2)
                switch ($action) {
                    '+bold' { $r.Font.Bold = -1 }
                    '-bold' { $r.Font.Bold = 0 }
                    '+italic' { $r.Font.Italic = -1 }
                }
                "  after $action on '$($r.Text)'"
                Show-Runs $doc.OMaths.Item(1).Range
            }
        } finally { $doc.Close([ref]0) }
    }
} finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
[Environment]::Exit(0)
