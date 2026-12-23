. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
function Make($doc) {
  $doc.Content.Text = 'see $a$ here'
  $r = $doc.Content.Duplicate; $r.SetRange(4, 7); $null = Invoke-Conversion $r
  return $doc.OMaths.Item(1).Range
}
function Show($doc, $label) { $c = @($doc.Content.Characters | ForEach-Object { '{0:X4}' -f [int][char]$_.Text[0] }) -join ' '; Write-Output "$label : OMaths $($doc.OMaths.Count), text [$($doc.Content.Text)] chars $c" }
Start-ConversionHarness -Configuration Release
try {
  # A: Text on the OMath range.
  $doc = $script:HarnessWord.Documents.Add(); $m = Make $doc; Write-Output "math range $($m.Start)-$($m.End)"
  $m.Text = 'TEX'; Show $doc 'A Text on OMath range'; $doc.Close([ref]0)
  # B: Text = '' first, then Text at the collapsed range.
  $doc = $script:HarnessWord.Documents.Add(); $m = Make $doc; $s = $m.Start
  $m.Text = ''; Show $doc 'B after clearing'
  $p = $doc.Content.Duplicate; $p.SetRange($s, $s); $p.Text = 'TEX'; Show $doc 'B then Text at point'
  $x = $doc.Content.Duplicate; $x.SetRange($s, $s + 3); Write-Output "B TEX OMaths $($x.OMaths.Count) font $($x.Font.Name) italic $($x.Font.Italic)"
  $null = $doc.Undo(2); Show $doc 'B undo 2'; $doc.Close([ref]0)
  # C: OMath.Remove() then Text.
  $doc = $script:HarnessWord.Documents.Add(); $m = Make $doc; $s = $m.Start; $o = $doc.OMaths.Item(1)
  $o.Remove(); Show $doc 'C after OMath.Remove'
  $doc.Close([ref]0)
  # D: Text on a range one character wider on each side? (start-1..end) - skip; E: InsertXML-free: range.Delete? no.
} catch { Write-Output "ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } finally { Stop-ConversionHarness }
