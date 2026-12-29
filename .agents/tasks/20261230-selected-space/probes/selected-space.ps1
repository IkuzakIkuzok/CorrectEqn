# Word probe for task 20261230-selected-space (issue #61): what a conversion of a selection does to white space selected
# around the LaTeX, by the add-in's own conversion. Each case prints the text after the conversion, the equations
# (type 0 display, 1 inline) with their ranges, the selection, the revisions, and the text after one Undo.
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this> -Bin <test automation build folder>
param([Parameter(Mandatory = $true)][string]$Bin)
. (Join-Path $PSScriptRoot 'WordProbe.ps1')

function Format-Text([string]$t) {
    -join ($t.ToCharArray() | ForEach-Object {
        $c = [int]$_
        if ($_ -eq "`r") { '<P>' } elseif ($_ -eq "`v") { '<BR>' } elseif ($_ -eq "`t") { '<TAB>' } elseif ($_ -eq "`a") { '<C>' }
        elseif ($c -gt 126 -or $c -lt 32) { '{U+' + $c.ToString('X4') + '}' } else { [string]$_ } })
}
function Show-State([string]$Title) {
    $maths = (@($Doc.OMaths) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ','
    $revisions = (@($Doc.Revisions) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)[$(Format-Text $_.Range.Text)]" }) -join ','
    "-- $Title"
    "  text=[$(Format-Text $Doc.Content.Text)] maths=[$maths] paras=$($Doc.Paragraphs.Count) sel=$($Word.Selection.Start)-$($Word.Selection.End) revisions=[$revisions]"
}
function Select-Range([int]$Start, [int]$End) { $Doc.Range($Start, $End).Select() }
# Selects $What, the first occurrence at or after $From (by position: Find reads ^ as a special character).
function Select-Text([string]$What, [int]$From = 0) {
    $at = $Doc.Content.Text.IndexOf($What, $From, [StringComparison]::Ordinal)
    if ($at -lt 0) { throw "not found: $What" }
    Select-Range $at ($at + $What.Length)
}
function Show-Selected { "selected [$(Format-Text $Word.Selection.Text)] $($Word.Selection.Start)-$($Word.Selection.End) revisions=$($Doc.Revisions.Count)" }
# The text with every revision accepted: what the final view shows. Undoes the acceptance afterwards.
function Show-Accepted { $Doc.Revisions.AcceptAll(); "  accepted: [$(Format-Text $Doc.Content.Text)]"; [void]$Doc.Undo(1) }
function Show-Undo { "  undo: $($Doc.Undo(1))"; "  restored: [$(Format-Text $Doc.Content.Text)] revisions=$($Doc.Revisions.Count)" }
function Invoke-Selected([string]$Text, [string]$What, [int]$From = 0, [switch]$Track) {
    [void](New-Doc $Text)
    if ($Track) { $Doc.TrackRevisions = $true }
    Select-Text $What $From
    Show-Selected
    Invoke-Convert
    Show-State 'after conversion'
    if ($Track) { Show-Accepted }
    Show-Undo
}

Start-Probe $Bin
try {
    $ideographic = [string][char]0x3000; $nbsp = [string][char]0x00A0
    Invoke-Case 'S1 trailing space' { Invoke-Selected 'see $x$ here' '$x$ ' }
    Invoke-Case 'S2 leading space' { Invoke-Selected 'see $x$ here' ' $x$' }
    Invoke-Case 'S3 both spaces' { Invoke-Selected 'see $x$ here' ' $x$ ' }
    Invoke-Case 'S4 two spaces each side' { Invoke-Selected 'see  $x$  here' '  $x$  ' }
    Invoke-Case 'S5 tabs' { Invoke-Selected "see`t`$x`$`there" "`t`$x`$`t" }
    Invoke-Case 'S6 ideographic spaces' { Invoke-Selected "see$ideographic`$x`$${ideographic}here" "$ideographic`$x`$$ideographic" }
    Invoke-Case 'S7 no-break spaces' { Invoke-Selected "see$nbsp`$x`$${nbsp}here" "$nbsp`$x`$$nbsp" }
    Invoke-Case 'S8 manual line break after' { Invoke-Selected "see `$x`$`vhere" "`$x`$`v" }
    Invoke-Case 'S9 paragraph mark after' { Invoke-Selected "see `$x`$`rnext" "`$x`$`r" }
    Invoke-Case 'S10 paragraph mark before' { Invoke-Selected "first`r`$x`$ next" "`r`$x`$" }
    Invoke-Case 'S11 undelimited x with space' { Invoke-Selected 'see x here' 'x ' }
    Invoke-Case 'S12 whole paragraph $x$ plus space' { Invoke-Selected "a`r`$x`$ `rb" "`$x`$ " }
    Invoke-Case 'S12b whole paragraph $x$ plus space, only $x$ selected' { Invoke-Selected "a`r`$x`$ `rb" '$x$' }
    Invoke-Case 'S12c whole paragraph $x$ plus space, paragraph with its mark selected' { Invoke-Selected "a`r`$x`$ `rb" "`$x`$ `r" }
    Invoke-Case 'S13 TeX logo with space' { Invoke-Selected 'see \TeX here' '\TeX ' }
    Invoke-Case 'S14 \ref with space' {
        [void](New-Doc "\begin{equation}\label{a}x\end{equation}`rsee \ref{a} here")
        $Doc.Paragraphs.Item(1).Range.Select(); Invoke-Convert
        $at = $Doc.Paragraphs.Item(2).Range.Start + 4; Select-Range $at ($at + 8)
        Show-Selected
        Invoke-Convert
        Show-State 'after conversion'
        Show-Undo
    }
    Invoke-Case 'S15 tracked, trailing space' { Invoke-Selected 'see $x$ here' '$x$ ' -Track }
    Invoke-Case 'S16 tracked, deleted z after the space' {
        [void](New-Doc 'see $x$ zhere'); $Doc.TrackRevisions = $true
        $Doc.Range(8, 9).Delete() | Out-Null
        Select-Range 4 9
        Show-Selected
        Invoke-Convert
        Show-State 'after conversion'
        Show-Accepted
        Show-Undo
    }
    Invoke-Case 'S16d revisions Word reports near a deleted z' {
        [void](New-Doc 'see $x$ zhere'); $Doc.TrackRevisions = $true
        $Doc.Range(8, 9).Delete() | Out-Null
        foreach ($pair in @(@(4, 7), @(4, 8), @(5, 7), @(7, 8), @(9, 13))) {
            $r = $Doc.Range($pair[0], $pair[1])
            "  range $($pair[0])-$($pair[1]): " + ((@($r.Revisions) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ',')
        }
        # The conversion's range: taken from the selection, then narrowed.
        Select-Range 4 9
        $r = $Word.Selection.Range.Duplicate; $r.SetRange(4, 7)
        "  selection range narrowed to 4-7: " + ((@($r.Revisions) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ',')
        $finalPieces = $Addin.GetType('CorrectEqn.Conversion.TrackedText').GetMethod('FinalPieces', $BF)
        "  final pieces of 4-7: " + ((@($finalPieces.Invoke($null, @($r))) | ForEach-Object { "$($_.Start)-$($_.End)" }) -join ',')
        $r = $Word.Selection.Range.Duplicate
        "  selection 4-9 revisions: " + ((@($r.Revisions) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ',')
        "  final pieces of 4-9: " + ((@($finalPieces.Invoke($null, @($r))) | ForEach-Object { "$($_.Start)-$($_.End)[$(Format-Text $_.Text)]" }) -join ',')
    }
    Invoke-Case 'S16e tracked, deleted z between the LaTeX and the space' {
        [void](New-Doc 'see $x$z here'); $Doc.TrackRevisions = $true
        $Doc.Range(7, 8).Delete() | Out-Null
        Select-Range 4 9
        Show-Selected
        Invoke-Convert
        Show-State 'after conversion'
        Show-Accepted
        Show-Undo
    }
    Invoke-Case 'S16f tracked, deleted z at the selection start, no white space' {
        [void](New-Doc 'see z$x$ here'); $Doc.TrackRevisions = $true
        $Doc.Range(4, 5).Delete() | Out-Null
        Select-Range 4 8
        Show-Selected
        Invoke-Convert
        Show-State 'after conversion'
        Show-Accepted
        Show-Undo
    }
    Invoke-Case 'S17 tracked, inserted space after' {
        [void](New-Doc 'see $x$here'); $Doc.TrackRevisions = $true
        $Doc.Range(7, 7).InsertAfter(' ')
        Select-Range 4 8
        Show-Selected
        Invoke-Convert
        Show-State 'after conversion'
        Show-Accepted
        Show-Undo
    }
    Invoke-Case 'S18 table cell, whole cell with spaces' {
        [void](New-Doc ''); $t = $Doc.Tables.Add($Doc.Range(0, 0), 1, 2); $t.Cell(1, 1).Range.Text = ' $x$ '
        $t.Cell(1, 1).Range.Select()
        Show-Selected
        Invoke-Convert
        Show-State 'after conversion'
        Show-Undo
    }
    Invoke-Case 'S18b table cell, only $x$ selected' {
        [void](New-Doc ''); $t = $Doc.Tables.Add($Doc.Range(0, 0), 1, 2); $t.Cell(1, 1).Range.Text = ' $x$ '
        Select-Range 1 4
        Show-Selected
        Invoke-Convert
        Show-State 'after conversion'
    }
    Invoke-Case 'S19 footnote' {
        [void](New-Doc 'body'); $note = $Doc.Footnotes.Add($Doc.Range(4, 4)); $note.Range.Text = 'see $x$ here'
        $sel = $note.Range.Duplicate; $sel.SetRange($note.Range.Start + 4, $note.Range.Start + 8); $sel.Select()
        "selected [$(Format-Text $Word.Selection.Text)]"
        Invoke-Convert
        "  note=[$(Format-Text $note.Range.Text)] maths=$($note.Range.OMaths.Count) sel=$($Word.Selection.Start)-$($Word.Selection.End) noteStart=$($note.Range.Start)"
        "  undo: $($Doc.Undo(1))"; "  note restored: [$(Format-Text $Doc.Footnotes.Item(1).Range.Text)]"
    }
    Invoke-Case 'S20 error keeps the document' { Invoke-Selected 'see $x^^$ here' '$x^^$ ' }
    Invoke-Case 'S21 hidden h inside the leading white space' {
        # Word started with /a does not save its settings; the view is set back all the same.
        [void](New-Doc 'see  h $x$ here'); $Doc.Range(5, 6).Font.Hidden = $true
        $view = $Word.ActiveWindow.View; $shown = @($view.ShowHiddenText, $view.ShowAll)
        try {
            $view.ShowHiddenText = $false; $view.ShowAll = $false
            Select-Range 4 10
            Show-Selected
            Invoke-Convert
            Show-State 'after conversion'
            $view.ShowHiddenText = $true
            "  with hidden text shown: [$(Format-Text $Doc.Content.Text)]"
            $view.ShowHiddenText = $false
            Show-Undo
        }
        finally { $view.ShowHiddenText = $shown[0]; $view.ShowAll = $shown[1] }
    }
    Invoke-Case 'S21b hidden h inside the trailing white space' {
        [void](New-Doc 'see $x$ h here'); $Doc.Range(8, 9).Font.Hidden = $true
        $view = $Word.ActiveWindow.View; $shown = @($view.ShowHiddenText, $view.ShowAll)
        try {
            $view.ShowHiddenText = $false; $view.ShowAll = $false
            Select-Range 4 10
            Show-Selected
            foreach ($at in 7, 8, 9) { "  Range($at, $($at + 1)).Text: [$(Format-Text $Doc.Range($at, $at + 1).Text)]" }
            Invoke-Convert
            Show-State 'after conversion'
            $view.ShowHiddenText = $true
            "  with hidden text shown: [$(Format-Text $Doc.Content.Text)]"
            $view.ShowHiddenText = $false
            Show-Undo
        }
        finally { $view.ShowHiddenText = $shown[0]; $view.ShowAll = $shown[1] }
    }
    Invoke-Case 'S21c hidden h right before the LaTeX' {
        [void](New-Doc 'see h$x$ here'); $Doc.Range(4, 5).Font.Hidden = $true
        $view = $Word.ActiveWindow.View; $shown = @($view.ShowHiddenText, $view.ShowAll)
        try {
            $view.ShowHiddenText = $false; $view.ShowAll = $false
            Select-Range 4 8
            Show-Selected
            Invoke-Convert
            Show-State 'after conversion'
            $view.ShowHiddenText = $true
            "  with hidden text shown: [$(Format-Text $Doc.Content.Text)]"
            $view.ShowHiddenText = $false
            Show-Undo
        }
        finally { $view.ShowHiddenText = $shown[0]; $view.ShowAll = $shown[1] }
    }
    Invoke-Case 'S22 bold space after the LaTeX' {
        [void](New-Doc 'see $x$ here'); $Doc.Range(7, 8).Font.Bold = $true
        Select-Range 4 8
        Show-Selected
        Invoke-Convert
        Show-State 'after conversion'
        # Reading each position's font hung Word in an equation, so read the two characters after it only.
        foreach ($at in 6, 7) { $c = $Doc.Range($at, $at + 1); "  at $($at): [$(Format-Text $c.Text)] bold=$($c.Font.Bold)" }
        Show-Undo
    }
    Invoke-Case 'S23 refusal: undefined label with a space' { Invoke-Selected 'see \ref{zz} here' '\ref{zz} ' }
    Invoke-Case 'S24 tracked, paragraph mark before' { Invoke-Selected "first`r`$x`$ next" "`r`$x`$" -Track }
    Invoke-Case 'D1 display, whole paragraph with spaces and mark' { Invoke-Selected "a`r  \[x\]  `rb" "  \[x\]  `r" }
    Invoke-Case 'D2 display, spaces outside the selection' { Invoke-Selected "a`r  \[x\]  `rb" '\[x\]' }
    Invoke-Case 'D3 display, trailing space selected, no mark' { Invoke-Selected "a`r\[x\] `rb" '\[x\] ' }
    Invoke-Case 'D4 undelimited whole paragraph with space' { Invoke-Selected "a`rx `rb" 'x ' 2 }
}
finally { Stop-Probe }
