# Probe (issue #29): which paragraph mark is new after InsertXML at a paragraph's end with Track Changes on.
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName 'System.Xml.Linq'
function Dump($story) {
  $out = @()
  foreach ($c in $story.Characters) {
    $t = $c.Text; $s = if ($t -eq "`r") { '¶' } elseif ($t -eq [string][char]7) { '¤' } else { $t }
    $rev = @($c.Revisions | ForEach-Object { $_.Type }) -join ''
    $out += "$($c.Start):$s$(if ($rev) { "<$rev>" })"
  }
  $out -join ' '
}
function Get-Story($doc, $kind) {
  switch ($kind) { 'header' { $doc.Sections.Item(1).Headers.Item(1).Range } 'textbox' { $doc.Shapes.Item(1).TextFrame.TextRange } default { $doc.Content } }
}
Start-ConversionHarness -Configuration Debug
try {
  foreach ($kind in @('main-middle', 'header', 'textbox')) {
    foreach ($remove in @('reject')) {
      $doc = $script:HarnessWord.Documents.Add()
      try {
        $doc.ActiveWindow.View.Type = 3
        switch ($kind) {
          'main-last'   { $doc.Content.Text = "anchor`rsee x" }
          'main-middle' { $doc.Content.Text = "anchor`rsee x`rnext" }
          'header'      { $doc.Content.Text = 'anchor'; $doc.Sections.Item(1).Headers.Item(1).Range.Text = 'see x' }
          'textbox'     { $doc.Content.Text = 'anchor'; $null = $doc.Shapes.AddTextbox(1, 300, 60, 120, 40, $doc.Paragraphs.Item(1).Range); $doc.Shapes.Item(1).TextFrame.TextRange.Text = 'see x' }
        }
        $story = Get-Story $doc $kind
        $i = "$($story.Text)".IndexOf('see x'); $at = $story.Start + $i + 5
        $p = $story.Duplicate; $p.SetRange($at - 1, $at); $source = $p.Paragraphs.Item(1).Range.WordOpenXML
        $p.Paragraphs.Item(1).Range.ParagraphFormat.Alignment = 1
        $doc.TrackRevisions = $true
        $script:HarnessWord.UndoRecord.StartCustomRecord('probe')
        $w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
        $para = [System.Xml.Linq.XElement]::Parse("<w:p xmlns:w='$w'><w:r><w:t>Q</w:t></w:r></w:p>")
        $r = $story.Duplicate; $r.SetRange($at, $at)
        $r.InsertXML([CorrectEqn.Core.FlatOpcPackage]::Create($para, $source))
        $story = Get-Story $doc $kind
        Write-Output "== $kind / remove $remove"
        Write-Output "  after InsertXML: $(Dump $story)"
        if ($remove -eq 'reject') {
          $old = $story.Duplicate; $old.SetRange($at + 2, $at + 3)
          $revs = @($old.Revisions)
          Write-Output "  old mark revisions: $(@($revs | ForEach-Object { "$($_.Type) $($_.Range.Start)-$($_.Range.End)" }) -join ', ')"
          foreach ($rv in $revs) { if ($rv.Type -eq 2 -and $rv.Range.Start -eq $at + 2 -and $rv.Range.End -eq $at + 3) { $rv.Reject() } }
          $story = Get-Story $doc $kind
          Write-Output "  after reject:    $(Dump $story)"
          $remove = 'first'
        }
        # The two marks after Q: at at+1 and at+2.
        $m = if ($remove -eq 'first') { $at + 1 } else { $at + 2 }
        $x = $story.Duplicate; $x.SetRange($m, $m + 1)
        Write-Output "  removing [$([int][char]$x.Text[0])] at $m, its revisions $(@($x.Revisions | ForEach-Object { $_.Type }) -join ',')"
        $x.Text = ''
        $style = $story.Paragraphs.Item($story.Paragraphs.Count).Style.NameLocal
        $story = Get-Story $doc $kind
        Write-Output "  after removal:   $(Dump $story)  paragraphs $($story.Paragraphs.Count) revisions $(@($story.Revisions | ForEach-Object { "$($_.Type)[$($_.Range.Text)]" }) -join ' ')"
        $script:HarnessWord.UndoRecord.EndCustomRecord()
        $story = Get-Story $doc $kind
        $q = $story.Duplicate; $q.SetRange($at, $at + 1)
        Write-Output "  paragraph of Q alignment $($q.Paragraphs.Item(1).Alignment) (1 = centred, set before)"
        $null = $doc.Undo(1); $story = Get-Story $doc $kind
        Write-Output "  after one undo:  $(Dump $story) revisions $(@($story.Revisions).Count)"
      } catch { Write-Output "  ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" } finally { $doc.Close([ref]0) }
    }
  }
} finally { Stop-ConversionHarness }
