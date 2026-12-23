# Probe (issue #29): paste at the end of a note's text with Track Changes on: a footnote followed by another, an endnote.
param([string]$Configuration = 'Debug')
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
function Show($r) { (Format-StoryText $r.Text) + " revs {" + (@($r.Revisions | ForEach-Object { "$($_.Type)[$(Format-StoryText $_.Range.Text)]" }) -join ' ') + "} math $($r.OMaths.Count) fields $($r.Fields.Count)" }
Start-ConversionHarness -Configuration $Configuration
try {
  foreach ($kind in @('footnote-of-two', 'endnote', 'footnote-only')) {
    foreach ($latex in @('$y$', '\ref{eq:a}', '\TeX')) {
      $doc = $script:HarnessWord.Documents.Add()
      try {
        $doc.ActiveWindow.View.Type = 3
        $first = '\begin{equation}x\label{eq:a}\end{equation}'
        $doc.Content.Text = "$first`ranchor two"
        $e = $doc.Content.Duplicate; $null = $e.Find.Execute($first); $null = Invoke-Conversion $e
        $p = $doc.Paragraphs.Item(2).Range
        if ($kind -eq 'endnote') { $a = $p.Duplicate; $a.SetRange($p.Start + 6, $p.Start + 6); $n = $doc.Endnotes.Add($a); $notes = $doc.Endnotes }
        else {
          if ($kind -eq 'footnote-of-two') { $a = $p.Duplicate; $a.SetRange($p.End - 1, $p.End - 1); $later = $doc.Footnotes.Add($a); $later.Range.Text = 'later' }
          $a = $p.Duplicate; $a.SetRange($p.Start + 6, $p.Start + 6); $n = $doc.Footnotes.Add($a); $notes = $doc.Footnotes
        }
        $n.Range.Text = 'see '
        $note = $notes.Item(1).Range
        $doc.TrackRevisions = $true
        $before = Show $note
        $at = $note.Duplicate; $at.SetRange($note.End, $note.End)
        $msg = @(Invoke-Paste $at $latex | Where-Object { $_ })
        $after = Show $notes.Item(1).Range
        $others = if ($notes.Count -gt 1) { Show $notes.Item(2).Range } else { '-' }
        $script:HarnessWord.Selection.TypeText('Z'); $typed = Show $notes.Item(1).Range
        $null = $doc.Undo(1); $u1 = Show $notes.Item(1).Range
        $null = $doc.Undo(1); $u2 = Show $notes.Item(1).Range
        Write-Output "== $kind / $latex  msgs [$($msg -join ' | ')] notes $($notes.Count)"
        Write-Output "  before [$before]"
        Write-Output "  after  [$after]   other note [$others]"
        Write-Output "  typed  [$typed]"
        Write-Output "  undo1 == after: $($u1 -eq $after); undo2 == before: $($u2 -eq $before)$(if ($u2 -ne $before) { " [$u2]" })"
      } catch { Write-Output "== $kind / $latex  ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } finally { $doc.Close([ref]0) }
    }
  }
} finally { Stop-ConversionHarness }
