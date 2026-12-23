# Probe (20261224-insert-after-math): paste a reference or a TeX logo through the add-in at the end of an inline equation.
param([string]$SaveDir, [string[]]$Only = @())
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$clock = [Diagnostics.Stopwatch]::StartNew()
function Note([string]$s) { Write-Output ('{0,6:N1}s {1}' -f $clock.Elapsed.TotalSeconds, $s) }

function Get-Story($doc, [string]$story) {
  switch ($story) {
    'main'     { $doc.Content }
    'footnote' { $doc.Footnotes.Item(1).Range }
    'header'   { $doc.Sections.Item(1).Headers.Item(1).Range }
    'textbox'  { $doc.Shapes.Item(1).TextFrame.TextRange }
    'cell'     { $doc.Tables.Item(1).Cell(1, 1).Range }
  }
}
function Show($story) {
  $text = "$($story.Text)"
  foreach ($m in $story.OMaths) { $t = $m.Range.Text; $i = $text.IndexOf($t); if ($i -ge 0) { $text = $text.Substring(0, $i) + '<m>' + $text.Substring($i + $t.Length) } }
  return (Format-StoryText $text)
}
function State($doc, [string]$story) {
  $s = Get-Story $doc $story
  $rev = @($doc.StoryRanges | ForEach-Object { $_.Revisions } | ForEach-Object { "$($_.Type)[$(Format-StoryText $_.Range.Text)]" }) -join ' '
  "[$(Show $s)] math $($s.OMaths.Count) paras $($s.Paragraphs.Count) fields $($s.Fields.Count) revs {$rev}"
}
function Set-Up($doc, [string]$story, [string]$follow, [bool]$bold) {
  $atStart = $follow -eq 'start'; if ($atStart) { $follow = 'space' }
  $doc.ActiveWindow.View.Type = 3
  $first = '\begin{equation}x\label{eq:a}\end{equation}'
  $math = if ($follow -eq 'prime') { '$f''$' } elseif ($follow -eq 'display') { '\[x\]' } else { '$x$' }
  $tail = switch ($follow) { 'display' { '' }  'letter' { 'here' } 'space' { ' here' } 'prime' { ' here' } 'parend' { '' } }
  $target = if ($follow -eq 'display') { $math } else { "see $math$tail" }
  $doc.Content.Text = "$first`ranchor"
  $r = $doc.Content.Duplicate; $null = $r.Find.Execute($first); if (Invoke-Conversion $r) { throw 'eq:a failed' }
  switch ($story) {
    'main'     { $doc.Content.InsertParagraphAfter(); $doc.Paragraphs.Item($doc.Paragraphs.Count).Range.InsertBefore($target) }
    'footnote' { $a = $doc.Content.Duplicate; $null = $a.Find.Execute('anchor'); $a.Collapse(0); $n = $doc.Footnotes.Add($a); $n.Range.Text = $target }
    'header'   { $doc.Sections.Item(1).Headers.Item(1).Range.Text = $target }
    'textbox'  { $null = $doc.Shapes.AddTextbox(1, 300, 60, 120, 40, $doc.Paragraphs.Item(2).Range); $doc.Shapes.Item(1).TextFrame.TextRange.Text = $target }
    'cell'     { $doc.Content.InsertParagraphAfter(); $t = $doc.Tables.Add($doc.Paragraphs.Item($doc.Paragraphs.Count).Range, 1, 2); $t.Cell(1, 1).Range.Text = $target; $t.Cell(1, 2).Range.Text = 'z' }
  }
  $s = Get-Story $doc $story
  if ($bold) { $s.Paragraphs.Item($s.Paragraphs.Count).Range.Font.Bold = $true }
  if ($story -eq 'main') { $s = $s.Paragraphs.Item($s.Paragraphs.Count).Range }
  $i = "$($s.Text)".IndexOf($math); if ($i -lt 0) { throw "no $math" }
  $r = $s.Duplicate; $r.SetRange($s.Start + $i, $s.Start + $i + $math.Length)
  $m = Invoke-Conversion $r; if ($m) { throw "math failed: $m" }
  $s = Get-Story $doc $story
  $inline = $null; foreach ($o in $s.OMaths) { $inline = $o }
  if ($atStart) { return $inline.Range.Start }
  return $inline.Range.End
}
$exp = @{ tex = 3; latex = 5 }
$items = [ordered]@{ ref = '\ref{eq:a}'; eqref = '\eqref{eq:a}'; pageref = '\pageref{eq:a}'; tex = '\TeX'; latex = '\LaTeX'; math = '$y$' }
$contexts = @(
  @('main', 'display', $false), @('main', 'start', $false), @('main', 'letter', $false), @('main', 'space', $false), @('main', 'parend', $false), @('main', 'prime', $false), @('main', 'space', $true),
  @('footnote', 'space', $false), @('footnote', 'parend', $false), @('header', 'space', $false), @('header', 'parend', $false),
  @('textbox', 'parend', $false), @('cell', 'parend', $false), @('cell', 'space', $false))
