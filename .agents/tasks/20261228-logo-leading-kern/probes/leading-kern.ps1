# Probe for issue #42 (plain hidden Word, no add-in; Word must not be running): which character formatting text typed
# at the start of a paragraph takes from the character after it, and where that happens.
# Part 1 (properties): one paragraph per case, "Lxyz" where only L has one property set through Range.Font
# (Spacing -3.8 pt as the logo's L at 10.5 pt, Position 2, Size 7.5, Scaling 80, Kerning 8, Bold, FitTextWidth on "Lx");
# the caret is put at the paragraph start with Selection.SetRange and "a" is typed with Selection.TypeText. Reports
# the typed character's Font values and the rPr of its run (WordOpenXML).
# Part 2 (places): L with Spacing -3.8 at the start of: a table cell, a footnote, the primary header, a text box,
# a comment; after a tab and after a manual line break (U+000B) in the main text; and in the middle of a paragraph
# after a space (control). Same typing and report.
# Part 3 (control for Part 1): the same main-text case typed with Selection.TypeText must match the human-typed
# result in the issue (w:spacing -76 on the typed run).
# Part 4 (other representations of the L-A kern), each as "LAxyz" at a paragraph start with 10.5 pt text:
# kern on L (current); kern on a U+200B or a U+2060 put between L and A; an ADVANCE \l 3.8 field between L and A.
# Before typing: Range.Text of the paragraph, Fields.Count, and the horizontal positions (Information 5) of A and x,
# against "LAxyz" without kern. Then "a" is typed at the start as in Part 1 and reported.
# Output: result-leading-kern.txt; progress-leading-kern.log has one line per step (time, case, result, duration).
param([string]$OutDir = $PSScriptRoot)
$ErrorActionPreference = 'Stop'
$progress = Join-Path $OutDir 'progress-leading-kern.log'
$out = New-Object System.Collections.Generic.List[string]
$clock = [Diagnostics.Stopwatch]::StartNew()
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1,6:N1}s {2}' -f (Get-Date), $clock.Elapsed.TotalSeconds, $what) -Encoding UTF8 }
function Note([string]$line) { $out.Add($line); Write-Output $line }
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Close Word first.' }

function Describe($range) {
    $f = $range.Font
    'sz {0} pos {1} sp {2} scale {3} kern {4} b {5} fit {6}' -f $f.Size, $f.Position, $f.Spacing, $f.Scaling, $f.Kerning, $f.Bold, $range.FitTextWidth
}
function RunXml($range) {
    $x = [xml]$range.WordOpenXML
    $ns = New-Object Xml.XmlNamespaceManager($x.NameTable); $ns.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
    (@($x.SelectNodes('//w:body//w:r', $ns)) | ForEach-Object {
        $p = $_.SelectSingleNode('w:rPr', $ns)
        $props = if ($p) { (@($p.ChildNodes) | Where-Object { $_.LocalName -ne 'rFonts' } | ForEach-Object { $v = $_.GetAttribute('val', $ns.LookupNamespace('w')); "$($_.LocalName)=$v" }) -join ',' } else { '' }
        "{$($_.InnerText)|$props}"
    }) -join ' '
}
# Types "a" at the start of $range (a range whose first character is the formatted L) and reports the typed character.
function Type-Before($word, $range, [string]$case) {
    $t = [Diagnostics.Stopwatch]::StartNew()
    $start = $range.Start
    $word.Selection.SetRange($start, $start)
    $word.Selection.TypeText('a')
    $typed = $range.Duplicate; $typed.SetRange($start, $start + 1)
    $next = $range.Duplicate; $next.SetRange($start + 1, $start + 2)
    $line = "$case | typed [$($typed.Text)] $(Describe $typed) xml $(RunXml $typed) | next [$($next.Text)] $(Describe $next)"
    Note $line
    Step ("{0} | {1:N1}s" -f $case, $t.Elapsed.TotalSeconds)
}

