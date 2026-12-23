# Probe: the editor replacing an equation with a reference or a logo, and pasting a reference at a caret touching an
# inline equation, through the add-in (harness). One line per step.
param([string]$Label = 'build')
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$clock = [Diagnostics.Stopwatch]::StartNew()
function Note([string]$s) { Write-Output ('{0,6:N1}s {1}' -f $clock.Elapsed.TotalSeconds, $s) }
function Fmt([string]$t) { Format-StoryText $t }
function Para($doc) {
  $lines = for ($i = 1; $i -le $doc.Paragraphs.Count; $i++) {
    $p = $doc.Paragraphs.Item($i)
    $f = @($p.Range.Fields | ForEach-Object { "field $($_.Type)[$($_.Code.Text)]=[$($_.Result.Text)] inMath $($_.Result.OMaths.Count) resultEnd $($_.Result.End)" }) -join '; '
    "  p$i [$(Fmt $p.Range.Text)] align $($p.Alignment) OMaths $($p.Range.OMaths.Count) $(if ($p.Range.OMaths.Count) { "type $($p.Range.OMaths.Item(1).Type) start $($p.Range.OMaths.Item(1).Range.Start)" }) $f"
  }
  $lines -join "`n"
}
function Snap($doc) {
  $b = @($doc.Bookmarks | ForEach-Object { "$($_.Name) $($_.Range.Start)-$($_.Range.End)" }) -join ','
  $r = @($doc.Revisions | ForEach-Object { "$($_.Type)[$(Fmt $_.Range.Text)]" }) -join ' '
  "$(Para $doc)`n  bookmarks [$b] revisions [$r] tracking $($doc.TrackRevisions)"
}
# Snapshot before; replace; snapshot after; type Z; one Undo must give the after snapshot, a second the before one.
function Check-Undo($doc, $math, [string]$latex) {
  $before = Snap $doc
  Replace $doc $math $latex
  $after = Snap $doc
  Note $after
  $script:HarnessWord.Selection.TypeText('Z'); Note "  typed Z:`n$(Snap $doc)"
  $null = $doc.Undo(1); $u1 = Snap $doc; Note "  undo 1 equals after-replacement snapshot: $($u1 -eq $after)"; if ($u1 -ne $after) { Note $u1 }
  $null = $doc.Undo(1); $u2 = Snap $doc; Note "  undo 2 equals before snapshot: $($u2 -eq $before)"; if ($u2 -ne $before) { Note "  before:`n$before`n  now:`n$u2" }
}
function Setup($doc, [string[]]$lines) {
  $doc.Content.Text = $lines -join "`r"
  foreach ($pattern in @('\begin{equation}x\label{eq:a}\end{equation}', '\begin{equation}y\label{eq:b}\end{equation}', '\[b\]', '$b$')) {
    $r = $doc.Content.Duplicate
    if ($r.Find.Execute($pattern)) { $m = @(Invoke-Conversion $r); if ($m) { Note "setup message: $($m -join ' | ')" } }
  }
}
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
function Replace($doc, $math, [string]$latex) {
  $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
  $ctor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
  $cover = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
  $read = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
  $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
  $math.Range.Select()
  $covers = $cover.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
  $cond = $ctor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
  $args2 = [object[]]@($math, $cond, $null); $refusal = $read.Invoke($null, $args2)
  $math.Range.Select()
  $sel = $script:HarnessWord.Selection
  Note "  selected $($sel.Start)-$($sel.End) covers $covers readRefusal [$refusal] opened with [$($args2[2])]"
  $res = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $latex, $true, $cond))
  $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
  Note "  result $res messages [$(@([CorrectEqnHarness.DialogWatcher]::Take()) -join ' | ')] caret $($script:HarnessWord.Selection.Start)-$($script:HarnessWord.Selection.End)"
}
function Case([string]$name, [scriptblock]$body) {
  Note "== $name"
  $doc = $script:HarnessWord.Documents.Add()
  try { $doc.ActiveWindow.View.Type = 3; & $body $doc } catch { Note "  ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } finally { $doc.Close([ref]0) }
}
Note "probe on $Label"
Start-ConversionHarness -Configuration Release
try {
  foreach ($latex in @('\ref{eq:a}', '\eqref{eq:a}', '\pageref{eq:a}', '\TeX')) {
    Case "E1 inline -> $latex" {
      param($doc)
      Setup $doc @('\begin{equation}x\label{eq:a}\end{equation}', 'see $b$ here')
      Check-Undo $doc $doc.Paragraphs.Item(2).Range.OMaths.Item(1) $latex
    }
  }
  foreach ($latex in @('\ref{eq:a}', '\TeX')) {
    Case "E2 display \[b\] -> $latex" {
      param($doc)
      Setup $doc @('\begin{equation}x\label{eq:a}\end{equation}', 'before', '\[b\]', 'after')
      Note "  before:`n$(Snap $doc)"
      Check-Undo $doc $doc.Paragraphs.Item(3).Range.OMaths.Item(1) $latex
    }
  }
  Case 'E3 numbered labelled eq:b -> \ref{eq:a}' {
    param($doc)
    Setup $doc @('\begin{equation}x\label{eq:a}\end{equation}', '\begin{equation}y\label{eq:b}\end{equation}', '\begin{equation}z\end{equation}', 'see')
    Note "  before:`n$(Snap $doc)"
    Check-Undo $doc $doc.Paragraphs.Item(2).Range.OMaths.Item(1) '\ref{eq:a}'
  }
  Case 'E4 inline with Track Changes on -> \ref{eq:a}' {
    param($doc)
    Setup $doc @('\begin{equation}x\label{eq:a}\end{equation}', 'see $b$ here')
    $doc.TrackRevisions = $true
    Check-Undo $doc $doc.Paragraphs.Item(2).Range.OMaths.Item(1) '\ref{eq:a}'
    $f = $doc.Paragraphs.Item(2).Range.Fields
  }
  Case 'E4L inline with Track Changes on -> \TeX' {
    param($doc)
    Setup $doc @('\begin{equation}x\label{eq:a}\end{equation}', 'see $b$ here')
    $doc.TrackRevisions = $true
    Replace $doc $doc.Paragraphs.Item(2).Range.OMaths.Item(1) '\TeX'
    Note (Para $doc)
    Note "  revisions: $(@($doc.Paragraphs.Item(2).Range.Revisions | ForEach-Object { "$($_.Type)[$(Fmt $_.Range.Text)]" }) -join ' ')"
  }
  foreach ($side in @('after', 'before')) {
    foreach ($latex in @('\ref{eq:a}', '\TeX')) {
      Case "E5 paste $latex at caret $side an inline equation" {
        param($doc)
        Setup $doc @('\begin{equation}x\label{eq:a}\end{equation}', 'see $b$here')
        $m = $doc.Paragraphs.Item(2).Range.OMaths.Item(1).Range
        $at = if ($side -eq 'after') { $m.End } else { $m.Start }
        $r = $doc.Content.Duplicate; $r.SetRange($at, $at)
        Note "  caret $at, collapsed OMaths $($r.OMaths.Count)"
        $msg = @(Invoke-Paste $r $latex)
        Note "  paste result $script:HarnessPasteResult messages [$($msg -join ' | ')]"
        Note (Para $doc)
      }
    }
  }
} finally { Stop-ConversionHarness }
