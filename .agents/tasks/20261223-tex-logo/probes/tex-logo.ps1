# Probe (plain hidden Word, no add-in; Word must not be running): the TeX and LaTeX logos written as text with
# per-character formatting, as the add-in would write them: the LaTeX command text is replaced by the plain letters
# (taking the first replaced character's formatting), then each letter gets Font.Size, Font.Position and Font.Spacing
# computed from the first letter's size. Reads each letter's values and run XML; a fractional Position; one custom
# undo record; Track Changes; a bold first character; footnote, comment, header and text box; typing and Backspace
# after the logo; save as .docx and reopen; and a PDF of the logos in several fonts and sizes. One progress line per step.
param([string]$OutDir = $env:TEMP)
$out = New-Object System.Collections.Generic.List[string]
$clock = [Diagnostics.Stopwatch]::StartNew()
function Note([string]$line) { $line = ('{0,6:N1}s {1}' -f $clock.Elapsed.TotalSeconds, $line); $out.Add($line); Write-Output $line }
# (letter, size scale, raise in em, kern after in em) from latex.ltx: \TeX = T\kern-.1667em\lower.5ex\hbox{E}\kern-.125emX,
# \LaTeX = L\kern-.36em{A at \sf@size raised to the height of T}\kern-.15em\TeX.
# Font.AllCaps on lower-case a and e was tried first: Range.Text then reads LATEX all the same, so the letters are capitals.
$tex = @(@('T', 1.0, 0.0, -0.1667), @('E', 1.0, -0.215, -0.125), @('X', 1.0, 0.0, 0.0))
$latex = @(@('L', 1.0, 0.0, -0.36), @('A', 0.7, 0.2, -0.15)) + $tex
function Apply-Logo($story, [int]$start, [int]$end, $glyphs) {
    $range = $story.Duplicate; $range.SetRange($start, $end)
    $range.Text = (($glyphs | ForEach-Object { $_[0] }) -join '')
    $size = $story.Duplicate; $size.SetRange($start, $start + 1); $size = $size.Font.Size
    for ($i = 0; $i -lt $glyphs.Count; $i++) {
        $g = $glyphs[$i]
        $c = $story.Duplicate; $c.SetRange($start + $i, $start + $i + 1)
        if ($g[1] -ne 1.0) { $c.Font.Size = [Math]::Round($size * $g[1] * 2, [MidpointRounding]::AwayFromZero) / 2 }
        if ($g[2] -ne 0.0) { $c.Font.Position = [int][Math]::Round($size * $g[2], [MidpointRounding]::AwayFromZero) }
        if ($g[3] -ne 0.0) { $c.Font.Spacing = [Math]::Round($size * $g[3] * 20, [MidpointRounding]::AwayFromZero) / 20 }
    }
    $r = $story.Duplicate; $r.SetRange($start, $start + $glyphs.Count); return $r
}
function Rng([int]$a, [int]$b) { $r = $doc.Content.Duplicate; $r.SetRange($a, $b); return $r }
function Describe($range) {
    $parts = foreach ($c in $range.Characters) { "$($c.Text)(sz $($c.Font.Size) pos $($c.Font.Position) sp $($c.Font.Spacing) b $($c.Font.Bold))" }
    "[$($range.Text)] " + ($parts -join ' ')
}
function RunXml($range) {
    $x = [xml]$range.WordOpenXML
    $ns = New-Object Xml.XmlNamespaceManager($x.NameTable); $ns.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
    (@($x.SelectNodes('//w:body//w:r', $ns)) | ForEach-Object {
        $p = $_.SelectSingleNode('w:rPr', $ns)
        $props = if ($p) { (@($p.ChildNodes) | ForEach-Object { $v = $_.GetAttribute('val', $ns.LookupNamespace('w')); "$($_.LocalName)=$v" }) -join ',' } else { '' }
        "{$($_.InnerText)|$props}"
    }) -join ' '
}
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Close Word first.' }
$word = New-Object -ComObject Word.Application
if ($word.Documents.Count -ne 0) { throw 'Word already had documents; aborting without Quit.' }
try {
    $word.Visible = $false
    $doc = $word.Documents.Add()
    $doc.Content.Text = 'see \LaTeX and \TeX here'
    Note "default font: $($doc.Content.Font.Name) / ascii $($doc.Content.Font.NameAscii), size $($doc.Content.Font.Size)"
    $t = $doc.Content.Text
    $s = $t.IndexOf('\TeX'); $r = Apply-Logo $doc.Content $s ($s + 4) $tex
    Note "main \TeX: $(Describe $r)"
    $s = $doc.Content.Text.IndexOf('\LaTeX')
    $word.UndoRecord.StartCustomRecord('probe')
    $r = Apply-Logo $doc.Content $s ($s + 6) $latex
    $word.UndoRecord.EndCustomRecord()
    Note "main \LaTeX: $(Describe $r)"
    Note "paragraph text: [$($doc.Paragraphs.Item(1).Range.Text)]"
    Note "run XML: $(RunXml $doc.Paragraphs.Item(1).Range)"
    $doc.Undo(1) | Out-Null
    Note "after one Undo: [$($doc.Paragraphs.Item(1).Range.Text)]"
    $doc.Redo(1) | Out-Null
    Note "after Redo: [$($doc.Paragraphs.Item(1).Range.Text)]"

    $c = (Rng (0) (1)); $c.Font.Position = 2.5; Note "Position 2.5 set: reads $($c.Font.Position); XML $(RunXml $c)"; $c.Font.Position = 0
    $c.Font.Spacing = -1.83; Note "Spacing -1.83 set: reads $($c.Font.Spacing); XML $(RunXml $c)"; $c.Font.Spacing = 0
    $c.Font.Size = 7.35; Note "Size 7.35 set: reads $($c.Font.Size)"; $c.Font.Size = 10.5

    # Typing after the logos (caret right after X).
    $xEnd = $doc.Content.Text.IndexOf('LATEX') + 5
    (Rng ($xEnd) ($xEnd)).Select(); $word.Selection.TypeText('Z')
    Note "typed Z after LaTeX: [$($doc.Paragraphs.Item(1).Range.Text)]; Z: $(Describe (Rng ($xEnd) ($xEnd + 1)))"
    $word.Selection.TypeBackspace(); $word.Selection.TypeBackspace()
    Note "two Backspaces: [$($doc.Paragraphs.Item(1).Range.Text)]; now last of logo: $(Describe (Rng ($xEnd - 2) ($xEnd - 1)))"
    $word.Selection.TypeText('X')
    Note "typed X: $(Describe (Rng ($xEnd - 5) ($xEnd)))"
    # Typing right after the A (inside the logo).
    $a = $doc.Content.Text.IndexOf('LATEX') + 2
    (Rng ($a) ($a)).Select(); $word.Selection.TypeText('q')
    Note "typed q after A: $(Describe (Rng ($a - 2) ($a + 4)))"
    $word.Selection.TypeBackspace()

    # Bold first character.
    $p = $doc.Content; $p.InsertParagraphAfter(); $p = $doc.Paragraphs.Item(2).Range; $p.Text = 'b \LaTeX b'
    $s = $doc.Paragraphs.Item(2).Range.Start + 2
    (Rng ($s) ($s + 1)).Font.Bold = 1
    $r = Apply-Logo $doc.Content $s ($s + 6) $latex
    Note "bold first char: $(Describe $r)"

    # Track Changes.
    $doc.Content.InsertParagraphAfter(); $doc.Paragraphs.Item(3).Range.Text = 't \LaTeX t'
    $doc.TrackRevisions = $true
    $s = $doc.Paragraphs.Item(3).Range.Start + 2
    $r = Apply-Logo $doc.Content $s ($s + 6) $latex
    Note "tracked: $(Describe $r)"
    Note "tracked revisions in paragraph 3: $(@($doc.Paragraphs.Item(3).Range.Revisions | ForEach-Object { "type $($_.Type) [$($_.Range.Text)] fmt [$($_.FormatDescription)]" }) -join '; ')"
    $doc.TrackRevisions = $false
    $doc.Revisions.AcceptAll()
    Note "after AcceptAll: $(Describe (Rng ($s) ($s + 5)))"

    # Other stories.
    $note = $doc.Footnotes.Add((Rng (3) (3))); $note.Range.Text = 'n \TeX n'
    $r = Apply-Logo $note.Range ($note.Range.Start + 2) ($note.Range.Start + 6) $tex; Note "footnote: $(Describe $r)"
    $comment = $doc.Comments.Add((Rng (0) (3)), 'c \LaTeX c')
    $r = Apply-Logo $comment.Range ($comment.Range.Start + 2) ($comment.Range.Start + 8) $latex; Note "comment: $(Describe $r)"
    $header = $doc.Sections.Item(1).Headers.Item(1).Range; $header.Text = 'h \LaTeX h'
    $r = Apply-Logo $header ($header.Start + 2) ($header.Start + 8) $latex; Note "header: $(Describe $r)"
    $shape = $doc.Shapes.AddTextbox(1, 100, 300, 200, 50, (Rng (0) (0)))
    $tb = $shape.TextFrame.TextRange; $tb.Text = 'x \LaTeX x'
    $r = Apply-Logo $tb ($tb.Start + 2) ($tb.Start + 8) $latex; Note "text box: $(Describe $r)"

    $path = Join-Path $OutDir ('tex-logo-probe-' + [guid]::NewGuid().ToString('N') + '.docx')
    Note "saving $path"; $doc.SaveAs2([string]$path, 16); $doc.Close([ref]0)
    Note "saved; reopening"; $doc = $word.Documents.Open($path)
    $s = $doc.Content.Text.IndexOf('LATEX')
    Note "reopened: $(Describe (Rng ($s) ($s + 5))); comment: $(Describe $doc.Comments.Item(1).Range)"
    $doc.Close([ref]0)

    # Rendering samples.
    $doc = $word.Documents.Add()
    $fonts = @('Times New Roman', 'Century', 'Yu Mincho', 'Cambria', 'Calibri', 'Yu Gothic')
    $rows = foreach ($size in @(10.5, 24)) { foreach ($font in $fonts) { , @($font, $size) } }
    $doc.Content.Text = (($rows | ForEach-Object { 'with \LaTeX and \TeX, as letters LaTeX TeX' }) -join "`r")
    Add-Type -AssemblyName System.Drawing
    $images = @()
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $par = $doc.Paragraphs.Item($i + 1).Range
        $par.Font.Name = [string]$rows[$i][0]; $par.Font.Size = [single]$rows[$i][1]
        $s = $par.Start + $par.Text.IndexOf('\LaTeX'); Apply-Logo $doc.Content $s ($s + 6) $latex | Out-Null
        $par = $doc.Paragraphs.Item($i + 1).Range
        $s = $par.Start + $par.Text.IndexOf('\TeX'); Apply-Logo $doc.Content $s ($s + 4) $tex | Out-Null
        $par = $doc.Paragraphs.Item($i + 1).Range
        $stream = New-Object IO.MemoryStream(, [byte[]]$par.EnhMetaFileBits)
        $images += , @("$($rows[$i][0]) $($rows[$i][1])", (New-Object System.Drawing.Imaging.Metafile($stream)))
        Note "rendered $($rows[$i][0]) $($rows[$i][1])"
    }
    $rowHeight = 90; $width = 1400
    $bmp = [System.Drawing.Bitmap]::new([int]$width, [int]($rowHeight * $images.Count))
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::White); $g.SmoothingMode = 'AntiAlias'
    $label = New-Object System.Drawing.Font('Segoe UI', 9)
    for ($k = 0; $k -lt $images.Count; $k++) {
        $name, $meta = $images[$k]
        $g.DrawString($name, $label, [System.Drawing.Brushes]::DarkBlue, 2, $k * $rowHeight)
        $scale = [Math]::Min(3.0, ($rowHeight - 18) / [double]$meta.Height)
        $g.DrawImage($meta, 4, $k * $rowHeight + 16, [int]($meta.Width * $scale), [int]($meta.Height * $scale))
    }
    $png = Join-Path $OutDir 'tex-logo-probe.png'
    $bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
    Note "rendering samples: $png"
    $doc.Close([ref]0)
}
catch { Note "ERROR: $($_.Exception.Message) at $($_.InvocationInfo.ScriptLineNumber)" }
finally {
    foreach ($d in @($word.Documents)) { $d.Close([ref]0) }
    $word.Quit([ref]0)
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}