Step 'start'
$word = New-Object -ComObject Word.Application
try {
    $word.Visible = $false
    $word.DisplayAlerts = 0
    $doc = $word.Documents.Add()
    Step 'document ready'

    # Part 1 and 3: one property on L, typing at the paragraph start.
    $setters = [ordered]@{
        'spacing'  = { param($r) $r.Font.Spacing = -3.8 }
        'position' = { param($r) $r.Font.Position = 2 }
        'size'     = { param($r) $r.Font.Size = 7.5 }
        'scaling'  = { param($r) $r.Font.Scaling = 80 }
        'kerning'  = { param($r) $r.Font.Kerning = 8 }
        'bold'     = { param($r) $r.Font.Bold = 1 }
        'fittext'  = { param($r) $r.FitTextWidth = 10 }
    }
    # One paragraph per main-text case: the seven properties, then after a tab, after a manual line break, after a space.
    $lines = @($setters.Keys | ForEach-Object { 'Lxyz' }) + @("x`tLxyz", "x$([char]11)Lxyz", 'x Lxyz', '')
    $doc.Content.Text = $lines -join "`r"
    $i = 0
    foreach ($name in $setters.Keys) {
        $i++
        $para = $doc.Paragraphs.Item($i).Range
        $target = $para.Duplicate; $target.SetRange($para.Start, $para.Start + $(if ($name -eq 'fittext') { 2 } else { 1 }))
        & $setters[$name] $target
        $para = $doc.Paragraphs.Item($i).Range
        Type-Before $word $para "property $name"
    }

    # Part 2: places, with Spacing on L.
    function Prepare($range) {
        $range.Text = 'Lxyz'
        $l = $range.Duplicate; $l.SetRange($range.Start, $range.Start + 1); $l.Font.Spacing = -3.8
        return $l
    }
    foreach ($case in @('place after a tab', 'place after a manual line break', 'place after a space (control)')) {
        $i++
        $para = $doc.Paragraphs.Item($i).Range
        $l = $para.Duplicate; $l.SetRange($para.Start + 2, $para.Start + 3); $l.Font.Spacing = -3.8
        Type-Before $word $l $case
    }

    # Part 4: other representations of the L-A kern at a paragraph start.
    $reps = [ordered]@{
        'none'      = { param($p) }
        'kern on L' = { param($p) $r = $p.Duplicate; $r.SetRange($p.Start, $p.Start + 1); $r.Font.Spacing = -3.8 }
        'U+200B'    = { param($p) $r = $p.Duplicate; $r.SetRange($p.Start + 1, $p.Start + 1); $r.InsertAfter([string][char]0x200B); $r.Font.Spacing = -3.8 }
        'U+2060'    = { param($p) $r = $p.Duplicate; $r.SetRange($p.Start + 1, $p.Start + 1); $r.InsertAfter([string][char]0x2060); $r.Font.Spacing = -3.8 }
        'ADVANCE'   = { param($p) $r = $p.Duplicate; $r.SetRange($p.Start + 1, $p.Start + 1); $doc.Fields.Add($r, -1, 'ADVANCE \l 3.8', $false) | Out-Null }
    }
    foreach ($name in $reps.Keys) {
        $last = $doc.Content.Duplicate; $last.Collapse(0)
        $last.InsertParagraphAfter()
        $last = $doc.Content.Duplicate; $last.Collapse(0); $last.Move(4, -1) | Out-Null
        $last.InsertBefore('LAxyz')
        $para = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range
        & $reps[$name] $para
        $para = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range
        $text = ($para.Text.ToCharArray() | ForEach-Object { if ([int]$_ -lt 32 -or [int]$_ -gt 126) { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join ''
        $a = $para.Characters | Where-Object { $_.Text -eq 'A' } | Select-Object -First 1
        $x = $para.Characters | Where-Object { $_.Text -eq 'x' } | Select-Object -First 1
        Note ("representation {0} | text [{1}] fields {2} | A at {3} x at {4}" -f $name, $text, $para.Fields.Count, $a.Information(5), $x.Information(5))
        Type-Before $word $para "representation $name"
    }

    $end = $doc.Paragraphs.Item($doc.Paragraphs.Count).Range
    $table = $doc.Tables.Add($end, 1, 2)
    $cell = $table.Cell(1, 2).Range
    $l = Prepare $cell
    Type-Before $word $l 'place table cell start'

    $anchor = $doc.Paragraphs.Item(1).Range; $anchor.Collapse(0); $anchor.Move(1, -1) | Out-Null
    $note = $doc.Footnotes.Add($anchor)
    $l = Prepare $note.Range
    Type-Before $word $l 'place footnote start'

    $header = $doc.Sections.Item(1).Headers.Item(1).Range
    $l = Prepare $header
    Type-Before $word $l 'place header start'

    $box = $doc.Shapes.AddTextbox(1, 100, 100, 200, 50)
    $l = Prepare $box.TextFrame.TextRange
    Type-Before $word $l 'place text box start'

    $commentAnchor = $doc.Paragraphs.Item(1).Range
    $comment = $doc.Comments.Add($commentAnchor, 'x')
    $l = Prepare $comment.Range
    Type-Before $word $l 'place comment start'

    $doc.Close([ref]0)
}
finally {
    if ($word.Documents.Count -eq 0) { $word.Quit() } else { Step 'other documents open: Word left running' }
    [Runtime.InteropServices.Marshal]::ReleaseComObject($word) | Out-Null
    Step 'stopped'
}
$out | Set-Content -LiteralPath (Join-Path $OutDir 'result-leading-kern.txt') -Encoding UTF8
