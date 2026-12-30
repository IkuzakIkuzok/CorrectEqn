<#
.SYNOPSIS
Checks that white space selected around LaTeX survives conversion, and that a display equation takes the plain white space left in its paragraph and refuses anything else there, in hidden Word (T1-T78).

.DESCRIPTION
Checks text, equations, the selection and Undo, including tracked changes and hidden text.
Close Word first and use a test automation build. The harness answers message boxes automatically.
Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-SelectedSpace.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-SelectedSpace.ps1 -Case T1,T2
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) {
        $script:failures += "$what expected [$(Format-StoryText $expected)], got [$(Format-StoryText $actual)]"
    }
}

function Test-Conversion($range, [string]$message = '') {
    $messages = @(Invoke-Conversion $range)
    Test-Equal $messages.Count ([int][bool]$message) 'message count'
    Test-Equal ($messages -join ' | ') $message 'conversion messages'
}

function Test-Selection([string]$expected) {
    $selected = $script:HarnessWord.Selection
    Test-Equal "$($selected.Start)-$($selected.End)" $expected 'selection'
}

function Test-Revisions([string]$expected, [string]$accepted) {
    $items = foreach ($revision in $doc.Revisions) {
        $part = $revision.Range
        "$([int]$revision.Type)@$($part.Start)-$($part.End)[$($part.Text)]"
    }
    Test-Equal ($items -join ',') $expected 'revisions'
    $doc.Revisions.AcceptAll()
    Test-Equal $doc.Content.Text $accepted 'text after accepting revisions'
    $null = $doc.Undo(1)
}

function Test-Result($range, [string]$text, [string]$equation, [string]$selection,
    [int]$paragraphs, [scriptblock]$check, [string]$revisions, [string]$accepted, [int]$undoRevisions) {
    $before = $doc.Content.Text
    Test-Conversion $range
    Test-Equal $doc.Content.Text $text 'text'
    if ($paragraphs) { Test-Equal $doc.Paragraphs.Count $paragraphs 'paragraphs' }
    if ($equation) {
        Test-Equal $doc.OMaths.Count 1 'equations'
        if ($doc.OMaths.Count -eq 1) {
            $math = $doc.OMaths.Item(1)
            Test-Equal "$([int]$math.Type)@$($math.Range.Start)-$($math.Range.End)" $equation 'equation'
        }
    }
    else { Test-Equal $doc.OMaths.Count 0 'equations' }
    Test-Selection $selection
    if ($check) { & $check }
    if ($revisions) { Test-Revisions $revisions $accepted }
    $null = $doc.Undo(1)
    Test-Equal $doc.Content.Text $before 'text after one Undo'
    if ($revisions) { Test-Equal $doc.Revisions.Count $undoRevisions 'revisions after one Undo' }
}

function Test-Refusal($range, [string]$message) {
    $before = $doc.Content.Text
    $selection = "$($range.Start)-$($range.End)"
    Test-Conversion $range $message
    Test-Equal $doc.Content.Text $before 'unchanged text'
    Test-Equal $doc.OMaths.Count 0 'equations'
    Test-Selection $selection
}

function Test-Hidden([int]$position, [int]$end, [string]$text, [string]$equation, [string]$selection, [string]$shownText) {
    $view = $script:HarnessWord.ActiveWindow.View
    $showHidden = $view.ShowHiddenText
    $showAll = $view.ShowAll
    try {
        $view.ShowHiddenText = $false
        $view.ShowAll = $false
        $hidden = $doc.Range($position, $position + 1)
        $hidden.Font.Hidden = $true
        Test-Equal ([string]$hidden.Text) '' 'hidden character before conversion'
        Test-Result $doc.Range(4, $end) $text $equation $selection -Check {
            $view.ShowHiddenText = $true
            try { Test-Equal $doc.Content.Text $shownText 'text with hidden characters shown' }
            finally { $view.ShowHiddenText = $false }
        }
    }
    finally {
        $view.ShowHiddenText = $showHidden
        $view.ShowAll = $showAll
    }
}

