# Probe (normal build; close Word first): what Word stores when a-b*c' is typed into a new math zone (OMaths.Add on
# an empty range, then Selection.TypeText) and ended with a space, with Enter (TypeParagraph), or with nothing.
# Prints the equation count, each m:oMath's element names with m:t code points, and the paragraph count.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
function Show([string]$s) { ($s.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or $_ -in '-', '*', "'") { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join ' ' }
$out = New-Object System.Collections.Generic.List[string]
$word = New-Object -ComObject Word.Application
try {
    foreach ($end in 'none', 'space', 'enter') {
        $doc = $word.Documents.Add()
        $null = $doc.OMaths.Add($doc.Range(0, 0))
        $doc.OMaths.Item(1).Range.Select()
        $word.Selection.TypeText("a-b*c'")
        if ($end -eq 'space') { $word.Selection.TypeText(' ') } elseif ($end -eq 'enter') { $word.Selection.TypeParagraph() }
        $shape = for ($i = 1; $i -le $doc.OMaths.Count; $i++) {
            $x = @([Xml.Linq.XElement]::Parse($doc.OMaths.Item($i).Range.WordOpenXML).Descendants($m + 'oMath'))[0]
            ($x.Descendants() | Where-Object { $_.Name.Namespace -eq $m -and $_.Name.LocalName -notmatch 'Pr$|^ctrlPr$' } | ForEach-Object { if ($_.Name.LocalName -eq 't') { 't[' + (Show $_.Value) + ']' } else { $_.Name.LocalName } }) -join ' '
        }
        $line = "$end | equations $($doc.OMaths.Count) | type $(if ($doc.OMaths.Count) { $doc.OMaths.Item(1).Type }) | paragraphs $($doc.Paragraphs.Count) | $($shape -join ' || ')"
        $out.Add($line); Write-Host $line
        $doc.Close([ref]0)
    }
}
finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word) }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-typed-keys.txt')
