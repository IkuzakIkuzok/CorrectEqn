# Probe (plain hidden Word, no add-in; Word must not be running): how Word stores Font.Spacing, Font.Size and
# Font.Position values set through the object model (the values read back and the run XML of the first character).
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Close Word first.' }
$word = New-Object -ComObject Word.Application
if ($word.Documents.Count -ne 0) { throw 'abort' }
try {
  $doc = $word.Documents.Add(); $doc.Content.Text = 'abc'
  $r = $doc.Content.Duplicate; $r.SetRange(0,1)
  $x = { param($r) ([xml]$r.WordOpenXML).OuterXml -replace '.*?(<w:body>.*?</w:body>).*','$1' -replace '.*<w:rPr>(.*?)</w:rPr>.*','$1' }
  foreach ($v in @(-1.3, -1.31, -1.325, -1.29, -1.35, -1.6, -0.7, 1.3, -3.78, -0.05, -0.04)) {
    $r.Font.Spacing = [single]$v; Write-Output ("spacing set {0} -> reads {1}; {2}" -f $v, $r.Font.Spacing, (& $x $r))
  }
  $r.Font.Spacing = 0
  foreach ($v in @(7.35, 7.4, 7.25, 7.75, 7.2, 16.8)) { $r.Font.Size = [single]$v; Write-Output ("size set {0} -> reads {1}; {2}" -f $v, $r.Font.Size, (& $x $r)) }
  $r.Font.Size = 10.5
  foreach ($v in @(2, -2, 3, -5)) { $r.Font.Position = [int]$v; Write-Output ("position set {0} -> reads {1}; {2}" -f $v, $r.Font.Position, (& $x $r)) }
} finally { foreach ($d in @($word.Documents)) { $d.Close([ref]0) }; $word.Quit([ref]0) }
