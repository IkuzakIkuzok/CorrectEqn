param([string]$Kind, [string]$Text = 'x \LaTeX x', [int]$Start, [int]$Length = 1)
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Close Word first.' }
$word = New-Object -ComObject Word.Application
if ($word.Documents.Count -ne 0) { throw 'abort' }
try {
  $doc = $word.Documents.Add(); $doc.Content.Text = 'body'
  switch ($Kind) {
    'Footnote' { $r = $doc.Content.Duplicate; $r.SetRange(3,3); $n = $doc.Footnotes.Add($r); $n.Range.Text = $Text; $s = $doc.Footnotes.Item(1).Range }
    'Header' { $s = $doc.Sections.Item(1).Headers.Item(1).Range; $s.Text = $Text; $s = $doc.Sections.Item(1).Headers.Item(1).Range }
    'TextBox' { $sh = $doc.Shapes.AddTextbox(1, 100, 300, 200, 50, $doc.Content); $sh.TextFrame.TextRange.Text = $Text; $s = $sh.TextFrame.TextRange }
    'Main' { $doc.Content.Text = $Text; $s = $doc.Content }
  }
  $x = $s.Duplicate; $x.SetRange($s.Start + $Start, $s.Start + $Start + $Length)
  $xml = $x.WordOpenXML
  Write-Output "$Kind [$($x.Text)] at story offset $Start len $Length -> xml length $($xml.Length), w:t count $(([regex]::Matches($xml, '<w:t[ >]')).Count)"
} catch { Write-Output "$Kind [$Start] ERROR $($_.Exception.Message)" } finally { try { foreach ($d in @($word.Documents)) { $d.Close([ref]0) }; $word.Quit([ref]0) } catch { Write-Output "  (Word gone)" } }
