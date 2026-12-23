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
  if ($x.Find.Execute('X')) { $inX = $x.OMaths.Count }
  "text [$chars] OMaths $($par.OMaths.Count) math $(if ($inline) { "$($inline.Range.Start)-$($inline.Range.End)" }) X-in-math $inX $f"
}
$methods = [ordered]@{
  'FieldsAdd'         = { param($doc, $r) $null = $r.Fields.Add($r, -1, 'REF CEq_eq_ca \h \* CHARFORMAT', $false) }
  'MathInsertAfter'   = { param($doc, $r) $m = $r.OMaths.Item(1).Range; $m.InsertAfter('X') }
  'FormattedText'     = { param($doc, $r) $src = $doc.Content.Duplicate; $src.SetRange(0, 0); $src.InsertBefore('X'); $src.SetRange(0, 1); $at = $r.End + 1; $t = $doc.Content.Duplicate; $t.SetRange($at, $at); $t.FormattedText = $src.FormattedText; $src.SetRange(0, 1); $src.Text = '' }
  'TempField'         = { param($doc, $r) $f = $r.Fields.Add($r, -1, 'QUOTE ""', $false); $after = $f.Result.End + 1; $t = $doc.Content.Duplicate; $t.SetRange($after, $after); $t.Text = 'X'; $f.Delete() }
  'NextReplace'       = { param($doc, $r) $n = $r.Duplicate; $n.SetRange($r.End, $r.End + 1); if ($n.Text -match '^[^\r\a]$') { $n.Text = 'X' + $n.Text } else { Note "    next is [$([int][char]$n.Text[0])], skipped" } }
  'InsertXMLRun'      = { param($doc, $r)
      $w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
      $p = [System.Xml.Linq.XElement]::Parse("<w:p xmlns:w='$w'><w:r><w:t>X</w:t></w:r></w:p>")
      $r.InsertXML([CorrectEqn.Core.FlatOpcPackage]::Create($p)) }
}
Start-ConversionHarness -Configuration Release
try {
  foreach ($context in @('letter', 'space', 'parend', 'cell')) {
    foreach ($name in $methods.Keys) {
      $doc = $script:HarnessWord.Documents.Add()
      try {
        $doc.ActiveWindow.View.Type = 3
        $math = New-Context $doc $context
        $start = $math.Range.Start; $end = $math.Range.End
        $r = $doc.Content.Duplicate; $r.SetRange($end, $end)
        Note "== $context / $name : math $start-$end, collapsed OMaths $($r.OMaths.Count)"
        & $methods[$name] $doc $r
        Note "  $(Describe $doc $start)"
        $paras = $doc.Paragraphs.Count
        Note "  undo 1: $(@($doc.Undo(1)))"
      } catch { Note "  ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } finally { $doc.Close([ref]0) }
    }
  }
} finally { Stop-ConversionHarness }
