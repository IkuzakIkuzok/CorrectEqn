# Probe: ways to put text at a collapsed range at the end of an inline OMath so that it stays outside the math zone.
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$clock = [Diagnostics.Stopwatch]::StartNew()
function Note([string]$s) { Write-Output ('{0,6:N1}s {1}' -f $clock.Elapsed.TotalSeconds, $s) }
Add-Type -AssemblyName 'Microsoft.Office.Interop.Word'
Add-Type -AssemblyName 'System.Xml.Linq'
function New-Context($doc, [string]$context) {
  $doc.Content.Text = '\begin{equation}x\label{eq:a}\end{equation}'
  $r = $doc.Content.Duplicate; $null = $r.Find.Execute('\begin{equation}x\label{eq:a}\end{equation}'); $null = Invoke-Conversion $r
  $doc.Content.InsertParagraphAfter()
  $p = $doc.Paragraphs.Item($doc.Paragraphs.Count).Range
  switch ($context) {
    'letter' { $p.InsertBefore('see $b$here') }
    'space'  { $p.InsertBefore('see $b$ here') }
    'parend' { $p.InsertBefore('see $b$') }
    'cell'   { $t = $doc.Tables.Add($p, 1, 2); $t.Cell(1,1).Range.Text = 'a $b$'; $t.Cell(1,2).Range.Text = 'z' }
  }
  $r = $doc.Content.Duplicate; if (-not $r.Find.Execute('$b$')) { throw 'no $b$' }; $null = Invoke-Conversion $r
  $math = $null
  foreach ($m in $doc.OMaths) { if ($m.Type -eq 1) { $math = $m } }
  return $math
}
function Describe($doc, $mathStart) {
  $inline = $null; foreach ($m in $doc.OMaths) { if ($m.Type -eq 1 -or $m.Range.Start -eq $mathStart) { $inline = $m } }
  $par = if ($inline) { $inline.Range.Paragraphs.Item(1).Range } else { $doc.Paragraphs.Item($doc.Paragraphs.Count).Range }
  $chars = @($par.Characters | ForEach-Object { if ($_.Text.Length -eq 0) { '' } elseif ([char]::IsSurrogate($_.Text[0])) { 'm' } elseif ($_.Text -eq "`r") { '¶' } elseif ($_.Text -eq [string][char]7) { '¤' } else { $_.Text } }) -join ''
  $f = @($par.Fields | ForEach-Object { "field inMath $($_.Result.OMaths.Count) result [$($_.Result.Text)]" }) -join '; '
  $x = $par.Duplicate; $inX = 'n/a'
  if ($x.Find.Execute('TEX')) { $inX = $x.OMaths.Count }
  "text [$chars] OMaths $($par.OMaths.Count) math $(if ($inline) { "$($inline.Range.Start)-$($inline.Range.End)" }) X-in-math $inX $f"
}
$methods = [ordered]@{
  'FieldsAdd'   = { param($doc, $r) $f = $r.Fields.Add($r, -1, 'REF CEq_eq_ca \h \* CHARFORMAT', $false); $null = $f.Update() }
  'QuoteUnlink' = { param($doc, $r) $at = $r.Start; $f = $r.Fields.Add($r, -1, 'QUOTE "TEX"', $false); $null = $f.Update(); $f.Unlink(); $x = $doc.Content.Duplicate; $x.SetRange($at, $at + 3); Note "    [$($x.Text)] fields $($x.Paragraphs.Item(1).Range.Fields.Count) OMaths $($x.OMaths.Count) font $($x.Font.Name) italic $($x.Font.Italic)"; $x.Characters.Item(2).Font.Position = -2 }
}
Start-ConversionHarness -Configuration Release
try {
  foreach ($context in @('letter', 'parend', 'cell')) { foreach ($side in @('end', 'start', 'tracked')) {
    foreach ($name in $methods.Keys) {
      $doc = $script:HarnessWord.Documents.Add()
      try {
        $doc.ActiveWindow.View.Type = 3
        $math = New-Context $doc $context
        $start = $math.Range.Start; $end = $math.Range.End
        $at = if ($side -eq 'start') { $start } else { $end }
        if ($side -eq 'tracked') { $doc.TrackRevisions = $true }
        $r = $doc.Content.Duplicate; $r.SetRange($at, $at)
        $before = $doc.Content.Text
        $script:HarnessWord.UndoRecord.StartCustomRecord('probe')
        Note "== $context / $side / $name : math $start-$end, caret $at"
        & $methods[$name] $doc $r
        $script:HarnessWord.UndoRecord.EndCustomRecord()
        if ($side -eq 'tracked') { Note "    revisions: $(@($doc.Revisions | ForEach-Object { "$($_.Type)[$($_.Range.Text)]" }) -join ' ')" }
        Note "  $(Describe $doc $start)"
        $null = $doc.Undo(1); Note "  one undo restores text: $($doc.Content.Text -eq $before)"
        continue
        & $methods[$name] $doc $r
        Note "  $(Describe $doc $start)"
        $see = $doc.Content.Duplicate; if ($see.Find.Execute('see')) { Note "    'see' font $($see.Font.Name) italic $($see.Font.Italic)" }
        $paras = $doc.Paragraphs.Count
        Note "  undo 1: $(@($doc.Undo(1)))"
      } catch { Note "  ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } finally { $doc.Close([ref]0) }
    }
  } }
} finally { Stop-ConversionHarness }
