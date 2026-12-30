# Word probe for task 20261230-display-spaces (issue #78, Q2): where Word's own hidden bookmarks (_GoBack, _Ref, _Toc)
# lie after ordinary editing, and whether the display conversion of `\[x\]` selected without its spaces is refused
# because of them, with Bookmarks.ShowHidden false (the prototype as it stands) and true (option C': hidden bookmarks
# always checked). G7 converts a selection inside a REF field's code; G8-G10 show which XML names hidden bookmarks
# (a paragraph's, the whole story's) and what the story's XML costs. ShowHidden is a Word-wide setting: it is restored
# at the end of every case.
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this> -Bin <test automation build folder>
param([Parameter(Mandatory = $true)][string]$Bin)
. (Join-Path $PSScriptRoot 'WordProbe.ps1')

function Format-Text([string]$t) {
    -join ($t.ToCharArray() | ForEach-Object {
        $c = [int]$_
        if ($_ -eq "`r") { '<P>' } elseif ($_ -eq "`t") { '<TAB>' } elseif ($c -gt 126 -or $c -lt 32) { '{U+' + $c.ToString('X4') + '}' } else { [string]$_ } })
}
function Show-State([string]$Title) {
    $maths = (@($Doc.OMaths) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ','
    "  $Title text=[$(Format-Text $Doc.Content.Text)] maths=[$maths]"
}
# Lists every bookmark, hidden ones included, and puts ShowHidden back.
function Show-AllBookmarks([string]$Title) {
    $before = $Doc.Bookmarks.ShowHidden
    try { $Doc.Bookmarks.ShowHidden = $true; $list = (@($Doc.Bookmarks) | ForEach-Object { "$($_.Name)@$($_.Range.Start)-$($_.Range.End)" }) -join ',' }
    finally { $Doc.Bookmarks.ShowHidden = $before }
    "  bookmarks $($Title): [$list]  (paragraph ends: $((@($Doc.Paragraphs) | ForEach-Object { $_.Range.End }) -join ','))"
}
# Finds the text in a paragraph's own text, so that fields elsewhere do not shift the position.
function Select-Text([string]$What) {
    foreach ($paragraph in @($Doc.Paragraphs)) {
        $at = $paragraph.Range.Text.IndexOf($What, [StringComparison]::Ordinal)
        if ($at -ge 0) { $start = $paragraph.Range.Start + $at; $Doc.Range($start, $start + $What.Length).Select(); return }
    }
    throw "not found: $What"
}
function Save-Reopen([string]$Name) {
    $path = Join-Path $Folder "$Name.docx"
    $Doc.SaveAs2([string]$path, 16)
    Show-AllBookmarks 'after save'
    $Doc.Close(0)
    $script:Doc = $Word.Documents.Open($path)
    Show-AllBookmarks 'after reopen'
}
# Converts `\[x\]` selected with ShowHidden false, undoes, then again with ShowHidden true (option C'), and undoes.
function Invoke-BothSettings {
    $before = $Doc.Bookmarks.ShowHidden
    try {
        foreach ($show in $false, $true) {
            $Doc.Bookmarks.ShowHidden = $show
            Select-Text '\[x\]'
            "  ShowHidden=$($show): selected $($Word.Selection.Start)-$($Word.Selection.End)"
            "  $(Invoke-Convert)"
            Show-State 'after'
            if ($Doc.OMaths.Count -gt 0) { [void]$Doc.Undo(1); Show-State 'undone' }
        }
    }
    finally { $Doc.Bookmarks.ShowHidden = $before }
}
function Get-Names([string]$Xml) { ([regex]::Matches($Xml, '<w:bookmarkStart [^>]*w:name="([^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique) -join ',' }
function Get-Story($Range) { $story = $Range.Duplicate; [void]$story.WholeStory(); $story }
function Type-Lines([string[]]$Lines) {
    for ($i = 0; $i -lt $Lines.Count; $i++) { if ($i -gt 0) { $Word.Selection.TypeParagraph() }; $Word.Selection.TypeText($Lines[$i]) }
}

$Folder = Join-Path $env:TEMP ('ceq-hidden-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory $Folder)
Start-Probe $Bin
try {
    "ShowHidden at start: $($Word.Documents.Add().Bookmarks.ShowHidden)"; $Word.ActiveDocument.Close([ref]0)

    Invoke-Case 'G1 typed a / "  \[x\]  " / b in order, saved and reopened, \[x\] selected' {
        [void](New-Doc); Type-Lines @('a', '  \[x\]  ', 'b')
        Show-AllBookmarks 'typed, not saved'
        Save-Reopen 'g1'
        Invoke-BothSettings
    }
    Invoke-Case 'G2 typed a / (empty) / b, then "  \[x\]  " typed last into the empty paragraph, saved and reopened' {
        [void](New-Doc); Type-Lines @('a', '', 'b')
        $Word.Selection.SetRange(2, 2); $Word.Selection.TypeText('  \[x\]  ')
        Save-Reopen 'g2'
        Invoke-BothSettings
    }
    Invoke-Case 'G3 as G2, then after reopening "c" typed at the end and saved and reopened again' {
        [void](New-Doc); Type-Lines @('a', '', 'b')
        $Word.Selection.SetRange(2, 2); $Word.Selection.TypeText('  \[x\]  ')
        Save-Reopen 'g3a'
        $end = $Doc.Content.End - 1; $Doc.Range($end, $end).Select(); $Word.Selection.TypeText('c')
        Show-AllBookmarks 'typed c, not saved'
        Save-Reopen 'g3b'
        Invoke-BothSettings
    }
    Invoke-Case 'G4 as G2, the caret placed inside \[x\] after reopening, converted with ShowHidden true' {
        [void](New-Doc); Type-Lines @('a', '', 'b')
        $Word.Selection.SetRange(2, 2); $Word.Selection.TypeText('  \[x\]  ')
        Save-Reopen 'g4'
        $before = $Doc.Bookmarks.ShowHidden
        try { $Doc.Bookmarks.ShowHidden = $true; $Word.Selection.SetRange(6, 6); "  caret 6: $(Invoke-Convert)"; Show-State 'after' }
        finally { $Doc.Bookmarks.ShowHidden = $before }
    }
    Invoke-Case 'G5 heading Intro; cross-reference to it (_Ref) typed after "text"; table of contents (_Toc) at the end' {
        [void](New-Doc "Intro`rtext`r  \[x\]  `rb")
        $Doc.Paragraphs.Item(1).Style = -2
        $end = $Doc.Paragraphs.Item(2).Range.End - 1; $Doc.Range($end, $end).Select()
        $Word.Selection.InsertCrossReference(1, -1, 1)
        Show-AllBookmarks 'after cross-reference'
        $end = $Doc.Content.End - 1; $Doc.Range($end, $end).InsertParagraphAfter()
        $end = $Doc.Content.End - 1; [void]$Doc.TablesOfContents.Add($Doc.Range($end, $end))
        Show-AllBookmarks 'after table of contents'
        Show-State 'document'
        $name = @($Doc.Range(0, 5).Bookmarks | Select-Object -First 1)
        "  ShowHidden=$($Doc.Bookmarks.ShowHidden): heading Range.Bookmarks count $($Doc.Range(0, 5).Bookmarks.Count)"
        $hidden = [regex]::Matches($Doc.Paragraphs.Item(1).Range.WordOpenXML, 'w:bookmarkStart [^>]*w:name="([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
        "  heading WordOpenXML bookmarkStart names: [$($hidden -join ',')]"
        foreach ($n in $hidden) { $b = $Doc.Bookmarks.Item($n); "  Bookmarks.Item($n) with ShowHidden false: $($b.Range.Start)-$($b.Range.End)" }
        Invoke-BothSettings
    }
    Invoke-Case 'G7 as G5 without the TOC, 18-23 selected (inside the REF field after "text")' {
        [void](New-Doc "Intro`rtext`r  \[x\]  `rb")
        $Doc.Paragraphs.Item(1).Style = -2
        $end = $Doc.Paragraphs.Item(2).Range.End - 1; $Doc.Range($end, $end).Select()
        $Word.Selection.InsertCrossReference(1, -1, 1)
        $Doc.Range(18, 23).Select()
        "  selected [$(Format-Text $Word.Selection.Text)] $($Word.Selection.Start)-$($Word.Selection.End) fields $($Word.Selection.Fields.Count)"
        "  $(Invoke-Convert)"
        Show-State 'after'
    }
    Invoke-Case 'G6 _GoBack by other saves: Save after a typed change, WordBasic FileSave, the Save As dialog executed' {
        [void](New-Doc); Type-Lines @('a', '', 'b')
        $Word.Selection.SetRange(2, 2); $Word.Selection.TypeText('  \[x\]  ')
        $path = Join-Path $Folder 'g6.docx'; $Doc.SaveAs2([string]$path, 16)
        $Word.Selection.SetRange(9, 9); $Word.Selection.TypeText(' ')
        $Doc.Save(); Show-AllBookmarks 'after Save'
        $Word.Selection.TypeText(' ')
        try { $Word.WordBasic.FileSave(); Show-AllBookmarks 'after WordBasic FileSave' } catch { "  WordBasic FileSave: $($_.Exception.Message)" }
        $Word.Selection.TypeText(' ')
        try {
            $dialog = $Word.Dialogs.Item(84); $dialog.Name = (Join-Path $Folder 'g6b.docx'); [void]$dialog.Execute()
            Show-AllBookmarks 'after Save As dialog'
        }
        catch { "  Save As dialog: $($_.Exception.Message)" }
        $path = $Doc.FullName; $Doc.Close(0); $script:Doc = $Word.Documents.Open($path)
        Show-AllBookmarks 'after reopen'
        $xml = $Doc.Content.WordOpenXML
        "  _GoBack in the reopened document's XML: $($xml.Contains('_GoBack'))"
    }
    Invoke-Case 'G8 hidden bookmarks crossing the paragraph of a¶  \[x\]  ¶b: which XML names them' {
        [void](New-Doc "a`r  \[x\]  `rb")
        foreach ($b in @(@('_Ref1', 0, 4), @('_Ref2', 9, 13), @('_Ref3', 0, 13), @('_GoBack', 11, 11))) { [void]$Doc.Bookmarks.Add($b[0], $Doc.Range($b[1], $b[2])); "  added $($b[0]) $($b[1])-$($b[2])" }
        "  ShowHidden=$($Doc.Bookmarks.ShowHidden): Document.Bookmarks $($Doc.Bookmarks.Count), paragraph 2 Range.Bookmarks $($Doc.Paragraphs.Item(2).Range.Bookmarks.Count)"
        "  paragraph 2 (2-12) XML: [$(Get-Names $Doc.Paragraphs.Item(2).Range.WordOpenXML)]"
        "  whole story XML: [$(Get-Names (Get-Story $Doc.Range(4, 9)).WordOpenXML)]"
        foreach ($n in '_Ref1', '_Ref2', '_Ref3', '_GoBack') { $r = $Doc.Bookmarks.Item($n).Range; "  Item($n) with ShowHidden false: $($r.Start)-$($r.End)" }
    }
    Invoke-Case 'G9 whole story XML in a footnote and in a text box' {
        [void](New-Doc 'body one two')
        $note = $Doc.Footnotes.Add($Doc.Range(4, 4)); $note.Range.Text = "a`r  \[x\]  `rb"
        [void]$Doc.Footnotes.Add($Doc.Range(8, 8))
        $s = $note.Range.Start; $t = $note.Range.Duplicate; $t.SetRange($s + 9, $s + 13); [void]$Doc.Bookmarks.Add('_Ref5', $t)
        $t = $note.Range.Duplicate; $t.SetRange($s + 4, $s + 9)
        $w = Get-Story $t; "  footnote story $([int]$w.StoryType) $($w.Start)-$($w.End): [$(Get-Names $w.WordOpenXML)]"
        $box = $Doc.Shapes.AddTextbox(1, 10, 10, 300, 100).TextFrame.TextRange; $box.Text = "a`r  \[x\]  `rb"
        $s = $box.Start; $t = $box.Duplicate; $t.SetRange($s + 9, $s + 13); [void]$Doc.Bookmarks.Add('_Ref7', $t)
        $t = $box.Duplicate; $t.SetRange($s + 4, $s + 9)
        $w = Get-Story $t; "  text box story $([int]$w.StoryType) $($w.Start)-$($w.End): [$(Get-Names $w.WordOpenXML)]"
    }
    Invoke-Case 'G10 cost of the whole story XML: 3000 paragraphs, 300 equations, 300 hidden bookmarks' {
        [void](New-Doc)
        $Doc.Content.Text = (1..3000 | ForEach-Object { "Paragraph $_ with some ordinary words to make the line long enough for a page of text." }) -join "`r"
        for ($i = 1; $i -le 300; $i++) { $p = $Doc.Paragraphs.Item($i * 10).Range; $e = $p.End - 1; [void]$Doc.OMaths.Add($Doc.Range($e - 5, $e)); [void]$Doc.Bookmarks.Add("_Ref$i", $Doc.Paragraphs.Item($i * 10 - 1).Range) }
        $sw = [Diagnostics.Stopwatch]::StartNew(); $xml = (Get-Story $Doc.Paragraphs.Item(1500).Range).WordOpenXML; $names = Get-Names $xml; $sw.Stop()
        "  characters $($Doc.Content.End), XML $($xml.Length) characters, names $(($names -split ',').Count): $($sw.ElapsedMilliseconds) ms (from another process)"
    }
}
finally {
    Stop-Probe
    Remove-Item -Recurse -Force $Folder -ErrorAction SilentlyContinue
}
