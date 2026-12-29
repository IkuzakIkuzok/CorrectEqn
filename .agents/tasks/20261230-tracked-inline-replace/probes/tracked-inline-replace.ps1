# Word probe for task 20261230-tracked-inline-replace (issue #75): replacing an inline equation with Track Changes on,
# where the new and the deleted equation share one math zone, and text typed after it in Simple Markup and No Markup
# joins that zone. Tries caret placements and insertion orders. Helpers copied from task 20261229-tracked-display-replace.
#
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this script> -Bin <folder with CorrectEqn.dll> [-Only A1,B1]
#   [-Markup 1] (RevisionsFilter.Markup during the replacement and typing: 0 No Markup, 1 Simple, 2 All, the default;
#   snapshots are read in All Markup, and the window's value is set back after each use)
#   [-FixedView] (the view is set once, right after the document is made, and never switched; snapshots then read the
#   text in that view; the window's earlier value is set back at the end of each case)
param([Parameter(Mandatory = $true)][string]$Bin, [string[]]$Only = @(), [int]$Markup = 2, [switch]$FixedView)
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
    if ($FixedView) { & $Body; return }
    $filter = $Doc.ActiveWindow.View.RevisionsFilter
    $old = $filter.Markup
    $filter.Markup = $Markup
    try { & $Body } finally { $Doc.ActiveWindow.View.RevisionsFilter.Markup = $old }
}
function New-Converted([string[]]$Lines, [string[]]$Convert) {
    [void](New-Doc ($Lines -join "`r")); $Doc.TrackRevisions = $false
    if ($FixedView) {
        if ($null -eq $script:OriginalMarkup) { $script:OriginalMarkup = $Doc.ActiveWindow.View.RevisionsFilter.Markup }
        $Doc.ActiveWindow.View.RevisionsFilter.Markup = $Markup
        "view fixed: markup $($Doc.ActiveWindow.View.RevisionsFilter.Markup)"
    }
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
    try { Invoke-Case $Name $Body }
    finally { if ($FixedView -and $null -ne $script:OriginalMarkup -and $Doc) { try { $Doc.ActiveWindow.View.RevisionsFilter.Markup = $script:OriginalMarkup } catch { } } }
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


# The caret after the add-in's replacement, set again by one of the strategies, then Z typed in the markup view asked.
function Set-Caret([string]$Strategy) {
    $zone = $Doc.OMaths.Item(1).Range
    switch ($Strategy) {
        'as-is' { }
        'end' { $Doc.Range($zone.End, $zone.End).Select() }
        'end+right' { $Doc.Range($zone.End, $zone.End).Select(); [void]$Word.Selection.MoveRight(1, 1) }
        'after+left' { $Doc.Range($zone.End + 1, $zone.End + 1).Select(); [void]$Word.Selection.MoveLeft(1, 1) }
        'newend+right' { $Doc.Range($zone.Start + 2, $zone.Start + 2).Select(); [void]$Word.Selection.MoveRight(1, 1) }
    }
}
function Show-Caret([string]$Title) {
    "-- $Title"
    Use-Markup { "  in markup: sel=$($Word.Selection.Start)-$($Word.Selection.End) selMaths=$($Word.Selection.OMaths.Count) selType=$($Word.Selection.Type)" }
}
function Invoke-Strategy([string]$Strategy, [switch]$Paste) {
    New-Converted @('see $a+b$ here') @('$a+b$')
    $Doc.TrackRevisions = $true
    if ($Paste) { Use-Markup { Invoke-PasteReplace 1 '$c$' } } else { Use-Markup { Invoke-EditorReplace 1 '$c$' } }
    Show-Snapshot 'after replacement'
    Use-Markup { Set-Caret $Strategy }
    Show-Caret "caret by $Strategy"
    Show-Typed
}
# Replaces by hand: the old equation deleted with Track Changes on, then the new equation's XML (taken from a
# converted scratch paragraph) inserted before or after it; then the caret after the new equation.
function Invoke-HandReplace([ValidateSet('before', 'after')][string]$Where) {
    New-Converted @('see $a+b$ here', 'tmp $c$') @('$a+b$', '$c$')
    $xml = $Doc.OMaths.Item(2).Range.WordOpenXML
    $Doc.Paragraphs.Item(2).Range.Text = ''
    Show-Snapshot 'before'
    $Doc.TrackRevisions = $true
    Use-Markup {
        $old = $Doc.OMaths.Item(1).Range; $s = $old.Start; $e = $old.End
        $old.Text = ''
        $at = if ($Where -eq 'before') { $s } else { $e }
        $Doc.Range($at, $at).InsertXML($xml)
    }
    Show-Snapshot 'after replacement'
    $live = @($Doc.OMaths | Where-Object { $_.Range.Revisions.Count -eq 0 -or @($_.Range.Revisions | Where-Object { $_.Type -eq 1 }).Count })
    "maths: $(@($Doc.OMaths | ForEach-Object { "$($_.Range.Start)-$($_.Range.End)" }) -join ', ')"
    $newMath = if ($Where -eq 'before') { $Doc.OMaths.Item(1) } else { $Doc.OMaths.Item($Doc.OMaths.Count) }
    Use-Markup { $Doc.Range($newMath.Range.End, $newMath.Range.End).Select(); [void]$Word.Selection.MoveRight(1, 1) }
    Show-Caret 'caret after the new equation, moved right'
    Show-Typed
    $Doc.TrackRevisions = $false; $Doc.Revisions.AcceptAll(); Show-Snapshot 'after AcceptAll'
}

Start-Probe $Bin
try {
    Run 'G1 editor $c$ over $a+b$, tracked, type, accept' { Invoke-Replace @('see $a+b$ here') @('$a+b$') { Invoke-EditorReplace 1 '$c$' } -Typed -After Accept }
    Run 'G2 paste $c$ over $a+b$, tracked, type, accept' { Invoke-Replace @('see $a+b$ here') @('$a+b$') { Invoke-PasteReplace 1 '$c$' } -Typed -After Accept }
    Run 'G3 editor $c$ over $a+b$ at the end of its paragraph, tracked, type, accept' { Invoke-Replace @('see $a+b$', 'end') @('$a+b$') { Invoke-EditorReplace 1 '$c$' } -Typed -After Accept }
    Run 'G4 editor $c$ over $a+b$, off, type' { Invoke-Replace @('see $a+b$ here') @('$a+b$') { Invoke-EditorReplace 1 '$c$' } -Off -Typed }
    Run 'G5 convert $a+b$ LaTeX, tracked, type, accept' { Invoke-Replace @('see $a+b$ here') @() { $r = $Doc.Content.Duplicate; [void]$r.Find.Execute('$a+b$'); $r.Select(); "convert: $(Invoke-Convert)" } -Typed -After Accept }
    foreach ($strategy in @('as-is', 'end', 'end+right', 'after+left', 'newend+right')) {
        Run "G6-$strategy caret strategy after editor replacement" { Invoke-Strategy $strategy }
    }
    Run 'G7 hand replacement, new equation after the deleted one' { Invoke-HandReplace 'after' }
    Run 'G8 hand replacement, new equation before the deleted one' { Invoke-HandReplace 'before' }
}
finally { Stop-Probe }
