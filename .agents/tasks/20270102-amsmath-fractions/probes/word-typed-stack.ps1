# Probe for 20270102-amsmath-fractions: what OMML does Word build itself for a stack without a rule? In hidden Word
# (close Word first), each linear-format text is put in an equation with OMaths.Add and built up with BuildUp, as
# Word does for typed linear format. Writes one line per case, "<name><TAB><m:oMath of OMath.Range.WordOpenXML>", to
# result-word-typed-stack-omml.txt; writer-typed-stack.ps1 reads that file back with a copied Core.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$bar = [char]0x00A6
$cases = [ordered]@{
    'stack' = "a${bar}b"
    'stack in ()' = "(a${bar}b)"
    'stack in []' = "[a${bar}b]"
    'stack in {}' = "{a${bar}b}"
    'x stack y' = "x(a${bar}b)y"
    'stack and c in []' = "[a${bar}b c]"
}
$word = New-Object -ComObject Word.Application
$word.Visible = $false
$lines = New-Object System.Collections.Generic.List[string]
try {
    foreach ($name in $cases.Keys) {
        $doc = $word.Documents.Add()
        $text = $cases[$name]
        $doc.Content.Text = "`rend"
        $doc.Range(0, 0).InsertAfter($text)
        $null = $doc.OMaths.Add($doc.Range(0, $text.Length))
        $doc.OMaths.Item(1).BuildUp()
        $math = @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0]
        $lines.Add("$name`t" + $math.ToString([Xml.Linq.SaveOptions]::DisableFormatting))
        $doc.Close([ref]0)
    }
}
finally {
    $word.Quit([ref]0)
    $null = [Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}
$lines | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-word-typed-stack-omml.txt')
