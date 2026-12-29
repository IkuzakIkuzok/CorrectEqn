# Word probe for task 20261229-tracked-display-replace (issues #71, #72): replacing a display equation with Track
# Changes on, by an equation (caret and paragraphs, #71) or by a reference or TeX logo (#72), from the LaTeX editor and
# by Paste LaTeX, with controls (Track Changes off, inline equations), typing, undo, Accept All and Reject All.
#
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this script> -Bin <folder with CorrectEqn.dll> [-Only A1,B1]
#   [-Markup 1] (RevisionsFilter.Markup during the replacement and typing: 0 No Markup, 1 Simple, 2 All, the default;
#   snapshots are read in All Markup, and the window's value is set back after each use)
param([Parameter(Mandatory = $true)][string]$Bin, [string[]]$Only = @(), [int]$Markup = 2)
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'WordProbe.ps1')
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })

# Text with ASCII kept, paragraph marks as <P>, other code points as {U+XXXX}.
function Show-Text([string]$Text) {
    if ($null -eq $Text) { return '<null>' }
    $sb = New-Object Text.StringBuilder
    for ($i = 0; $i -lt $Text.Length; $i++) {
        $c = [int]$Text[$i]
        if ($c -eq 13) { [void]$sb.Append('<P>'); continue }
        if ($c -ge 32 -and $c -le 126) { [void]$sb.Append([char]$c); continue }
        if ([char]::IsHighSurrogate($Text[$i]) -and $i + 1 -lt $Text.Length -and [char]::IsLowSurrogate($Text[$i + 1])) {
            [void]$sb.Append('{U+' + [char]::ConvertToUtf32($Text[$i], $Text[$i + 1]).ToString('X') + '}'); $i++; continue
        }
        [void]$sb.Append('{U+' + $c.ToString('X4') + '}')
    }
    $sb.ToString()
}
# Runs the block with the window in the markup view asked for, then sets the view back.
function Use-Markup([scriptblock]$Body) {
    $filter = $Doc.ActiveWindow.View.RevisionsFilter
    $old = $filter.Markup
    $filter.Markup = $Markup
    try { & $Body } finally { $Doc.ActiveWindow.View.RevisionsFilter.Markup = $old }
}
function New-Converted([string[]]$Lines, [string[]]$Convert) {
    [void](New-Doc ($Lines -join "`r")); $Doc.TrackRevisions = $false
    foreach ($text in $Convert) {
        $r = $Doc.Content.Duplicate
        if (-not $r.Find.Execute($text)) { throw "Not found: $text" }
        $r.Select(); $m = Invoke-Convert
        if ($m -ne 'msg: []') { throw "Setup conversion of $text : $m" }
    }
}
function Get-Snapshot([switch]$NoSelection) {
    $sel = if ($NoSelection) { '' } else { " sel=$($Word.Selection.Start)-$($Word.Selection.End) story=$([int]$Word.Selection.StoryType)" }
    $parts = @("tracking=$($Doc.TrackRevisions) paras=$($Doc.Paragraphs.Count) maths=$($Doc.OMaths.Count)$sel")
    $parts += Get-StoryParts $Doc.Content
    foreach ($b in @($Doc.Bookmarks)) { $parts += "bookmark $($b.Name) $($b.Range.Start)-$($b.Range.End)" }
    foreach ($n in @($Doc.Footnotes)) { $parts += "footnote:"; $parts += Get-StoryParts $n.Range }
    $parts
}
function Get-StoryParts($Story) {
    $i = 0
    foreach ($p in @($Story.Paragraphs)) { $i++; "p$i $($p.Range.Start)-$($p.Range.End) [$(Show-Text $p.Range.Text)]" }
    foreach ($m in @($Story.OMaths)) { "math $($m.Range.Start)-$($m.Range.End) type=$([int]$m.Type) [$(Show-Text $m.Range.Text)]" }
    foreach ($f in @($Story.Fields)) { "field type=$($f.Type) code $($f.Code.Start)-$($f.Code.End) [$($f.Code.Text)]=[$(Show-Text $f.Result.Text)] resultMaths=$($f.Result.OMaths.Count)" }
    foreach ($v in @($Story.Revisions)) { "revision type=$($v.Type) $($v.Range.Start)-$($v.Range.End) [$(Show-Text $v.Range.Text)]" }
    foreach ($t in @($Story.Tables)) { foreach ($c in @($t.Range.Cells)) { "cell $($c.RowIndex),$($c.ColumnIndex) $($c.Range.Start)-$($c.Range.End) [$(Show-Text $c.Range.Text)]" } }
}
function Get-Fingerprint { (Get-Snapshot -NoSelection) -join '|' }
function Show-Snapshot([string]$Title) { "-- $Title"; Get-Snapshot | ForEach-Object { "  $_" } }
function New-Conditions {
    $covers = $Target.GetMethod('CoversWholeParagraphs', $BF).Invoke($null, [object[]]@($Word.Selection.Range.Duplicate))
    $Addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($BF + [Reflection.BindingFlags]'Instance')[0].Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
}
# Replaces equation $Index from the editor, as Test-EditorReferences.ps1 does.
function Invoke-EditorReplace([int]$Index, [string]$Text) {
    $equation = $Doc.OMaths.Item($Index); $equation.Range.Select()
    $conditions = New-Conditions
    [void]$Addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $BF).Invoke($null, @())
    $refusal = $EditorCommand.GetMethod('ReadEquation', $BF).Invoke($null, [object[]]@($equation, $conditions, $null, $false))
    if ($null -ne $refusal) { return "ReadEquation refused: $refusal" }
    $equation.Range.Select()
    $r = $Converter.GetMethod('InsertFromEditor', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $Text, $true, $conditions))
    "editor replace returned $r, msg: [$(Get-Messages)]"
}
# Opens the editor's reading on equation $Index and prints the text it would show and whether it is the remembered text.
function Show-EditorText([int]$Index) {
    $equation = $Doc.OMaths.Item($Index); $equation.Range.Select()
    $arguments = [object[]]@($equation, (New-Conditions), $null, $false)
    $refusal = $EditorCommand.GetMethod('ReadEquation', $BF).Invoke($null, $arguments)
    "editor reading: refusal [$refusal] text [$(Show-Text $arguments[2])] restored $($arguments[3])"
}
# Shows the editor's remembered insertion: its range, and whether each equation's math still reads as the remembered math.
function Show-Held {
    $type = $Addin.GetType('CorrectEqn.Editor.LastEditorInsertion')
    $held = $type.GetField('last', $BF).GetValue($null)
    if ($null -eq $held) { 'held: none'; return }
    $read = $type.GetMethod('ReadMath', $BF)
    "held: range $($held.Item1.Start)-$($held.Item1.End) text [$(Show-Text $held.Item2)]"
    $i = 0
    foreach ($m in @($Doc.OMaths)) {
        $i++
        "  math $i $($m.Range.Start)-$($m.Range.End): same range $($held.Item1.IsEqual($m.Range)), same math $($read.Invoke($null, @($m.Range)) -ceq $held.Item3)"
    }
}
function Invoke-PasteReplace([int]$Index, [string]$Text) { $Doc.OMaths.Item($Index).Range.Select(); Invoke-Paste $Text }
# Converts $Text found in $Story (a footnote or a cell).
function Convert-In($Story, [string]$Text) {
    $r = $Story.Duplicate
    if (-not $r.Find.Execute($Text)) { throw "Not found: $Text" }
    $r.Select(); $m = Invoke-Convert
    if ($m -ne 'msg: []') { throw "Setup conversion of $Text : $m" }
}
# A document whose body holds $Body (converted), with a footnote holding $Note lines and the display $Display converted.
function New-NoteDoc([string[]]$Body, [string[]]$Convert, [string[]]$Note, [string]$Display) {
    New-Converted $Body $Convert
    $at = $Doc.Paragraphs.Item($Doc.Paragraphs.Count).Range.Duplicate; $at.Collapse(0); [void]$at.Move(1, -1)
    $footnote = $Doc.Footnotes.Add($at)
    $footnote.Range.Text = $Note -join "`r"
    $story = $Doc.Footnotes.Item(1).Range
    "note text [$(Show-Text $story.Text)] at $($story.Start)-$($story.End)"
    $index = [Array]::IndexOf($Note, $Display)
    $paragraph = $story.Paragraphs.Item($index + 1).Range
    $first = [Math]::Max($paragraph.Start, $story.Start)
    $r = $Doc.StoryRanges.Item(2).Duplicate; $r.SetRange($first, $first + $Display.Length)
    $r.Select(); $m = Invoke-Convert
    if ($m -ne 'msg: []') { throw "Setup conversion of $Display : $m" }
}
# A document with $Body converted and a 1x1 table after it whose cell holds the display $Display converted.
# $Shape: 'trailing' keeps the empty paragraph the conversion adds after the display, 'only' removes it, 'text' writes tail in it.
function New-CellDoc([string[]]$Body, [string[]]$Convert, [string]$Display, [string]$Shape = 'trailing') {
    New-Converted ($Body + @('after')) $Convert
    $last = $Doc.Paragraphs.Item($Doc.Paragraphs.Count).Range
    $table = $Doc.Tables.Add($last, 1, 1)
    $table.Cell(1, 1).Range.Text = $Display
    Convert-In $Doc.Tables.Item(1).Cell(1, 1).Range $Display
    $cell = $Doc.Tables.Item(1).Cell(1, 1).Range
    $mark = $Doc.Range($cell.End - 2, $cell.End - 1)
    if ($Shape -eq 'only') { $mark.Text = '' }
    if ($Shape -eq 'text') { $Doc.Range($cell.End - 1, $cell.End - 1).InsertBefore('tail') }
}
function Get-NoteMath { $Doc.Footnotes.Item(1).Range.OMaths.Item(1) }
function Get-CellMath { $Doc.Tables.Item(1).Cell(1, 1).Range.OMaths.Item(1) }
# Replaces $Math from the editor or by paste, with Track Changes on, then types Z, accepts all and shows each step.
function Invoke-StoryReplace([scriptblock]$Setup, [scriptblock]$Math, [string]$Text, [switch]$Paste, [switch]$Off,
    [ValidateSet('Accept', 'Reject', 'Undo')][string]$After = 'Accept') {
    & $Setup
    $Doc.TrackRevisions = -not $Off
    Show-Snapshot 'before'
    $before = Get-Fingerprint
    $equation = & $Math
    if ($Paste) { $equation.Range.Select(); Use-Markup { Invoke-Paste $Text } }
    else {
        $equation.Range.Select(); $conditions = New-Conditions
        [void]$Addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $BF).Invoke($null, @())
        $refusal = $EditorCommand.GetMethod('ReadEquation', $BF).Invoke($null, [object[]]@($equation, $conditions, $null, $false))
        if ($null -ne $refusal) { "ReadEquation refused: $refusal"; return }
        $equation.Range.Select()
        Use-Markup { "editor replace returned $($Converter.GetMethod('InsertFromEditor', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $Text, $true, $conditions))), msg: [$(Get-Messages)]" }
    }
    Show-Snapshot 'after replacement'
    if ($After -eq 'Undo') {
        [void]$Doc.Undo(1); $same = (Get-Fingerprint) -eq $before; "undo once restores: $same"
        if (-not $same) { Show-Snapshot 'after one undo' }
        return
    }
    if ($After -eq 'Reject') {
        $Doc.TrackRevisions = $false; $Doc.Revisions.RejectAll(); [void]$Doc.Fields.Update()
        if ($Doc.Footnotes.Count) { $notes = $Doc.StoryRanges.Item(2); $notes.Revisions.RejectAll(); [void]$notes.Fields.Update() }
        $same = (Get-Fingerprint) -eq $before.Replace('tracking=True', 'tracking=False'); "reject restores: $same"
        Show-Snapshot 'after RejectAll and Fields.Update'
        return
    }
    Show-Typed
    $Doc.TrackRevisions = $false; $Doc.Revisions.AcceptAll(); [void]$Doc.Fields.Update()
    if ($Doc.Footnotes.Count) { $notes = $Doc.StoryRanges.Item(2); $notes.Revisions.AcceptAll(); [void]$notes.Fields.Update() }
    Show-Snapshot 'after AcceptAll and Fields.Update'
}
# A document whose second paragraph starts with an equation deleted with Track Changes on, followed by text; then
# converts the display LaTeX of the first paragraph, selected whole, with Track Changes on or off.
function Invoke-ConvertBeforeDeleted([switch]$Off) {
    New-Converted @('\[a\]', '$b$ here') @('$b$')
    $Doc.TrackRevisions = $true
    $deleted = $Doc.OMaths.Item(1).Range; $deleted.Text = ''
    $Doc.TrackRevisions = -not $Off
    Show-Snapshot 'before'
    $Doc.Paragraphs.Item(1).Range.Select()
    Use-Markup { "convert: $(Invoke-Convert)" }
    Show-Snapshot 'after replacement'
    Show-Typed
    $Doc.TrackRevisions = $false; $Doc.Revisions.AcceptAll(); [void]$Doc.Fields.Update()
    Show-Snapshot 'after AcceptAll and Fields.Update'
}
# Types Z at the selection, then Backspace, and tells whether Backspace gave back the document from before typing.
function Show-Typed {
    $before = Get-Fingerprint
    Use-Markup { $Word.Selection.TypeText('Z') }; Show-Snapshot 'after typing Z at the selection'
    Use-Markup { $Word.Selection.TypeBackspace() }; "backspace restores: $((Get-Fingerprint) -eq $before)"
}
# Saves as .docx in a temporary file, closes, reopens and shows the document; the file is deleted at the end of the case.
function Invoke-Reopen {
    $path = Join-Path ([IO.Path]::GetTempPath()) ("CEqProbe-" + [guid]::NewGuid().ToString('N') + '.docx')
    $script:ReopenPath = $path
    $Doc.SaveAs2([string]$path, 16); $Doc.Close([ref]0)
    $script:Doc = $Word.Documents.Open($path)
    Show-Snapshot 'after saving and reopening'
}
function Run([string]$Name, [scriptblock]$Body) {
    if ($Only.Count -and -not ($Only | Where-Object { $Name -like "$_ *" })) { return }
    Write-Host "$(Get-Date -Format HH:mm:ss) start $Name"
    $script:ReopenPath = $null
    Invoke-Case $Name $Body
    if ($script:ReopenPath -and (Test-Path $script:ReopenPath)) { Remove-Item $script:ReopenPath }
}
# Sets up, replaces, shows; then typing, undo, Accept All or Reject All as asked.
function Invoke-Replace([string[]]$Lines, [string[]]$Convert, [scriptblock]$Replace, [switch]$Off, [switch]$Typed,
    [ValidateSet('', 'Accept', 'Reject', 'Undo')][string]$After = '', [scriptblock]$Then) {
    New-Converted $Lines $Convert
    if (-not $Off) { $Doc.TrackRevisions = $true }
    Show-Snapshot 'before'
    $before = Get-Fingerprint
    Use-Markup $Replace
    Show-Snapshot 'after replacement'
    if ($Typed) { Show-Typed }
    switch ($After) {
        'Undo' { [void]$Doc.Undo(1); $same = (Get-Fingerprint) -eq $before; "undo once restores: $same"; if (-not $same) { Show-Snapshot 'after one undo' } }
        'Accept' { $Doc.TrackRevisions = $false; $Doc.Revisions.AcceptAll(); [void]$Doc.Fields.Update(); Show-Snapshot 'after AcceptAll and Fields.Update' }
        'Reject' { $Doc.TrackRevisions = $false; $Doc.Revisions.RejectAll(); [void]$Doc.Fields.Update(); $same = (Get-Fingerprint) -eq $before.Replace('tracking=True', 'tracking=False'); "reject restores: $same"; Show-Snapshot 'after RejectAll and Fields.Update' }
    }
    if ($Then) { & $Then }
}

