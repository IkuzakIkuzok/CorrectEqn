# Probe (issue #29): revisions of converting or pasting at a paragraph's end with Track Changes on, current build.
param([string]$Configuration = 'Debug')
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
function Dump($story) {
  $out = @()
  foreach ($c in $story.Characters) {
    $t = $c.Text; $s = if ($t -eq "`r") { 'P' } elseif ($t -eq [string][char]7) { 'C' } elseif ([char]::IsSurrogate($t[0])) { 'm' } else { $t }
    $rev = @($c.Revisions | ForEach-Object { $_.Type }) -join ''
    $out += "$s$(if ($rev) { "<$rev>" })"
  }
  $out -join ' '
}
function Get-Story($doc, $kind) {
  switch ($kind) { 'header' { $doc.Sections.Item(1).Headers.Item(1).Range } 'textbox' { $doc.Shapes.Item(1).TextFrame.TextRange } 'footnote' { $doc.Footnotes.Item(1).Range } 'footnote-first-of-two' { $doc.StoryRanges.Item(2) } 'endnote' { $doc.StoryRanges.Item(3) } default { $doc.Content } }
}
Start-ConversionHarness -Configuration $Configuration
try {
  foreach ($op in @('paste-inline', 'paste-ref')) {
    foreach ($kind in @('main-deleted-mark', 'footnote-first-of-two', 'endnote', 'main-middle')) {
      $doc = $script:HarnessWord.Documents.Add()
      try {
        $doc.ActiveWindow.View.Type = 3
        $target = 'see '
        switch ($kind) {
          'main-deleted-mark' { $doc.Content.Text = "\begin{equation}x\label{eq:a}\end{equation}`r$target`rnext" }
          'footnote-first-of-two' { $doc.Content.Text = 'anchor two'; $a = $doc.Content.Duplicate; $a.SetRange(10, 10); $null = $doc.Footnotes.Add($a); $doc.Footnotes.Item(1).Range.Text = 'later'; $a = $doc.Content.Duplicate; $a.SetRange(6, 6); $n = $doc.Footnotes.Add($a); $n.Range.Text = $target }
          'endnote' { $doc.Content.Text = 'anchor'; $a = $doc.Content.Duplicate; $a.SetRange(6, 6); $n = $doc.Endnotes.Add($a); $n.Range.Text = $target }
          'main-last'   { $doc.Content.Text = "anchor`r$target" }
          'main-middle' { $doc.Content.Text = "anchor`r$target`rnext" }
          'header'      { $doc.Content.Text = 'anchor'; $doc.Sections.Item(1).Headers.Item(1).Range.Text = $target }
          'textbox'     { $doc.Content.Text = 'anchor'; $null = $doc.Shapes.AddTextbox(1, 300, 60, 120, 40, $doc.Paragraphs.Item(1).Range); $doc.Shapes.Item(1).TextFrame.TextRange.Text = $target }
          'footnote'    { $doc.Content.Text = 'anchor'; $a = $doc.Content.Duplicate; $a.SetRange(6, 6); $n = $doc.Footnotes.Add($a); $n.Range.Text = $target }
          'cell'        { $doc.Content.Text = 'anchor'; $doc.Content.InsertParagraphAfter(); $t = $doc.Tables.Add($doc.Paragraphs.Item(2).Range, 1, 2); $t.Cell(1, 1).Range.Text = $target; $t.Cell(1, 2).Range.Text = 'z' }
        }
        $story = Get-Story $doc $kind
        if ($kind -like 'main*' -and -not $doc.Bookmarks.Exists('CEq_eq_ca')) { $e = $doc.Content.Duplicate; $null = $e.Find.Execute('\begin{equation}x\label{eq:a}\end{equation}'); $null = Invoke-Conversion $e }
        $story = Get-Story $doc $kind
        $base = if ($kind -like 'main*') { $story.Paragraphs.Item(2).Range.Start } elseif ($kind -eq 'cell') { $doc.Tables.Item(1).Cell(1, 1).Range.Start } else { $story.Start }
        $doc.TrackRevisions = $true
        if ($kind -eq 'main-deleted-mark') { $m = $story.Paragraphs.Item(2).Range; $mk = $story.Duplicate; $mk.SetRange($m.End - 1, $m.End); $mk.Text = '' ; $story = Get-Story $doc $kind }
        $before = Dump $story
        if ($op -like 'convert*') {
          $r = $story.Duplicate; $r.SetRange($base + $target.Length - $(if ($op -eq 'convert-inline') { 3 } else { 5 }), $base + $target.Length)
          $msg = Invoke-Conversion $r
        } else {
          $r = $story.Duplicate; $r.SetRange($base + $target.Length, $base + $target.Length)
          $msg = @(Invoke-Paste $r $(if ($op -eq 'paste-inline') { '$y$' } else { '\ref{eq:a}' }) | Where-Object { $_ })
        }
        $story = Get-Story $doc $kind
        Write-Output "== $op / $kind  msgs [$($msg -join ' | ')]"
        Write-Output "  before: $before"
        Write-Output "  after:  $(Dump $story)"
        $d1 = $doc.Undo(1); Write-Output "  undo: $d1 -> $(Dump (Get-Story $doc $kind))"
        Write-Output "  revisions: $(@($story.Revisions | ForEach-Object { "$($_.Type)[$(Format-StoryText $_.Range.Text)]" }) -join ' ')"
      } catch { Write-Output "== $op / $kind  ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } finally { $doc.Close([ref]0) }
    }
  }
} finally { Stop-ConversionHarness }