function Test-EquationRange($maths, [string]$expected) {
    Test-Equal $maths.Count 1 'equations'
    if ($maths.Count -eq 1) {
        $math = $maths.Item(1)
        Test-Equal "$([int]$math.Type)@$($math.Range.Start)-$($math.Range.End)" $expected 'equation'
    }
}

function Test-PasteResult($range, [string]$source, [string]$text, [string]$equation, [string]$selection) {
    $before = $doc.Content.Text
    $messages = @(Invoke-Paste $range $source)
    Test-Equal $script:HarnessPasteResult $true 'paste result'
    Test-Equal $messages.Count 0 'paste message count'
    Test-Equal $doc.Content.Text $text 'text'
    Test-Equal $doc.Paragraphs.Count 3 'paragraphs'
    Test-EquationRange $doc.OMaths $equation
    Test-Selection $selection
    $null = $doc.Undo(1)
    Test-Equal $doc.Content.Text $before 'text after one Undo'
}

function Test-FootnoteDisplay([string]$source, [int]$offset, [switch]$bodyComment) {
    $doc.Content.Text = 'body'
    $note = $doc.Footnotes.Add($doc.Range(4, 4))
    $note.Range.Text = $source
    $start = $note.Range.Start
    if ($bodyComment) { $null = $doc.Comments.Add($doc.Range(0, 2), 'body note') }
    $range = $doc.Footnotes.Item(1).Range.Duplicate
    $range.SetRange($start + $offset, $start + $offset + 5)
    $before = $doc.Footnotes.Item(1).Range.Text
    Test-Conversion $range
    $result = $doc.Footnotes.Item(1).Range
    Test-Equal $result.Text "a`r$x`rb" 'footnote text'
    Test-EquationRange $result.OMaths "0@$($start + 2)-$($start + 4)"
    Test-Selection "$($start + 5)-$($start + 5)"
    if ($bodyComment) { Test-Equal $doc.Comments.Count 1 'comments' }
    $null = $doc.Undo(1)
    Test-Equal $doc.Footnotes.Item(1).Range.Text $before 'footnote text after one Undo'
}

function Test-HiddenRefusal([int]$position, [string]$visible, [scriptblock]$operation) {
    $view = $script:HarnessWord.ActiveWindow.View
    $showHidden = $view.ShowHiddenText
    $showAll = $view.ShowAll
    try {
        $view.ShowHiddenText = $false
        $view.ShowAll = $false
        $shown = $doc.Content.Text
        $doc.Range($position, $position + 1).Font.Hidden = $true
        & $operation
        Test-Equal $doc.Content.Text $visible 'visible text'
        $view.ShowHiddenText = $true
        try { Test-Equal $doc.Content.Text $shown 'text with hidden characters shown' }
        finally { $view.ShowHiddenText = $false }
    }
    finally {
        $view.ShowHiddenText = $showHidden
        $view.ShowAll = $showAll
    }
}

function Test-SingleRevision([string]$expected) {
    Test-Equal $doc.Revisions.Count 1 'revisions'
    if ($doc.Revisions.Count -eq 1) {
        $revision = $doc.Revisions.Item(1)
        $part = $revision.Range
        Test-Equal "$([int]$revision.Type)@$($part.Start)-$($part.End)[$($part.Text)]" $expected 'revision'
    }
}

function Test-Bookmark([string]$bookmark, [int]$start, [int]$end) {
    Test-Equal $doc.Bookmarks.Exists($bookmark) $true "$bookmark exists"
    $part = $doc.Bookmarks.Item($bookmark).Range
    Test-Equal "$($part.Start)-$($part.End)" "$start-$end" "$bookmark range"
}

function Test-BookmarkRefusal($range, $bookmarks) {
    foreach ($item in $bookmarks) {
        $null = $doc.Bookmarks.Add($item[0], $doc.Range($item[1], $item[2]))
    }
    Test-Refusal $range $wholeParagraph
    Test-Equal $doc.Bookmarks.Count $bookmarks.Count 'bookmarks'
    foreach ($item in $bookmarks) { Test-Bookmark $item[0] $item[1] $item[2] }
}

