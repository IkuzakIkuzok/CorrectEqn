# Word probe for task 20261230-display-spaces (issue #78): what the add-in's conversion, Paste LaTeX and editor insertion
# do with display LaTeX when white space is left in its paragraph outside the selection or around the caret.
# Each case prints the text, the equations (type 0 display, 1 inline) with their ranges, the paragraphs, the selection,
# the revisions, and the text after one Undo.
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this> -Bin <test automation build folder>
param([Parameter(Mandatory = $true)][string]$Bin)
. (Join-Path $PSScriptRoot 'WordProbe.ps1')

function Format-Text([string]$t) {
    -join ($t.ToCharArray() | ForEach-Object {
        $c = [int]$_
        if ($_ -eq "`r") { '<P>' } elseif ($_ -eq "`v") { '<BR>' } elseif ($_ -eq "`t") { '<TAB>' } elseif ($_ -eq "`a") { '<C>' }
        elseif ($c -eq 12) { '<FF>' } elseif ($c -gt 126 -or $c -lt 32) { '{U+' + $c.ToString('X4') + '}' } else { [string]$_ } })
}
function Show-State([string]$Title) {
    $maths = (@($Doc.OMaths) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ','
    $revisions = (@($Doc.Revisions) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)[$(Format-Text $_.Range.Text)]" }) -join ','
    "-- $Title"
    "  text=[$(Format-Text $Doc.Content.Text)] maths=[$maths] paras=$($Doc.Paragraphs.Count) sel=$($Word.Selection.Start)-$($Word.Selection.End) fields=$($Doc.Fields.Count) revisions=[$revisions]"
}
# Hidden bookmarks: each case converts with Bookmarks.ShowHidden false and then true (undoing in between), and prints
# the setting before and after each conversion. The listing shows hidden bookmarks too and puts the setting back.
function Show-AllBookmarks([string]$Title) {
    $before = $Doc.Bookmarks.ShowHidden
    try { $Doc.Bookmarks.ShowHidden = $true; $list = (@($Doc.Bookmarks) | ForEach-Object { "$($_.Name)@$($_.Range.Start)-$($_.Range.End)" }) -join ',' }
    finally { $Doc.Bookmarks.ShowHidden = $before }
    "  all bookmarks $($Title): [$list]"
}
function Invoke-BothSettings([scriptblock]$Select) {
    $initial = $Doc.Bookmarks.ShowHidden
    try {
        foreach ($show in $false, $true) {
            $Doc.Bookmarks.ShowHidden = $show
            & $Select
            $message = Invoke-Convert
            "  ShowHidden $show; $message; ShowHidden after: $($Doc.Bookmarks.ShowHidden)"
            Show-State 'after'
            Show-AllBookmarks 'after'
            # A refusal adds nothing to undo; a conversion (in any story) is undone before the next run.
            if ($message -eq 'msg: []') { [void]$Doc.Undo(1); Show-AllBookmarks 'after undo' }
        }
    }
    finally { $Doc.Bookmarks.ShowHidden = $initial }
}
function Show-Bookmarks([string]$Title) { "  bookmarks $($Title): [$((@($Doc.Bookmarks) | ForEach-Object { "$($_.Name)@$($_.Range.Start)-$($_.Range.End)" }) -join ',')]" }
function Select-Range([int]$Start, [int]$End) { $Doc.Range($Start, $End).Select() }
function Select-Text([string]$What, [int]$From = 0) {
    $at = $Doc.Content.Text.IndexOf($What, $From, [StringComparison]::Ordinal)
    if ($at -lt 0) { throw "not found: $What" }
    Select-Range $at ($at + $What.Length)
}
# Selects the text inside the paragraph that holds it, so that content control marks before it do not shift it.
function Select-InParagraph([string]$What) {
    foreach ($paragraph in @($Doc.Paragraphs)) {
        $at = $paragraph.Range.Text.IndexOf($What, [StringComparison]::Ordinal)
        if ($at -ge 0) { $start = $paragraph.Range.Start + $at; Select-Range $start ($start + $What.Length); return }
    }
    throw "not found: $What"
}
function Show-Selected { "selected [$(Format-Text $Word.Selection.Text)] $($Word.Selection.Start)-$($Word.Selection.End) covers=$(Get-Covers $Word.Selection.Range.Duplicate)" }
function Show-Accepted { $Doc.Revisions.AcceptAll(); "  accepted: [$(Format-Text $Doc.Content.Text)]"; [void]$Doc.Undo(1) }
function Show-Undo { "  undo: $($Doc.Undo(1))"; "  restored: [$(Format-Text $Doc.Content.Text)] revisions=$($Doc.Revisions.Count)" }
# $Act: Convert (default), Paste <text>, Editor <text>.
function Invoke-Selected([string]$Text, [string]$What, [int]$From = 0, [switch]$Track, [string]$Paste, [string]$Editor) {
    [void](New-Doc $Text)
    if ($Track) { $Doc.TrackRevisions = $true }
    Select-Text $What $From
    Show-Selected
    if ($Paste) { Invoke-Paste $Paste } elseif ($Editor) { Invoke-EditorInsert $Editor } else { Invoke-Convert }
    Show-State 'after'
    if ($Track) { Show-Accepted }
    Show-Undo
}
function Invoke-Caret([string]$Text, [int]$At, [switch]$Track) {
    [void](New-Doc $Text)
    if ($Track) { $Doc.TrackRevisions = $true }
    Select-Range $At $At
    "caret $At"
    Invoke-Convert
    Show-State 'after'
    if ($Track) { Show-Accepted }
    Show-Undo
}

# The editor's conditions read from the selection, as the editor does when it opens.
function New-Conditions {
    $covers = $Target.GetMethod('CoversWholeParagraphs', $BF).Invoke($null, [object[]]@($Word.Selection.Range.Duplicate))
    $Addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($BF + [Reflection.BindingFlags]'Instance')[0].Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
}

Start-Probe $Bin
try {
    $d = $Word.Documents.Add(); "ShowHidden at the start: $($d.Bookmarks.ShowHidden)"; $d.Close(0)
    $ideographic = [string][char]0x3000
    Invoke-Case 'A1 \[x\] selected, two spaces each side left' { Invoke-Selected "a`r  \[x\]  `rb" '\[x\]' }
    Invoke-Case 'A2 \[x\] selected, one trailing space left' { Invoke-Selected "a`r\[x\] `rb" '\[x\]' }
    Invoke-Case 'A3 \[x\] selected, leading tab and ideographic space left' { Invoke-Selected "a`r`t$ideographic\[x\]`rb" '\[x\]' }
    Invoke-Case 'A4 $$x$$ selected, spaces left' { Invoke-Selected "a`r  `$`$x`$`$  `rb" '$$x$$' }
    Invoke-Case 'A5 equation environment selected, spaces left (numbered)' { Invoke-Selected "a`r  \begin{equation}x\end{equation}  `rb" '\begin{equation}x\end{equation}' }
    Invoke-Case 'A6 undelimited x selected, spaces left' { Invoke-Selected "a`r  x  `rb" 'x' 2 }
    Invoke-Case 'A7 \[x\] selected with the paragraph mark, leading spaces left' { Invoke-Selected "a`r  \[x\]`rb" "\[x\]`r" }
    Invoke-Case 'A8 align over two paragraphs, spaces left at both ends' { Invoke-Selected "a`r  \begin{align}`rx\\`ry`r\end{align}  `rb" "\begin{align}`rx\\`ry`r\end{align}" }
    Invoke-Case 'A9 \[x\] alone, whole paragraph text selected (control)' { Invoke-Selected "a`r\[x\]`rb" '\[x\]' }
    Invoke-Case 'A10 \[x\] at the start of the document, spaces left' { Invoke-Selected "  \[x\]  `rb" '\[x\]' }
    Invoke-Case 'A11 \[x\] at the end of the document, spaces left' { Invoke-Selected "a`r  \[x\]  " '\[x\]' }
    Invoke-Case 'A12 equation environment alone, whole paragraph text selected (control)' { Invoke-Selected "a`r\begin{equation}x\end{equation}`rb" '\begin{equation}x\end{equation}' }
    # Content.Text with U+000C before a paragraph mark makes Word end the paragraph at the page break, and any
    # Revisions read then hangs Word (main too), so the page break is inserted as a user does, with InsertBreak.
    Invoke-Case 'F1 page break inserted after \[x\] (InsertBreak), \[x\] selected' {
        [void](New-Doc "a`r\[x\]`rb"); $Doc.Range(7, 7).InsertBreak(7)
        "  before: [$(Format-Text $Doc.Content.Text)] paras=$($Doc.Paragraphs.Count)"
        Select-Range 2 7
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        Show-Undo
    }
    Invoke-Case 'C1 caret inside \[x\], spaces around' { Invoke-Caret "a`r  \[x\]  `rb" 6 }
    Invoke-Case 'C2 caret inside \[x\], alone (control)' { Invoke-Caret "a`r\[x\]`rb" 4 }
    Invoke-Case 'T1 tracked, \[x\] selected, spaces left' { Invoke-Selected "a`r  \[x\]  `rb" '\[x\]' -Track }
    Invoke-Case 'T2 tracked, caret inside \[x\], spaces around' { Invoke-Caret "a`r  \[x\]  `rb" 6 -Track }
    Invoke-Case 'T3 tracked, \[x\] alone, whole paragraph text selected (control)' { Invoke-Selected "a`r\[x\]`rb" '\[x\]' -Track }
    Invoke-Case 'T4 tracked, \[x\] selected, tracked deletion " old" after it in the paragraph' {
        [void](New-Doc "a`r\[x\] old`rb"); $Doc.TrackRevisions = $true; $Doc.Range(7, 11).Delete() | Out-Null
        Select-Range 2 7
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        Show-Accepted
        Show-Undo
    }
    Invoke-Case 'P1 paste \[y\] over x, spaces left' { Invoke-Selected "a`r  x  `rb" 'x' 2 -Paste '\[y\]' }
    Invoke-Case 'E1 editor \[y\] over x, spaces left' { Invoke-Selected "a`r  x  `rb" 'x' 2 -Editor '\[y\]' }
    Invoke-Case 'E2 editor \[y\] over x, bookmark over the leading spaces' {
        [void](New-Doc "a`r  x  `rb"); [void]$Doc.Bookmarks.Add('lead', $Doc.Range(2, 4))
        Select-Range 4 5
        Show-Selected
        Invoke-EditorInsert '\[y\]'
        Show-State 'after'
        Show-Bookmarks 'after'
    }
    Invoke-Case 'P2 paste $y$ over x, spaces left (inline, control)' { Invoke-Selected "a`r  x  `rb" 'x' 2 -Paste '$y$' }
    Invoke-Case 'R1 paste \[y\] over an inline equation with spaces left in its paragraph' {
        [void](New-Doc "a`r  `$x`$  `rb"); Select-Text '$x$'; [void](Invoke-Convert)
        $Doc.OMaths.Item(1).Range.Select()
        Show-Selected
        Invoke-Paste '\[y\]'
        Show-State 'after'
        Show-Undo
    }
    Invoke-Case 'R2 editor opened on an inline equation with spaces left in its paragraph, replaced unedited' {
        [void](New-Doc "a`r  `$x`$  `rb"); Select-Text '$x$'; [void](Invoke-Convert)
        $equation = $Doc.OMaths.Item(1); $equation.Range.Select()
        $conditions = New-Conditions
        $arguments = [object[]]@($equation, $conditions, $null, $false)
        $refusal = $EditorCommand.GetMethod('ReadEquation', $BF).Invoke($null, $arguments)
        "  covers $($conditions.CoversWholeParagraphs), refusal [$refusal], text [$($arguments[2])]"
        $r = $Converter.GetMethod('InsertFromEditor', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $arguments[2], $true, $conditions))
        "  editor insert returned $r, msg: [$(Get-Messages)]"
        Show-State 'after'
    }
    Invoke-Case 'X1 table cell, \[x\] selected, spaces left' {
        [void](New-Doc ''); $t = $Doc.Tables.Add($Doc.Range(0, 0), 1, 2); $t.Cell(1, 1).Range.Text = ' \[x\] '
        Select-Range 1 6
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        Show-Undo
    }
    Invoke-Case 'X3 table cell, \[x\] alone selected (control)' {
        [void](New-Doc ''); $t = $Doc.Tables.Add($Doc.Range(0, 0), 1, 2); $t.Cell(1, 1).Range.Text = '\[x\]'
        Select-Range 0 5
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        Show-Undo
    }
    Invoke-Case 'X2 footnote, \[x\] selected, spaces left' {
        [void](New-Doc 'body'); $note = $Doc.Footnotes.Add($Doc.Range(4, 4)); $note.Range.Text = "a`r  \[x\]  `rb"
        $start = $note.Range.Start + 4
        $sel = $note.Range.Duplicate; $sel.SetRange($start, $start + 5); $sel.Select()
        "selected [$(Format-Text $Word.Selection.Text)] covers=$(Get-Covers $Word.Selection.Range.Duplicate)"
        Invoke-Convert
        $r = $Doc.Footnotes.Item(1).Range
        "  note=[$(Format-Text $r.Text)] maths=[$((@($r.OMaths) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ',')] sel=$($Word.Selection.Start)-$($Word.Selection.End) noteStart=$($r.Start)"
        "  undo: $($Doc.Undo(1))"; "  note restored: [$(Format-Text $Doc.Footnotes.Item(1).Range.Text)]"
    }
    Invoke-Case 'H2 hidden h after \[x\], whole paragraph text selected, hidden text not shown (control)' {
        [void](New-Doc "a`r\[x\] h`rb"); $Doc.Range(8, 9).Font.Hidden = $true
        $view = $Word.ActiveWindow.View; $shown = @($view.ShowHiddenText, $view.ShowAll)
        try {
            $view.ShowHiddenText = $false; $view.ShowAll = $false
            Select-Range 2 9
            Show-Selected
            Invoke-Convert
            Show-State 'after'
            $view.ShowHiddenText = $true
            "  with hidden text shown: [$(Format-Text $Doc.Content.Text)]"
            $view.ShowHiddenText = $false
            Show-Undo
        }
        finally { $view.ShowHiddenText = $shown[0]; $view.ShowAll = $shown[1] }
    }
    Invoke-Case 'H3 hidden h after \[x\], hidden text shown (refusal expected)' {
        [void](New-Doc "a`r\[x\] h`rb"); $Doc.Range(8, 9).Font.Hidden = $true
        $view = $Word.ActiveWindow.View; $shown = @($view.ShowHiddenText, $view.ShowAll)
        try {
            $view.ShowHiddenText = $true
            Select-Range 2 7
            Show-Selected
            Invoke-Convert
            Show-State 'after'
        }
        finally { $view.ShowHiddenText = $shown[0]; $view.ShowAll = $shown[1] }
    }
    Invoke-Case 'B1 bookmark over the trailing spaces, \[x\] selected' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('spaces', $Doc.Range(7, 9))
        Select-Range 2 7
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        "  bookmark exists: $($Doc.Bookmarks.Exists('spaces'))$(if ($Doc.Bookmarks.Exists('spaces')) { ' ' + $Doc.Bookmarks.Item('spaces').Range.Start + '-' + $Doc.Bookmarks.Item('spaces').Range.End })"
        Show-Undo
        "  bookmark after undo: $($Doc.Bookmarks.Exists('spaces'))$(if ($Doc.Bookmarks.Exists('spaces')) { ' ' + $Doc.Bookmarks.Item('spaces').Range.Start + '-' + $Doc.Bookmarks.Item('spaces').Range.End })"
    }
    Invoke-Case 'D1 bookmarks span (2-9), para (2-10), sel (3-5), end (9-9) in a¶\[x\]  ¶b, \[x\] selected' {
        [void](New-Doc "a`r\[x\]  `rb")
        foreach ($b in @(('span', 2, 9), ('para', 2, 10), ('sel', 3, 5), ('end', 9, 9))) { [void]$Doc.Bookmarks.Add($b[0], $Doc.Range($b[1], $b[2])) }
        Show-Bookmarks 'before'
        Select-Range 2 7
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        Show-Bookmarks 'after'
        Show-Undo
        Show-Bookmarks 'after undo'
    }
    Invoke-Case 'D2 bookmarks para (2-10), sel (3-5), end (9-9), edge-start (2-2) only' {
        [void](New-Doc "a`r  \[x\]  `rb")
        foreach ($b in @(('para', 2, 12), ('sel', 5, 7), ('end', 11, 11), ('start', 2, 2))) { [void]$Doc.Bookmarks.Add($b[0], $Doc.Range($b[1], $b[2])) }
        Show-Bookmarks 'before'
        Select-Range 4 9
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        Show-Bookmarks 'after'
        Show-Undo
    }
    Invoke-Case 'D3 bookmarks para, sel, end only (no point at the paragraph start)' {
        [void](New-Doc "a`r  \[x\]  `rb")
        foreach ($b in @(('para', 2, 12), ('sel', 5, 7), ('end', 11, 11))) { [void]$Doc.Bookmarks.Add($b[0], $Doc.Range($b[1], $b[2])) }
        Select-Range 4 9
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        Show-Bookmarks 'after'
        Show-Undo
        Show-Bookmarks 'after undo'
    }
    Invoke-Case 'D12 bookmark over the three paragraphs (0-13) and one over \[x\] only (4-9), \[x\] selected' {
        [void](New-Doc "a`r  \[x\]  `rb")
        foreach ($b in @(('all', 0, 13), ('latex', 4, 9))) { [void]$Doc.Bookmarks.Add($b[0], $Doc.Range($b[1], $b[2])) }
        Select-Range 4 9
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        Show-Bookmarks 'after'
        Show-Undo
        Show-Bookmarks 'after undo'
    }
    Invoke-Case 'D13 footnote, comment on the spaces after \[x\] in the footnote, and one on body text' {
        [void](New-Doc 'body'); $note = $Doc.Footnotes.Add($Doc.Range(4, 4)); $note.Range.Text = "a`r\[x\]  `rb"
        $start = $note.Range.Start + 2
        [void]$Doc.Comments.Add($Doc.Range(0, 2), 'body note')
        $spaces = $note.Range.Duplicate; $spaces.SetRange($start + 5, $start + 7); [void]$Doc.Comments.Add($spaces, 'note')
        $sel = $Doc.Footnotes.Item(1).Range.Duplicate; $sel.SetRange($start, $start + 5); $sel.Select()
        "selected [$(Format-Text $Word.Selection.Text)] covers=$(Get-Covers $Word.Selection.Range.Duplicate)"
        Invoke-Convert
        "  note=[$(Format-Text $Doc.Footnotes.Item(1).Range.Text)] comments=$($Doc.Comments.Count)"
    }
    Invoke-Case 'D14 footnote, comment on body text only, \[x\] selected in the footnote' {
        [void](New-Doc 'body'); $note = $Doc.Footnotes.Add($Doc.Range(4, 4)); $note.Range.Text = "a`r\[x\]  `rb"
        $start = $note.Range.Start + 2
        [void]$Doc.Comments.Add($Doc.Range(0, 2), 'body note')
        $sel = $Doc.Footnotes.Item(1).Range.Duplicate; $sel.SetRange($start, $start + 5); $sel.Select()
        "selected [$(Format-Text $Word.Selection.Text)] covers=$(Get-Covers $Word.Selection.Range.Duplicate)"
        Invoke-Convert
        $r = $Doc.Footnotes.Item(1).Range
        "  note=[$(Format-Text $r.Text)] maths=[$((@($r.OMaths) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ',')] comments=$($Doc.Comments.Count)"
    }
    Invoke-Case 'D15 bookmark para (2-10) alone, \[x\] selected (2-7)' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('para', $Doc.Range(2, 10))
        Select-Range 2 7
        Invoke-Convert
        Show-State 'after'
        Show-Bookmarks 'after'
    }
    Invoke-Case 'D16 point bookmark at 9-9 in a¶  \[x\]¶b, \[x\] selected (4-9)' {
        [void](New-Doc "a`r  \[x\]`rb"); [void]$Doc.Bookmarks.Add('end', $Doc.Range(9, 9))
        Select-Range 4 9
        Invoke-Convert
        Show-State 'after'
        Show-Bookmarks 'after'
    }
    Invoke-Case 'D17 rich text content control around the paragraph text a¶\[x\]  ¶b, \[x\] selected' {
        [void](New-Doc "a`r\[x\]  `rb"); $cc = $Doc.ContentControls.Add(0, $Doc.Range(2, 9))
        "  control $($cc.Range.Start)-$($cc.Range.End) text=[$(Format-Text $Doc.Content.Text)]"
        $sel = $cc.Range.Duplicate; $sel.SetRange($cc.Range.Start, $cc.Range.Start + 5); $sel.Select()
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        "  controls $($Doc.ContentControls.Count)"
    }
    Invoke-Case 'D18 hidden bookmark _Ref1 over the two spaces after \[x\] (7-9) in a¶\[x\]  ¶b' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('_Ref1', $Doc.Range(7, 9))
        Invoke-BothSettings { Select-Range 2 7 }
    }
    Invoke-Case 'D19 _GoBack at the end of the paragraph text (9-9) in a¶\[x\]  ¶b' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('_GoBack', $Doc.Range(9, 9))
        Invoke-BothSettings { Select-Range 2 7 }
    }
    Invoke-Case 'D20 hidden _Ref2 from the first paragraph into the spaces (1-8)' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('_Ref2', $Doc.Range(1, 8))
        Invoke-BothSettings { Select-Range 2 7 }
    }
    Invoke-Case 'D21 hidden _Ref3 from the spaces into the last paragraph (8-11)' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('_Ref3', $Doc.Range(8, 11))
        Invoke-BothSettings { Select-Range 2 7 }
    }
    Invoke-Case 'D22 hidden _Ref4 over the three paragraphs (0-11), both ends outside the extended range' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('_Ref4', $Doc.Range(0, 11))
        Invoke-BothSettings { Select-Range 2 7 }
    }
    Invoke-Case 'D23 footnote a¶\[x\]  ¶b with hidden _Ref5 over its two spaces' {
        [void](New-Doc 'body text'); $note = $Doc.Footnotes.Add($Doc.Range(4, 4)); $note.Range.Text = "a`r\[x\]  `rb"
        $s = $note.Range.Start; $t = $note.Range.Duplicate; $t.SetRange($s + 7, $s + 9); [void]$Doc.Bookmarks.Add('_Ref5', $t)
        Invoke-BothSettings { $r = $note.Range.Duplicate; $r.SetRange($s + 2, $s + 7); $r.Select() }
        "  footnote text [$(Format-Text $note.Range.Text)]"
    }
    Invoke-Case 'D24 rich text content control over paragraphs 1-2 (Range 0-9 of a¶\[x\]  ¶b), \[x\] selected' {
        [void](New-Doc "a`r\[x\]  `rb"); $cc = $Doc.ContentControls.Add(0, $Doc.Range(0, 9))
        "  control $($cc.Range.Start)-$($cc.Range.End) text=[$(Format-Text $Doc.Content.Text)]"
        Select-InParagraph '\[x\]'
        Show-Selected
        "  paragraph ContentControls $($Word.Selection.Paragraphs.Item(1).Range.ContentControls.Count)"
        Invoke-Convert
        Show-State 'after'
        "  controls $($Doc.ContentControls.Count)$(if ($Doc.ContentControls.Count) { " at $($Doc.ContentControls.Item(1).Range.Start)-$($Doc.ContentControls.Item(1).Range.End)" })"
    }
    Invoke-Case 'D25 rich text content control over paragraphs 2-3 (Range 2-11), \[x\] selected' {
        [void](New-Doc "a`r\[x\]  `rb"); $cc = $Doc.ContentControls.Add(0, $Doc.Range(2, 11))
        "  control $($cc.Range.Start)-$($cc.Range.End) text=[$(Format-Text $Doc.Content.Text)]"
        Select-Range $cc.Range.Start ($cc.Range.Start + 5)
        Show-Selected
        "  paragraph ContentControls $($Word.Selection.Paragraphs.Item(1).Range.ContentControls.Count)"
        Invoke-Convert
        Show-State 'after'
        "  controls $($Doc.ContentControls.Count)$(if ($Doc.ContentControls.Count) { " at $($Doc.ContentControls.Item(1).Range.Start)-$($Doc.ContentControls.Item(1).Range.End)" })"
    }
    Invoke-Case 'D26 bookmark gone over c in b c, c deleted with Track Changes (then off), \[x\] selected in a¶\[x\]  ¶b c' {
        [void](New-Doc "a`r\[x\]  `rb c"); [void]$Doc.Bookmarks.Add('gone', $Doc.Range(12, 13))
        $Doc.TrackRevisions = $true; $Doc.Range(12, 13).Delete(); $Doc.TrackRevisions = $false
        Show-AllBookmarks 'before'
        Select-Range 2 7
        Invoke-Convert
        Show-State 'after'
        Show-AllBookmarks 'after'
    }
    Invoke-Case 'D27 hidden _Ref9 over c in b c, c deleted with Track Changes (then off), \[x\] selected' {
        [void](New-Doc "a`r\[x\]  `rb c"); [void]$Doc.Bookmarks.Add('_Ref9', $Doc.Range(12, 13))
        $Doc.TrackRevisions = $true; $Doc.Range(12, 13).Delete(); $Doc.TrackRevisions = $false
        Show-AllBookmarks 'before'
        Select-Range 2 7
        Invoke-Convert
        Show-State 'after'
        Show-AllBookmarks 'after'
    }
    Invoke-Case 'D28 bookmark gone over the two spaces, the spaces deleted with Track Changes (then off), \[x\] selected' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('gone', $Doc.Range(7, 9))
        $Doc.TrackRevisions = $true; $Doc.Range(7, 9).Delete(); $Doc.TrackRevisions = $false
        Show-AllBookmarks 'before'
        Select-Range 2 7
        Invoke-Convert
        Show-State 'after'
        Show-AllBookmarks 'after'
    }
    Invoke-Case 'D4 point bookmark at the selection end (7-7), \[x\] selected' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('edge', $Doc.Range(7, 7))
        Select-Range 2 7
        Invoke-Convert
        Show-State 'after'
        Show-Bookmarks 'after'
    }
    Invoke-Case 'D5 comment on the spaces after \[x\]' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Comments.Add($Doc.Range(7, 9), 'note')
        $scope = $Doc.Comments.Item(1).Scope; "  scope $($scope.Start)-$($scope.End)"
        Select-Range 2 7
        Invoke-Convert
        Show-State 'after'
        "  comments $($Doc.Comments.Count)"
    }
    Invoke-Case 'D6 SET field (no visible result) in the spaces after \[x\]' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Fields.Add($Doc.Range(8, 8), -1, 'SET v 1', $false)
        Select-Range 2 7
        Show-Selected
        Invoke-Convert
        Show-State 'after'
    }
    Invoke-Case 'D7 tracked deletion " old" after \[x\], Track Changes off at conversion' {
        [void](New-Doc "a`r\[x\] old`rb"); $Doc.TrackRevisions = $true; [void]$Doc.Range(7, 11).Delete(); $Doc.TrackRevisions = $false
        Select-Range 2 7
        Show-Selected
        Invoke-Convert
        Show-State 'after'
    }
    Invoke-Case 'D8 content control holding two spaces after \[x\]' {
        [void](New-Doc "a`r\[x\]`rb"); $cc = $Doc.ContentControls.Add(1, $Doc.Range(7, 7)); $cc.Range.Text = '  '
        "  control $($cc.Range.Start)-$($cc.Range.End) text=[$(Format-Text $Doc.Content.Text)]"
        Select-Range 2 7
        Show-Selected
        Invoke-Convert
        Show-State 'after'
        "  controls $($Doc.ContentControls.Count)"
    }
    Invoke-Case 'D9 tracked, spaces typed (tracked insertion) after \[x\]' {
        [void](New-Doc "a`r\[x\]`rb"); $Doc.TrackRevisions = $true; $Doc.Range(7, 7).InsertAfter('  ')
        Select-Range 2 7
        Show-Selected
        Invoke-Convert
        Show-State 'after'
    }
    Invoke-Case 'D10 paste \[y\] at the caret in a paragraph of two spaces (control)' {
        [void](New-Doc "a`r  `rb"); Select-Range 3 3
        Invoke-Paste '\[y\]'
        Show-State 'after'
        Show-Undo
    }
    Invoke-Case 'D11 paste \[y\] at the caret in a paragraph of a space, hidden h and a space, hidden text not shown' {
        [void](New-Doc "a`r h `rb"); $Doc.Range(3, 4).Font.Hidden = $true
        $view = $Word.ActiveWindow.View; $shown = @($view.ShowHiddenText, $view.ShowAll)
        try {
            $view.ShowHiddenText = $false; $view.ShowAll = $false
            Select-Range 2 2
            "  covers $(Get-Covers $Word.Selection.Range.Duplicate)"
            Invoke-Paste '\[y\]'
            Show-State 'after'
        }
        finally { $view.ShowHiddenText = $shown[0]; $view.ShowAll = $shown[1] }
    }
    Invoke-Case 'H1 hidden h in the spaces after \[x\], hidden text not shown' {
        [void](New-Doc "a`r\[x\] h `rb"); $Doc.Range(8, 9).Font.Hidden = $true
        $view = $Word.ActiveWindow.View; $shown = @($view.ShowHiddenText, $view.ShowAll)
        try {
            $view.ShowHiddenText = $false; $view.ShowAll = $false
            Select-Range 2 7
            Show-Selected
            Invoke-Convert
            Show-State 'after'
            $view.ShowHiddenText = $true
            "  with hidden text shown: [$(Format-Text $Doc.Content.Text)]"
            $view.ShowHiddenText = $false
            Show-Undo
        }
        finally { $view.ShowHiddenText = $shown[0]; $view.ShowAll = $shown[1] }
    }
}
finally {
    try { $d = $Word.Documents.Add(); "ShowHidden at the end: $($d.Bookmarks.ShowHidden)"; $d.Close(0) } catch { }
    Stop-Probe
}