$eqA = '\begin{equation}a\end{equation}'
$eqC = '\begin{equation}c\end{equation}'
$labA = '\begin{equation}a\label{eq:a}\end{equation}'
$labY = '\begin{equation}y\label{eq:b}\end{equation}'

Start-Probe $Bin
try {
    # #71: an equation replacing a display equation.
    Run 'A1 editor numbered, tracked, type, accept' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 $eqC } -Typed -After Accept }
    Run 'A2 paste numbered, tracked, type, accept' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-PasteReplace 1 $eqC } -Typed -After Accept }
    Run 'A3 editor numbered, tracked, undo' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 $eqC } -After Undo }
    Run 'A4 editor numbered, tracked, reject' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 $eqC } -After Reject }
    Run 'A5 editor \[\], tracked, type, accept' { Invoke-Replace @('\[a\]', 'end') @('\[a\]') { Invoke-EditorReplace 1 '\[c\]' } -Typed -After Accept }
    Run 'A6 editor \[\] last paragraph, tracked, type, accept' { Invoke-Replace @('before', '\[a\]') @('\[a\]') { Invoke-EditorReplace 1 '\[c\]' } -Typed -After Accept }
    Run 'A7 editor \[\] last paragraph, off, type' { Invoke-Replace @('before', '\[a\]') @('\[a\]') { Invoke-EditorReplace 1 '\[c\]' } -Off -Typed }
    Run 'A8 editor numbered, off, type' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 $eqC } -Off -Typed }
    Run 'A9 editor align, tracked, type, accept' { Invoke-Replace @('\begin{align}a\\b\end{align}', 'end') @('\begin{align}a\\b\end{align}') { Invoke-EditorReplace 1 '\begin{align}c\\d\end{align}' } -Typed -After Accept }
    Run 'A10 editor inline, tracked, type, accept' { Invoke-Replace @('see $a+b$ here') @('$a+b$') { Invoke-EditorReplace 1 '$c$' } -Typed -After Accept }
    Run 'A11 editor numbered, tracked, accept, reopen editor' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 '\begin{equation}  c  \end{equation}' } -After Accept -Then { Show-EditorText 1 } }
    Run 'A12 editor numbered, off, reopen editor' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 '\begin{equation}  c  \end{equation}' } -Off -Then { Show-EditorText 1 } }
    Run 'A13 paste \[\] over numbered middle, tracked, type, accept' { Invoke-Replace @('before', $eqA, 'end') @($eqA) { Invoke-PasteReplace 1 '\[c\]' } -Typed -After Accept }
    # #72: a reference or logo replacing a display equation.
    Run 'B1 paste \ref over \[y\], tracked, type, accept' { Invoke-Replace @($labA, '\[y\]', 'end') @($labA, '\[y\]') { Invoke-PasteReplace 2 '\ref{eq:a}' } -Typed -After Accept }
    Run 'B2 paste \ref over \[y\], tracked, reject' { Invoke-Replace @($labA, '\[y\]', 'end') @($labA, '\[y\]') { Invoke-PasteReplace 2 '\ref{eq:a}' } -After Reject }
    Run 'B3 paste \ref over \[y\], tracked, undo' { Invoke-Replace @($labA, '\[y\]', 'end') @($labA, '\[y\]') { Invoke-PasteReplace 2 '\ref{eq:a}' } -After Undo }
    Run 'B4 editor \ref over numbered labelled, tracked, type, accept' { Invoke-Replace @($labA, $labY, 'end') @($labA, $labY) { Invoke-EditorReplace 2 '\ref{eq:a}' } -Typed -After Accept }
    Run 'B5 paste \eqref over \[y\], tracked, type, accept' { Invoke-Replace @($labA, '\[y\]', 'end') @($labA, '\[y\]') { Invoke-PasteReplace 2 '\eqref{eq:a}' } -Typed -After Accept }
    Run 'B6 paste \pageref over \[y\], tracked, accept' { Invoke-Replace @($labA, '\[y\]', 'end') @($labA, '\[y\]') { Invoke-PasteReplace 2 '\pageref{eq:a}' } -After Accept }
    Run 'B7 paste \TeX over \[y\], tracked, type, accept' { Invoke-Replace @('\[y\]', 'end') @('\[y\]') { Invoke-PasteReplace 1 '\TeX' } -Typed -After Accept }
    Run 'B8 paste \TeX over \[y\], tracked, undo' { Invoke-Replace @('\[y\]', 'end') @('\[y\]') { Invoke-PasteReplace 1 '\TeX' } -After Undo }
    Run 'B9 paste \ref over \[y\], off, type' { Invoke-Replace @($labA, '\[y\]', 'end') @($labA, '\[y\]') { Invoke-PasteReplace 2 '\ref{eq:a}' } -Off -Typed }
    Run 'B10 editor \ref over inline $b$, tracked, type, accept' { Invoke-Replace @($labA, 'see $b$ here') @($labA, '$b$') { Invoke-EditorReplace 2 '\ref{eq:a}' } -Typed -After Accept }
    Run 'B11 paste \ref over \[y\] last paragraph, tracked, type, accept' { Invoke-Replace @($labA, '\[y\]') @($labA, '\[y\]') { Invoke-PasteReplace 2 '\ref{eq:a}' } -Typed -After Accept }
    Run 'A14 editor numbered, tracked, reopen, type' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 $eqC } -Then { Invoke-Reopen; $Doc.Paragraphs.Item(3).Range.Characters.Item(1).Select(); $Word.Selection.Collapse(1); Show-Typed } }
    Run 'B13 paste \ref over \[y\], tracked, reopen, type' { Invoke-Replace @($labA, '\[y\]', 'end') @($labA, '\[y\]') { Invoke-PasteReplace 2 '\ref{eq:a}' } -Then { Invoke-Reopen; $f = $Doc.Fields.Item(2).Result; $r = $Doc.Range($f.End + 1, $f.End + 1); $r.Select(); Show-Typed } }
    Run 'B14 editor \ref over numbered labelled, tracked, reject' { Invoke-Replace @($labA, $labY, 'end') @($labA, $labY) { Invoke-EditorReplace 2 '\ref{eq:a}' } -After Reject }
    Run 'A15 editor numbered, tracked, held, reopen editor' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 '\begin{equation}  c  \end{equation}' } -Then { Show-Held; Show-EditorText 1 } }
    Run 'A16 editor numbered, tracked, accept, held' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 '\begin{equation}  c  \end{equation}' } -Then { Show-Held; $Doc.TrackRevisions = $false; $Doc.Revisions.AcceptAll(); 'accepted'; Show-Held } }
    Run 'A17 editor inline, tracked, held, reopen editor' { Invoke-Replace @('see $a+b$ here') @('$a+b$') { Invoke-EditorReplace 1 '$c  +d$' } -Then { Show-Held; Show-EditorText 1 } }
    Run 'C1 editor \[\] in footnote, tracked, type, accept' { Invoke-StoryReplace { New-NoteDoc @('body') @() @('first', '\[a\]') '\[a\]' } { Get-NoteMath } '\[c\]' }
    Run 'C2 paste \ref over \[y\] in footnote, tracked, type, accept' { Invoke-StoryReplace { New-NoteDoc @($labA, 'body') @($labA) @('first', '\[y\]') '\[y\]' } { Get-NoteMath } '\ref{eq:a}' -Paste }
    Run 'C3 paste \ref over \[y\] in footnote before text, tracked, type, accept' { Invoke-StoryReplace { New-NoteDoc @($labA, 'body') @($labA) @('first', '\[y\]', 'tail') '\[y\]' } { Get-NoteMath } '\ref{eq:a}' -Paste }
    Run 'C12 editor \[\] in footnote, off, type, accept' { Invoke-StoryReplace { New-NoteDoc @('body') @() @('first', '\[a\]') '\[a\]' } { Get-NoteMath } '\[c\]' -Off }
    Run 'C4 editor \[\] in cell, tracked, type, accept' { Invoke-StoryReplace { New-CellDoc @('body') @() '\[a\]' } { Get-CellMath } '\[c\]' }
    Run 'C5 paste \TeX over \[y\] in cell, tracked, type, accept' { Invoke-StoryReplace { New-CellDoc @('body') @() '\[y\]' } { Get-CellMath } '\TeX' -Paste }
    Run 'C6 editor \[\] in cell, off, type' { New-CellDoc @('body') @() '\[a\]'; Show-Snapshot 'before'; Invoke-EditorReplace 1 '\[c\]'; Show-Snapshot 'after replacement'; Show-Typed }
    Run 'C7 editor \[\] in cell, tracked, pieces after the new paragraph' {
        New-CellDoc @('body') @() '\[a\]'; $Doc.TrackRevisions = $true
        Invoke-EditorReplace 1 '\[c\]'; Show-Snapshot 'after replacement'
        $tracked = $Addin.GetType('CorrectEqn.Conversion.TrackedText')
        $from = $Doc.OMaths.Item(1).Range.Paragraphs.Item(1).Range.End
        foreach ($to in @(($from + 3), ($from + 4), ($from + 5), ($from + 64), $Doc.Content.End)) {
            $r = $Doc.Range($from, [Math]::Min($to, $Doc.Content.End))
            $pieces = @($tracked.GetMethod('FinalPieces', $BF).Invoke($null, @($r)) | ForEach-Object { "$($_.Start)-$($_.End)" })
            "range $from-$to is $($r.Start)-$($r.End), revisions $($r.Revisions.Count), pieces [$($pieces -join ', ')]"
            foreach ($v in @($r.Revisions)) { "  revision type=$($v.Type) $($v.Range.Start)-$($v.Range.End) leftOut $($tracked.GetMethod('LeftOut', $BF).Invoke($null, @($v)))" }
        }
    }
    Run 'C8 editor \[\] alone in cell, tracked, type, accept' { Invoke-StoryReplace { New-CellDoc @('body') @() '\[a\]' 'only' } { Get-CellMath } '\[c\]' }
    Run 'C9 editor \[\] in cell before text, tracked, type, accept' { Invoke-StoryReplace { New-CellDoc @('body') @() '\[a\]' 'text' } { Get-CellMath } '\[c\]' }
    Run 'C10 paste \ref over \[y\] in cell, tracked, type, accept' { Invoke-StoryReplace { New-CellDoc @($labA, 'body') @($labA) '\[y\]' } { Get-CellMath } '\ref{eq:a}' -Paste }
    Run 'C11 editor \[\] alone in cell, off, type' { New-CellDoc @('body') @() '\[a\]' 'only'; Show-Snapshot 'before'; Invoke-EditorReplace 1 '\[c\]'; Show-Snapshot 'after replacement'; Show-Typed }
    # Q2: display conversion before a paragraph that starts with a deleted equation.
    Run 'E1 convert \[a\] before deleted $b$, tracked, type, accept' { Invoke-ConvertBeforeDeleted }
    Run 'E2 convert \[a\] before deleted $b$, off, type, accept' { Invoke-ConvertBeforeDeleted -Off }
    # Q3: $y$ alone in its paragraph or cell, which Word reports as display.
    Run 'E3 paste \ref over $y$ alone, tracked, type, accept' { Invoke-Replace @($labA, '$y$', 'end') @($labA, '$y$') { Invoke-PasteReplace 2 '\ref{eq:a}' } -Typed -After Accept }
    Run 'E4 editor $c$ over $y$ alone, tracked, type, accept' { Invoke-Replace @('$y$', 'end') @('$y$') { Invoke-EditorReplace 1 '$c$' } -Typed -After Accept }
    Run 'E5 paste \ref over $y$ alone, off, type' { Invoke-Replace @($labA, '$y$', 'end') @($labA, '$y$') { Invoke-PasteReplace 2 '\ref{eq:a}' } -Off -Typed }
    Run 'E6 editor $c$ over $y$ alone, off, type' { Invoke-Replace @('$y$', 'end') @('$y$') { Invoke-EditorReplace 1 '$c$' } -Off -Typed }
    Run 'E7 paste \ref over $y$ alone in cell, tracked, type, accept' { Invoke-StoryReplace { New-CellDoc @($labA, 'body') @($labA) '$y$' } { Get-CellMath } '\ref{eq:a}' -Paste }
    Run 'E8 editor $c$ over $y$ alone in cell, tracked, type, accept' { Invoke-StoryReplace { New-CellDoc @('body') @() '$y$' } { Get-CellMath } '$c$' }
    # Reject All and undo in cells and notes.
    Run 'F1 editor \[\] in cell, tracked, reject' { Invoke-StoryReplace { New-CellDoc @('body') @() '\[a\]' } { Get-CellMath } '\[c\]' -After Reject }
    Run 'F2 editor \[\] in cell, tracked, undo' { Invoke-StoryReplace { New-CellDoc @('body') @() '\[a\]' } { Get-CellMath } '\[c\]' -After Undo }
    Run 'F3 paste \TeX over \[y\] in cell, tracked, reject' { Invoke-StoryReplace { New-CellDoc @('body') @() '\[y\]' } { Get-CellMath } '\TeX' -Paste -After Reject }
    Run 'F4 paste \TeX over \[y\] in cell, tracked, undo' { Invoke-StoryReplace { New-CellDoc @('body') @() '\[y\]' } { Get-CellMath } '\TeX' -Paste -After Undo }
    Run 'F5 paste \ref over \[y\] in cell, tracked, reject' { Invoke-StoryReplace { New-CellDoc @($labA, 'body') @($labA) '\[y\]' } { Get-CellMath } '\ref{eq:a}' -Paste -After Reject }
    Run 'F6 paste \ref over \[y\] in cell, tracked, undo' { Invoke-StoryReplace { New-CellDoc @($labA, 'body') @($labA) '\[y\]' } { Get-CellMath } '\ref{eq:a}' -Paste -After Undo }
    Run 'F7 editor \[\] in footnote, tracked, reject' { Invoke-StoryReplace { New-NoteDoc @('body') @() @('first', '\[a\]') '\[a\]' } { Get-NoteMath } '\[c\]' -After Reject }
    Run 'F8 editor \[\] in footnote, tracked, undo' { Invoke-StoryReplace { New-NoteDoc @('body') @() @('first', '\[a\]') '\[a\]' } { Get-NoteMath } '\[c\]' -After Undo }
    Run 'F9 paste \ref over \[y\] in footnote, tracked, reject' { Invoke-StoryReplace { New-NoteDoc @($labA, 'body') @($labA) @('first', '\[y\]') '\[y\]' } { Get-NoteMath } '\ref{eq:a}' -Paste -After Reject }
    Run 'F10 paste \ref over \[y\] in footnote, tracked, undo' { Invoke-StoryReplace { New-NoteDoc @($labA, 'body') @($labA) @('first', '\[y\]') '\[y\]' } { Get-NoteMath } '\ref{eq:a}' -Paste -After Undo }
    Run 'B12 paste \TeX over inline $y$, tracked, type, accept' { Invoke-Replace @('see $y$ here') @('$y$') { Invoke-PasteReplace 1 '\TeX' } -Typed -After Accept }
}
finally { Stop-Probe }