function Test-BothBookmarkSettings([scriptblock]$operation) {
    $initial = $doc.Bookmarks.ShowHidden
    try {
        foreach ($show in $false, $true) {
            $doc.Bookmarks.ShowHidden = $show
            & $operation
            Test-Equal $doc.Bookmarks.ShowHidden $show 'ShowHidden'
        }
    }
    finally { $doc.Bookmarks.ShowHidden = $initial }
}

function Test-HiddenBookmark([string]$bookmark, [int]$start, [int]$end, [scriptblock]$converted) {
    $doc.Content.Text = "a`r\[x\]  `rb"
    $null = $doc.Bookmarks.Add($bookmark, $doc.Range($start, $end))
    Test-BothBookmarkSettings {
        if ($converted) {
            Test-Result $doc.Range(2, 7) $display '0@2-4' '5-5' -Paragraphs 3 -Check {
                Test-Equal $doc.Bookmarks.ShowHidden $show 'ShowHidden before Undo'
                & $converted
            }
        }
        else { Test-Refusal $doc.Range(2, 7) $wholeParagraph }
        Test-Bookmark $bookmark $start $end
    }
}

function Test-ControlRefusal($range, [string]$expected) {
    Test-Refusal $range $wholeParagraph
    Test-Equal $doc.ContentControls.Count 1 'content controls'
    $part = $doc.ContentControls.Item(1).Range
    Test-Equal "$($part.Start)-$($part.End)" $expected 'content control range'
    Test-Equal $doc.Content.Text "a`r\[x\]  `rb`r" 'text'
}

function Test-DeletedBookmark([string]$bookmark) {
    $doc.Content.Text = "a`r\[x\]  `rb c"
    $null = $doc.Bookmarks.Add($bookmark, $doc.Range(12, 13))
    $doc.TrackRevisions = $true
    $null = $doc.Range(12, 13).Delete()
    $doc.TrackRevisions = $false
    Test-Result $doc.Range(2, 7) "a`r$x`rb c`r" '0@2-4' '5-5' -Paragraphs 3 -Check {
        Test-SingleRevision '2@7-8[c]'
        Test-Bookmark $bookmark 7 8
    }
}