Start-ConversionHarness -Configuration Release
try {
  foreach ($c in $contexts) {
    $story, $follow, $bold = $c
    foreach ($tracked in @($false, $true)) {
      foreach ($item in $items.Keys) {
        if ($item -eq 'math' -and -not $Only) { continue }
        $id = "$story/$follow$(if ($bold) { '/bold' })/$(if ($tracked) { 'tracked' } else { 'plain' })/$item"
        if ($Only -and $Only -notcontains $id) { continue }
        $t0 = $clock.Elapsed.TotalSeconds
        $doc = $script:HarnessWord.Documents.Add()
        $save = $SaveDir -and -not $tracked -and $item -in @('eqref', 'latex')
        $path = if ($save) { Join-Path $SaveDir (($id -replace '/', '-') + '.docx') }
        try {
          $at = Set-Up $doc $story $follow $bold
          if ($tracked) { $doc.TrackRevisions = $true }
          $s0 = State $doc $story
          $range = (Get-Story $doc $story).Duplicate; $range.SetRange($at, $at)
          $messages = @(Invoke-Paste $range $items[$item] | Where-Object { $_ })
          $s1 = State $doc $story
          $st = Get-Story $doc $story
          $res = $st.Duplicate; $res.SetRange($at, [Math]::Min($at + 12, $st.End)); $inResult = $res.OMaths.Count
          $f = $null; foreach ($x in $st.Fields) { if ($x.Code.Text -match 'REF') { $f = $x } }
          $ch = $st.Duplicate; $ch.SetRange($at, $at + 1)
          $prev = $st.Duplicate; $prev.SetRange($at - 3, $at - 2)
          Note "$id  before $s0"
          Note "    messages [$($messages -join ' | ')] paste $script:HarnessPasteResult"
          Note "    after  $s1"
          Note ("    at-caret math {0}; result-math {1}; first char [{2}] bold {3} italic {4} font {5} size {6}; 'see' bold {7} font {8}" -f $ch.OMaths.Count, $(if ($f) { $f.Result.OMaths.Count } else { 'n/a' }), $ch.Text, $ch.Font.Bold, $ch.Font.Italic, $ch.Font.Name, $ch.Font.Size, $prev.Font.Bold, $prev.Font.Name)
          if ($item -in @('tex', 'latex')) {
            $letters = for ($k = 0; $k -lt $exp[$item]; $k++) { $l = $st.Duplicate; $l.SetRange($at + $k, $at + $k + 1); $font = $l.Font
              $xml = [xml]$l.WordOpenXML; $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable); $ns.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
              $run = $xml.SelectSingleNode('//w:body//w:r[w:t]', $ns)
              "$($l.Text) $($font.Size) $($font.Position) $($font.Spacing) $([int]$run.SelectSingleNode('w:rPr/w:position/@w:val', $ns).Value) $([int]$run.SelectSingleNode('w:rPr/w:spacing/@w:val', $ns).Value)" }
            Note "    letters: $($letters -join ', ')"
          }
          $mm = $null; foreach ($o in $st.OMaths) { $mm = $o }
          Note "    equation now $($mm.Range.Start)-$($mm.Range.End) [$($mm.Range.Text.Length) chars]; field result $(if ($f) { "$($f.Result.Start)-$($f.Result.End), code $($f.Code.Start)-$($f.Code.End)" })"
          $sel = $script:HarnessWord.Selection
          $selStart = $sel.Start
          $script:HarnessWord.Selection.TypeText('Z')
          $z = (Get-Story $doc $story).Duplicate; $z.SetRange($selStart, $selStart + 1)
          Note "    caret $selStart; typed: $(State $doc $story); Z [$($z.Text)] in math $($z.OMaths.Count)"
          $d1 = $doc.Undo(1); $u1 = State $doc $story
          $d2 = $doc.Undo(1); $u2 = State $doc $story
          Note "    undo1 $d1 == after: $($u1 -eq $s1)$(if ($u1 -ne $s1) { " ($u1)" }); undo2 $d2 == before: $($u2 -eq $s0)$(if ($u2 -ne $s0) { " ($u2)" }); tracking $($doc.TrackRevisions)"
          if ($u2 -ne $s0) { $d3 = $doc.Undo(1); Note "    undo3 $d3 -> $(State $doc $story)" }
        } catch { Note "$id  ERROR $($_.Exception.Message) line $($_.InvocationInfo.ScriptLineNumber)" }
        finally { $doc.Close([ref]0) }
        if ($save) {
          $doc = $script:HarnessWord.Documents.Add()
          try {
            $at = Set-Up $doc $story $follow $bold
            $range = (Get-Story $doc $story).Duplicate; $range.SetRange($at, $at)
            $null = Invoke-Paste $range $items[$item]
            Note "    to save: $(State $doc $story)"
            $doc.SaveAs2([string]$path, 16)
          } catch { Note "    SAVE ERROR $($_.Exception.Message)" } finally { $doc.Close([ref]0) }
        }
        if ($save -and (Test-Path $path)) {
          $re = $script:HarnessWord.Documents.Open($path)
          try {
            Note "    reopened: $(State $re $story)"
            if ($item -in @('tex', 'latex')) {
              $rs = Get-Story $re $story
              $letters = for ($k = 0; $k -lt $exp[$item]; $k++) { $l = $rs.Duplicate; $l.SetRange($at + $k, $at + $k + 1); $font = $l.Font
                $xml = [xml]$l.WordOpenXML; $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable); $ns.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
                $run = $xml.SelectSingleNode('//w:body//w:r[w:t]', $ns)
                "$($l.Text) $($font.Size) $($font.Position) $($font.Spacing) $([int]$run.SelectSingleNode('w:rPr/w:position/@w:val', $ns).Value) $([int]$run.SelectSingleNode('w:rPr/w:spacing/@w:val', $ns).Value)" }
              Note "    reopened letters: $($letters -join ', ')"
            }
          } finally { $re.Close([ref]0) }
        }
        Note ("    ({0:N1}s)" -f ($clock.Elapsed.TotalSeconds - $t0))
      }
    }
  }
} finally { Stop-ConversionHarness }
