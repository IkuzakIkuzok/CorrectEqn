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
  switch ($kind) { 'header' { $doc.Sections.Item(1).Headers.Item(1).Range } 'textbox' { $doc.Shapes.Item(1).TextFrame.TextRange } 'footnote' { $doc.Footnotes.Item(1).Range } default { $doc.Content } }
}
Start-ConversionHarness -Configuration $Configuration
try {
  foreach ($op in @('convert-inline', 'paste-inline', 'paste-display-empty', 'convert-display')) {
    foreach ($kind in @('main-last', 'main-middle', 'header', 'textbox', 'footnote', 'cell')) {
      $doc = $script:HarnessWord.Documents.Add()
      try {
        $doc.ActiveWindow.View.Type = 3
        $target = switch ($op) { 'convert-inline' { 'see $x$' } 'paste-inline' { 'see ' } 'paste-display-empty' { '' } 'convert-display' { '\[x\]' } }
        switch ($kind) {
          'main-last'   { $doc.Content.Text = "anchor`r$target" }
          'main-middle' { $doc.Content.Text = "anchor`r$target`rnext" }
          'header'      { $doc.Content.Text = 'anchor'; $doc.Sections.Item(1).Headers.Item(1).Range.Text = $target }
          'textbox'     { $doc.Content.Text = 'anchor'; $null = $doc.Shapes.AddTextbox(1, 300, 60, 120, 40, $doc.Paragraphs.Item(1).Range); $doc.Shapes.Item(1).TextFrame.TextRange.Text = $target }
          'footnote'    { $doc.Content.Text = 'anchor'; $a = $doc.Content.Duplicate; $a.SetRange(6, 6); $n = $doc.Footnotes.Add($a); $n.Range.Text = $target }
          'cell'        { $doc.Content.Text = 'anchor'; $doc.Content.InsertParagraphAfter(); $t = $doc.Tables.Add($doc.Paragraphs.Item(2).Range, 1, 2); $t.Cell(1, 1).Range.Text = $target; $t.Cell(1, 2).Range.Text = 'z' }
        }
        $story = Get-Story $doc $kind
        $base = if ($kind -like 'main*') { $story.Paragraphs.Item(2).Range.Start } elseif ($kind -eq 'cell') { $doc.Tables.Item(1).Cell(1, 1).Range.Start } else { $story.Start }
        $doc.TrackRevisions = $true
        $before = Dump $story
        if ($op -like 'convert*') {
          $r = $story.Duplicate; $r.SetRange($base + $target.Length - $(if ($op -eq 'convert-inline') { 3 } else { 5 }), $base + $target.Length)
          $msg = Invoke-Conversion $r
        } else {
          $r = $story.Duplicate; $r.SetRange($base + $target.Length, $base + $target.Length)
          $msg = @(Invoke-Paste $r $(if ($op -eq 'paste-inline') { '$y$' } else { '\[y\]' }) | Where-Object { $_ })
        }
        $story = Get-Story $doc $kind
        Write-Output "== $op / $kind  msgs [$($msg -join ' | ')]"
        Write-Output "  before: $before"
        Write-Output "  after:  $(Dump $story)"
        Write-Output "  revisions: $(@($story.Revisions | ForEach-Object { "$($_.Type)[$(Format-StoryText $_.Range.Text)]" }) -join ' ')"
      } catch { Write-Output "== $op / $kind  ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } finally { $doc.Close([ref]0) }
    }
  }
} finally { Stop-ConversionHarness }