$latex = '$x$'
$x = [char]::ConvertFromUtf32(0x1D465)
$ideographic = [char]0x3000
$nbsp = [char]0x00A0
$inline = "see $x here`r"
$tracked = "see $x$latex here`r"
$changes = "1@4-6[$x],2@6-9[$latex]"
$y = [char]::ConvertFromUtf32(0x1D466)
$display = "a`r$x`rb`r"
$wholeParagraph = 'CorrectEqn: Select the whole paragraph to convert a display equation.'
$cases = [ordered]@{
    T1 = {
        $doc.Content.Text = 'see $x$ here'
        Test-Result $doc.Range(4, 8) $inline '1@4-6' '6-6'
    }
    T2 = {
        $doc.Content.Text = 'see $x$ here'
        Test-Result $doc.Range(3, 7) $inline '1@4-6' '6-6'
    }
    T3 = {
        $doc.Content.Text = 'see $x$ here'
        Test-Result $doc.Range(3, 8) $inline '1@4-6' '6-6'
    }
    T4 = {
        $doc.Content.Text = 'see  $x$  here'
        Test-Result $doc.Range(3, 10) "see  $x  here`r" '1@5-7' '7-7'
    }
    T5 = {
        $doc.Content.Text = "see`t$latex`there"
        Test-Result $doc.Range(3, 8) "see`t$x`there`r" '1@4-6' '6-6'
    }
    T6 = {
        $doc.Content.Text = "see$ideographic$latex$($ideographic)here"
        Test-Result $doc.Range(3, 8) "see$ideographic$x$($ideographic)here`r" '1@4-6' '6-6'
    }
    T7 = {
        $doc.Content.Text = "see$nbsp$latex$($nbsp)here"
        Test-Result $doc.Range(3, 8) "see$nbsp$x$($nbsp)here`r" '1@4-6' '6-6'
    }
    T8 = {
        $doc.Content.Text = "see $latex`vhere"
        Test-Result $doc.Range(4, 8) "see $x`vhere`r" '1@4-6' '6-6'
    }
    T9 = {
        $doc.Content.Text = "see $latex`rnext"
        Test-Result $doc.Range(4, 8) "see $x`rnext`r" '1@4-6' '6-6' -Paragraphs 2
    }
    T10 = {
        $doc.Content.Text = "first`r$latex next"
        Test-Result $doc.Range(5, 9) "first`r$x next`r" '1@6-8' '8-8' -Paragraphs 2
    }
    T11 = {
        $doc.Content.Text = 'see x here'
        Test-Result $doc.Range(4, 6) $inline '1@4-6' '6-6'
    }
    T12 = {
        $doc.Content.Text = "a`r$latex `rb"
        Test-Result $doc.Range(2, 6) "a`r$x `rb`r" '1@2-4' '4-4' -Paragraphs 3
    }
    T13 = {
        $doc.Content.Text = "a`r$latex `rb"
        Test-Result $doc.Range(2, 7) "a`r$x `rb`r" '1@2-4' '4-4' -Paragraphs 3
    }
    T14 = {
        $doc.Content.Text = 'see \TeX here'
        Test-Result $doc.Range(4, 9) "see TEX here`r" '' '7-7'
    }
    T15 = {
        $doc.Content.Text = "\begin{equation}\label{a}x\end{equation}`rsee \ref{a} here"
        Test-Conversion $doc.Paragraphs.Item(1).Range
        $at = $doc.Paragraphs.Item(2).Range.Start + 4
        Test-Conversion $doc.Range($at, $at + 8)
        Test-Equal ($doc.Content.Text.EndsWith("`rsee 1 here`r", [StringComparison]::Ordinal)) $true 'reference suffix'
        Test-Equal $doc.OMaths.Count 1 'equations'
        Test-Equal ([int]$doc.OMaths.Item(1).Type) 0 'equation type'
        Test-Selection '73-73'
        $null = $doc.Undo(1)
        Test-Equal ($doc.Content.Text.EndsWith("`rsee \ref{a} here`r", [StringComparison]::Ordinal)) $true 'restored suffix'
    }
    T16 = {
        $doc.Content.Text = 'see $x$ here'
        $doc.TrackRevisions = $true
        Test-Result $doc.Range(4, 8) $tracked '1@4-6' '6-6' -Revisions $changes -Accepted $inline -UndoRevisions 0
    }
    T17 = {
        $doc.Content.Text = 'see $x$ zhere'
        $doc.TrackRevisions = $true
        $null = $doc.Range(8, 9).Delete()
        Test-Result $doc.Range(4, 9) "see $x$latex zhere`r" '1@4-6' '6-6' `
            -Revisions "$changes,2@10-11[z]" -Accepted $inline -UndoRevisions 1
    }
    T18 = {
        $doc.Content.Text = 'see $x$here'
        $doc.TrackRevisions = $true
        $doc.Range(7, 7).InsertAfter(' ')
        Test-Result $doc.Range(4, 8) $tracked '1@4-6' '6-6' `
            -Revisions "$changes,1@9-10[ ]" -Accepted $inline -UndoRevisions 1
    }
    T19 = {
        $table = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        $table.Cell(1, 1).Range.Text = ' $x$ '
        Test-Result $table.Cell(1, 1).Range " $x `r`a`r`a`r`a`r" '1@1-3' '3-3'
    }
    T20 = {
        $doc.Content.Text = 'body'
        $note = $doc.Footnotes.Add($doc.Range(4, 4))
        $note.Range.Text = 'see $x$ here'
        $range = $note.Range.Duplicate
        $range.SetRange($note.Range.Start + 4, $note.Range.Start + 8)
        $before = $note.Range.Text
        Test-Conversion $range
        Test-Equal $note.Range.Text "see $x here" 'footnote text'
        Test-Equal $note.Range.OMaths.Count 1 'footnote equations'
        Test-Selection '8-8'
        $null = $doc.Undo(1)
        Test-Equal $doc.Footnotes.Item(1).Range.Text $before 'footnote text after one Undo'
    }
    T21 = {
        $doc.Content.Text = 'see $x^^$ here'
        Test-Refusal $doc.Range(4, 10) "CorrectEqn: Missing argument: ^ / x^$([char]0x27E8)here$([char]0x27E9)^"
    }
    T22 = {
        $doc.Content.Text = "a`r  \[x\]  `rb"
        Test-Result $doc.Range(2, 12) "a`r$x`rb`r" '0@2-4' '5-5'
    }
    T23 = {
        $doc.Content.Text = "a`r\[x\] `rb"
        Test-Result $doc.Range(2, 8) "a`r$x`rb`r" '0@2-4' '5-5'
    }
    T24 = {
        $doc.Content.Text = "a`rx `rb"
        Test-Result $doc.Range(2, 4) "a`r$x`rb`r" '0@2-4' '5-5'
    }
    T25 = {
        $doc.Content.Text = 'see $x$z here'
        $doc.TrackRevisions = $true
        $null = $doc.Range(7, 8).Delete()
        Test-Result $doc.Range(4, 9) "see $x$($latex)z here`r" '1@4-6' '6-6' `
            -Revisions "1@4-6[$x],2@6-10[$($latex)z]" -Accepted $inline -UndoRevisions 1
    }
    T26 = {
        $doc.Content.Text = 'see z$x$ here'
        $doc.TrackRevisions = $true
        $null = $doc.Range(4, 5).Delete()
        Test-Result $doc.Range(4, 8) "see z$x$latex here`r" '1@5-7' '7-7' `
            -Revisions "2@4-5[z],1@5-7[$x],2@7-10[$latex]" -Accepted $inline -UndoRevisions 1
    }
    T27 = {
        $doc.Content.Text = 'see $x$ here'
        $doc.Range(7, 8).Font.Bold = $true
        Test-Result $doc.Range(4, 8) $inline '1@4-6' '6-6' -Check {
            $space = $doc.Range(6, 7)
            Test-Equal $space.Text ' ' 'trailing space'
            Test-Equal ([int]$space.Font.Bold) (-1) 'bold trailing space'
        }
    }
    T28 = {
        $doc.Content.Text = 'see \ref{zz} here'
        Test-Refusal $doc.Range(4, 13) 'CorrectEqn: Label not found: zz'
    }
    T29 = {
        $doc.Content.Text = "first`r$latex next"
        $doc.TrackRevisions = $true
        Test-Result $doc.Range(5, 9) "first`r$x$latex next`r" '1@6-8' '8-8' -Paragraphs 2 `
            -Revisions "1@6-8[$x],2@8-11[$latex]" -Accepted "first`r$x next`r" -UndoRevisions 0
    }
    T30 = {
        $doc.Content.Text = 'see  h $x$ here'
        Test-Hidden 5 10 "see   $x here`r" '1@7-9' '9-9' "see  h $x here`r"
    }
    T31 = {
        $doc.Content.Text = 'see $x$ h here'
        Test-Hidden 8 10 "see $x  here`r" '1@4-6' '6-6' "see $x h here`r"
    }
    T32 = {
        $doc.Content.Text = 'see h$x$ here'
        Test-Hidden 4 8 $inline '1@5-7' '7-7' "see h$x here`r"
    }
    T33 = {
        $doc.Content.Text = "a`r  \[x\]  `rb"
        Test-Result $doc.Range(4, 9) $display '0@2-4' '5-5' -Paragraphs 3
    }
    T34 = {
        $doc.Content.Text = "a`r`t$ideographic\[x\]`rb"
        Test-Result $doc.Range(4, 9) $display '0@2-4' '5-5' -Paragraphs 3
    }
    T35 = {
        $doc.Content.Text = "a`r\[x\] `rb"
        Test-Result $doc.Range(2, 7) $display '0@2-4' '5-5' -Paragraphs 3
    }
    T36 = {
        $doc.Content.Text = "a`r  " + '$$x$$' + "  `rb"
        Test-Result $doc.Range(4, 9) $display '0@2-4' '5-5' -Paragraphs 3
    }
    T37 = {
        $doc.Content.Text = "a`r  x  `rb"
        Test-Result $doc.Range(4, 5) $display '0@2-4' '5-5' -Paragraphs 3
    }
    T38 = {
        $doc.Content.Text = "a`r  \[x\]`rb"
        Test-Result $doc.Range(4, 10) $display '0@2-4' '5-5' -Paragraphs 3
    }
    T39 = {
        $doc.Content.Text = "a`r  \begin{equation}x\end{equation}  `rb"
        Test-Result $doc.Range(4, 35) "a`r`r$x#(1)`r`rb`r" '0@2-37' '38-38' -Paragraphs 3 -Check {
            Test-Equal $doc.Fields.Count 1 'fields'
        }
    }
    T40 = {
        $doc.Content.Text = "a`r  \begin{align}`rx\\`ry`r\end{align}  `rb"
        Test-Result $doc.Range(4, 35) "a`r`r$x#(1)`r$y#(2)`r`rb`r" '0@2-71' '72-72' -Paragraphs 3 -Check {
            Test-Equal $doc.Fields.Count 2 'fields'
        }
    }
    T41 = {
        $doc.Content.Text = "  \[x\]  `rb"
        Test-Result $doc.Range(2, 7) "$x`rb`r" '0@0-2' '3-3' -Paragraphs 2
    }
    T42 = {
        $doc.Content.Text = "a`r  \[x\]  "
        Test-Result $doc.Range(4, 9) "a`r$x`r`r" '0@2-4' '5-5' -Paragraphs 3
    }
    T43 = {
        $doc.Content.Text = "a`r  \[x\]  `rb"
        Test-Result $doc.Range(6, 6) $display '0@2-4' '5-5' -Paragraphs 3
    }
    T44 = {
        $doc.Content.Text = "a`r  \[x\]  `rb"
        $doc.TrackRevisions = $true
        Test-Result $doc.Range(4, 9) "a`r$x`r  \[x\]  `rb`r" '0@2-4' '15-15' -Paragraphs 4 `
            -Revisions "1@2-5[$x`r],2@5-15[  \[x\]  `r]" -Accepted $display -UndoRevisions 0
    }
    T45 = {
        $doc.Content.Text = "a`r\[x\] old`rb"
        $doc.TrackRevisions = $true
        $null = $doc.Range(7, 11).Delete()
        Test-Refusal $doc.Range(2, 7) $wholeParagraph
        Test-Equal $doc.Content.Text "a`r\[x\] old`rb`r" 'text'
        Test-SingleRevision '2@7-11[ old]'
    }
    T46 = {
        $table = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        $table.Cell(1, 1).Range.Text = ' \[x\] '
        Test-Result $doc.Range(1, 6) "$x`r`r`a`r`a`r`a`r" '0@0-2' '3-3' -Paragraphs 5
    }
    T47 = {
        Test-FootnoteDisplay "a`r  \[x\]  `rb" 4
    }
    T48 = {
        $doc.Content.Text = "a`r\[x\] h `rb"
        Test-HiddenRefusal 8 "a`r\[x\]  `rb`r" {
            Test-Refusal $doc.Range(2, 7) $wholeParagraph
        }
    }
    T49 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        $null = $doc.Bookmarks.Add('spaces', $doc.Range(7, 9))
        Test-Refusal $doc.Range(2, 7) $wholeParagraph
        Test-Bookmark 'spaces' 7 9
        Test-Equal ($doc.Undo(1)) $true 'Undo bookmark addition'
        Test-Equal $doc.Bookmarks.Exists('spaces') $false 'spaces after Undo'
        Test-Equal $doc.Content.Text "a`r\[x\]  `rb`r" 'text after one Undo'
    }
    T50 = {
        $doc.Content.Text = "a`r  x  `rb"
        Test-PasteResult $doc.Range(4, 5) '\[y\]' "a`r$y`rb`r" '0@2-4' '5-5'
    }
    T51 = {
        $doc.Content.Text = "a`r  x  `rb"
        Test-PasteResult $doc.Range(4, 5) '$y$' "a`r  $y  `rb`r" '1@4-6' '6-6'
    }
    T52 = {
        $doc.Content.Text = "a`r  $latex  `rb"
        Test-Conversion $doc.Range(4, 7)
        Test-Equal $doc.Content.Text "a`r  $x  `rb`r" 'text before paste'
        Test-EquationRange $doc.OMaths '1@4-6'
        Test-PasteResult $doc.OMaths.Item(1).Range '\[y\]' "a`r  $y  `rb`r" '1@4-6' '9-9'
    }
    T53 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        Test-BookmarkRefusal $doc.Range(2, 7) @(('span', 2, 9), ('para', 2, 10), ('sel', 3, 5), ('end', 9, 9))
    }
    T54 = {
        $doc.Content.Text = "a`r  \[x\]  `rb"
        Test-BookmarkRefusal $doc.Range(4, 9) @(('para', 2, 12), ('sel', 5, 7), ('end', 11, 11))
    }
    T55 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        Test-BookmarkRefusal $doc.Range(2, 7) (,@('edge', 7, 7))
    }
    T56 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        $null = $doc.Comments.Add($doc.Range(7, 9), 'note')
        Test-Refusal $doc.Range(2, 7) $wholeParagraph
        Test-Equal $doc.Comments.Count 1 'comments'
    }
    T57 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        $null = $doc.Fields.Add($doc.Range(8, 8), (-1), 'SET v 1', $false)
        Test-Refusal $doc.Range(2, 7) $wholeParagraph
        Test-Equal $doc.Content.Text "a`r\[x\]  `rb`r" 'text'
        Test-Equal $doc.Fields.Count 1 'fields'
    }
    T58 = {
        $doc.Content.Text = "a`r\[x\] old`rb"
        $doc.TrackRevisions = $true
        $null = $doc.Range(7, 11).Delete()
        $doc.TrackRevisions = $false
        Test-Refusal $doc.Range(2, 7) $wholeParagraph
        Test-SingleRevision '2@7-11[ old]'
    }
    T59 = {
        $doc.Content.Text = "a`r\[x\]`rb"
        $control = $doc.ContentControls.Add(1, $doc.Range(7, 7))
        $control.Range.Text = '  '
        Test-ControlRefusal $doc.Range(2, 7) '8-10'
    }
    T60 = {
        $doc.Content.Text = "a`r\[x\]`rb"
        $doc.TrackRevisions = $true
        $doc.Range(7, 7).InsertAfter('  ')
        Test-Refusal $doc.Range(2, 7) $wholeParagraph
        Test-SingleRevision '1@7-9[  ]'
    }
    T61 = {
        $doc.Content.Text = "a`r  `rb"
        Test-PasteResult $doc.Range(3, 3) '\[y\]' "a`r$y`rb`r" '0@2-4' '5-5'
    }
    T62 = {
        $doc.Content.Text = "a`r h `rb"
        Test-HiddenRefusal 3 "a`r  `rb`r" {
            $messages = @(Invoke-Paste $doc.Range(2, 2) '\[y\]')
            Test-Equal $script:HarnessPasteResult $false 'paste result'
            Test-Equal $messages.Count 1 'paste message count'
            Test-Equal $messages[0] 'CorrectEqn: To paste a display equation, place the cursor in an empty paragraph or select the whole paragraph.' 'paste message'
            Test-Equal $doc.OMaths.Count 0 'equations'
            Test-Selection '2-2'
        }
    }
    T63 = {
        $doc.Content.Text = "a`r  \[x\]  `rb"
        $null = $doc.Bookmarks.Add('all', $doc.Range(0, 13))
        $null = $doc.Bookmarks.Add('latex', $doc.Range(4, 9))
        Test-Result $doc.Range(4, 9) $display '0@2-4' '5-5' -Paragraphs 3 -Check {
            Test-Equal $doc.Bookmarks.Count 1 'bookmarks'
            Test-Bookmark 'all' 0 6
            Test-Equal $doc.Bookmarks.Exists('latex') $false 'latex bookmark'
        }
    }
    T64 = {
        Test-FootnoteDisplay "a`r\[x\]  `rb" 2 -BodyComment
    }
    T65 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        Test-BookmarkRefusal $doc.Range(2, 7) (,@('para', 2, 10))
    }
    T66 = {
        $doc.Content.Text = "a`r  \[x\]`rb"
        Test-BookmarkRefusal $doc.Range(4, 9) (,@('end', 9, 9))
    }
    T67 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        $control = $doc.ContentControls.Add(0, $doc.Range(2, 9))
        $start = $control.Range.Start
        Test-ControlRefusal $doc.Range($start, $start + 5) '3-10'
    }
    T68 = {
        Test-HiddenBookmark '_Ref1' 7 9
    }
    T69 = {
        Test-HiddenBookmark '_GoBack' 9 9 {
            Test-Equal $doc.Bookmarks.Exists('_GoBack') $false '_GoBack after conversion'
        }
    }
    T70 = {
        Test-HiddenBookmark '_Ref2' 1 8
    }
    T71 = {
        Test-HiddenBookmark '_Ref3' 8 11
    }
    T72 = {
        Test-HiddenBookmark '_Ref4' 0 11 {
            Test-Bookmark '_Ref4' 0 6
        }
    }
    T73 = {
        $doc.Content.Text = 'body text'
        $note = $doc.Footnotes.Add($doc.Range(4, 4))
        $note.Range.Text = "a`r\[x\]  `rb"
        $start = $note.Range.Start
        $spaces = $note.Range.Duplicate
        $spaces.SetRange($start + 7, $start + 9)
        $null = $doc.Bookmarks.Add('_Ref5', $spaces)
        Test-BothBookmarkSettings {
            $range = $note.Range.Duplicate
            $range.SetRange($start + 2, $start + 7)
            Test-Refusal $range $wholeParagraph
            Test-Equal $note.Range.Text "a`r\[x\]  `rb" 'footnote text'
            Test-Equal $note.Range.OMaths.Count 0 'footnote equations'
            Test-Bookmark '_Ref5' ($start + 7) ($start + 9)
        }
    }
    T74 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        $null = $doc.ContentControls.Add(0, $doc.Range(0, 9))
        $paragraph = $doc.Paragraphs.Item(2).Range
        $start = $paragraph.Start + $paragraph.Text.IndexOf('\[x\]', [StringComparison]::Ordinal)
        Test-Equal $start 3 'LaTeX start'
        Test-ControlRefusal $doc.Range($start, $start + 5) '1-10'
    }
    T75 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        $control = $doc.ContentControls.Add(0, $doc.Range(2, 11))
        $start = $control.Range.Start
        Test-ControlRefusal $doc.Range($start, $start + 5) '3-12'
    }
    T76 = {
        Test-DeletedBookmark 'gone'
    }
    T77 = {
        Test-DeletedBookmark '_Ref9'
    }
    T78 = {
        $doc.Content.Text = "a`r\[x\]  `rb"
        $null = $doc.Bookmarks.Add('gone', $doc.Range(7, 9))
        $doc.TrackRevisions = $true
        $null = $doc.Range(7, 9).Delete()
        $doc.TrackRevisions = $false
        Test-Refusal $doc.Range(2, 7) $wholeParagraph
        Test-Bookmark 'gone' 7 9
        Test-Equal $doc.Content.Text "a`r\[x\]  `rb`r" 'text'
    }
}

# powershell -File passes "-Case T1,T2" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        $doc = $script:HarnessWord.Documents.Add()
        try { & $cases[$name] }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { $doc.Close([ref]0) }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
