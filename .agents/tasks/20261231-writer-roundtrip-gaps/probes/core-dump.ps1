# Prints the converter's OMML for each case, compacted, with non-ASCII characters as {U+XXXX}.
param([string]$Dll, [string]$CasesFile)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text -or $text.StartsWith('#')) { continue }
    try {
        $om = @([CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($text, $true)).Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
        $s = $om.ToString([Xml.Linq.SaveOptions]::DisableFormatting) -replace ' xmlns(:\w+)?="[^"]*"', '' -replace ' \w+:val=', ' v=' -replace '<(\w+):', '<' -replace '</(\w+):', '</' -replace '<w:rPr>.*?</w:rPr>', ''
        "[$text] " + [regex]::Replace($s, '[^\x20-\x7e]', { param($c) '{U+' + ([int][char]$c.Value).ToString('X4') + '}' })
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "[$text] ERR $($e.Kind) at $($e.Position)" }
}
[Environment]::Exit(0)
