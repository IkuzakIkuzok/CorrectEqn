<#
.SYNOPSIS
Checks replacements of display equations with Track Changes on in hidden Word (issues #71 and #72, D1-D57).

.DESCRIPTION
Close Word first. The conversion harness answers the add-in's message boxes automatically.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-TrackedDisplayReplace.ps1 -Configuration Release -Case D1,D2
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [string]::Equals("$actual", "$expected")) { $script:failures += "${what}: [$actual], expected [$expected]" }
}

function Invoke-CheckedConversion($range) {
    $messages = @(Invoke-Conversion $range)
    if ($messages.Count) { throw "Conversion failed: $($messages -join ' | ')" }
}

function Convert-In($story, [string]$text) {
    $range = $story.Duplicate
    if (-not $range.Find.Execute($text)) { throw "Not found: $text" }
    Invoke-CheckedConversion $range
}

function Set-Body([string[]]$lines, [string[]]$convert) {
    $doc.Content.Text = $lines -join "`r"
    foreach ($text in $convert) { Convert-In $doc.Content $text }
}

function Set-Cell([string]$display, [ValidateSet('trailing', 'only', 'text')]$shape = 'trailing', [switch]$Label) {
    if ($Label) { Set-Body @($labA, 'body', 'after') @($labA) }
    else { Set-Body @('body', 'after') }
    $last = $doc.Paragraphs.Item($doc.Paragraphs.Count).Range
    $table = $doc.Tables.Add($last, 1, 1)
    $table.Cell(1, 1).Range.Text = $display
    Convert-In $doc.Tables.Item(1).Cell(1, 1).Range $display
    $cell = $doc.Tables.Item(1).Cell(1, 1).Range
    if ($shape -eq 'only') { $doc.Range($cell.End - 2, $cell.End - 1).Text = '' }
    if ($shape -eq 'text') { $doc.Range($cell.End - 1, $cell.End - 1).InsertBefore('tail') }
}

function Set-Note([string]$display, [switch]$Label, [switch]$Tail) {
    if ($Label) { Set-Body @($labA, 'body') @($labA) }
    else { Set-Body @('body') }
    $at = $doc.Paragraphs.Item($doc.Paragraphs.Count).Range.Duplicate
    $at.Collapse(0)
    $null = $at.Move(1, -1)
    $note = $doc.Footnotes.Add($at)
    $lines = @('first', $display)
    if ($Tail) { $lines += 'tail' }
    $note.Range.Text = $lines -join "`r"
    $story = $doc.Footnotes.Item(1).Range
    $first = [Math]::Max($story.Paragraphs.Item(2).Range.Start, $story.Start)
    $range = $doc.StoryRanges.Item(2).Duplicate
    $range.SetRange($first, $first + $display.Length)
    Invoke-CheckedConversion $range
}

function Set-DeletedEquation {
    Set-Body @('\[a\]', '$b$ here') @('$b$')
    $doc.TrackRevisions = $true
    $doc.OMaths.Item(1).Range.Text = ''
}

# Keep unmatched surrogates visible too, in particular U+DC4B after a reference inside math.
function Format-Text([string]$text) {
    $result = New-Object Text.StringBuilder
    for ($i = 0; $i -lt $text.Length; $i++) {
        $code = [int]$text[$i]
        if ($code -eq 13) { [void]$result.Append('<P>') }
        elseif ($code -ge 32 -and $code -le 126) { [void]$result.Append($text[$i]) }
        else {
            if ([char]::IsSurrogatePair($text, $i)) {
                $code = [char]::ConvertToUtf32($text, $i)
                $i++
            }
            [void]$result.Append('{U+' + $code.ToString('X4') + '}')
        }
    }
    $result.ToString()
}

function Get-Stories {
    ,$doc.Content
    foreach ($note in $doc.Footnotes) { ,$note.Range }
}

# In note cases the main story comes first, then the note's paragraphs starting again at zero.
function Get-Paragraphs {
    $parts = foreach ($story in (Get-Stories)) {
        foreach ($paragraph in $story.Paragraphs) {
            $range = $paragraph.Range
            "$($range.Start)-$($range.End) $(Format-Text $range.Text)"
        }
    }
    $parts -join ' | '
}

function Get-Snapshot {
    $parts = @("tracking=$($doc.TrackRevisions)", (Get-Paragraphs))
    foreach ($story in (Get-Stories)) {
        $parts += "equations=$($story.OMaths.Count)"
        foreach ($revision in $story.Revisions) {
            $range = $revision.Range
            $parts += "revision $($revision.Type) $($range.Start)-$($range.End) [$(Format-Text $range.Text)]"
        }
    }
    $parts -join "`n"
}

function Use-Markup([int]$markup, [scriptblock]$body) {
    $previous = $doc.ActiveWindow.View.RevisionsFilter.Markup
    try {
        $doc.ActiveWindow.View.RevisionsFilter.Markup = $markup
        Test-Equal ([int]$doc.ActiveWindow.View.RevisionsFilter.Markup) $markup 'markup'
        & $body
    }
    finally { $doc.ActiveWindow.View.RevisionsFilter.Markup = $previous }
}

function Invoke-EditorReplacement($equation, [string]$latex) {
    $constructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $coversWhole = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $read = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $equation.Range.Select()
    $covers = $coversWhole.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $conditions = $constructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
    $arguments = [object[]]@($equation, $conditions, $null, $false)
    $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
    $refusal = $read.Invoke($null, $arguments)
    if ($null -ne $refusal) { throw "ReadEquation refused: $refusal" }
    $equation.Range.Select()
    $result = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $latex, $true, $conditions))
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    return [pscustomobject]@{ Result = $result; Messages = @([CorrectEqnHarness.DialogWatcher]::Take()) }
}

function Invoke-Replacement($test) {
    if ($test.Convert) {
        Invoke-CheckedConversion $doc.Paragraphs.Item(1).Range
        return
    }

    if ($test.Note) { $equation = $doc.Footnotes.Item(1).Range.OMaths.Item(1) }
    elseif ($test.Cell) { $equation = $doc.Tables.Item(1).Cell(1, 1).Range.OMaths.Item(1) }
    else { $equation = $doc.OMaths.Item($test.Index) }

    if ($test.Paste) {
        $messages = @(Invoke-Paste $equation.Range $test.Latex)
        Test-Equal $script:HarnessPasteResult $true 'Paste result'
    }
    else {
        $replacement = Invoke-EditorReplacement $equation $test.Latex
        $messages = $replacement.Messages
        Test-Equal $replacement.Result $true 'InsertFromEditor result'
    }
    Test-Equal $messages.Count 0 "unexpected messages [$($messages -join ' | ')]"
}

function Test-Reference($test) {
    if ($test.Latex -notin @('\ref{eq:a}', '\eqref{eq:a}', '\pageref{eq:a}')) { return }
    if ($test.Note) { $field = $doc.Footnotes.Item(1).Range.Fields.Item(1) }
    else { $field = $doc.Fields.Item(2) }
    $type = if ($test.Latex -eq '\pageref{eq:a}') { 37 } else { 3 }
    Test-Equal $field.Type $type 'reference field type'
    Test-Equal $field.Result.OMaths.Count 0 'equations in reference result'
}

function Test-Caret([int]$position, [string]$stage) {
    $selection = $script:HarnessWord.Selection
    Test-Equal "$($selection.Start)-$($selection.End)" "$position-$position" "caret $stage"
    $storyType = if ($doc.Footnotes.Count) { 2 } else { 1 }
    Test-Equal ([int]$selection.StoryType) $storyType "caret story $stage"
}

function Test-Typing($test, [int]$markup) {
    $before = Get-Snapshot
    Use-Markup $markup { $script:HarnessWord.Selection.TypeText('Z') }
    Test-Equal (Get-Paragraphs) $test.Typed 'paragraphs after typing'
    Test-Caret ($test.Caret + 1) 'after typing'
    Use-Markup $markup { $script:HarnessWord.Selection.TypeBackspace() }
    Test-Equal (Get-Snapshot) $before 'after Backspace'
}

function Complete-Revisions([switch]$Reject) {
    $doc.TrackRevisions = $false
    if ($Reject) { $doc.Revisions.RejectAll() }
    else { $doc.Revisions.AcceptAll() }
    $null = $doc.Fields.Update()
    if ($doc.Footnotes.Count) {
        $notes = $doc.StoryRanges.Item(2)
        if ($Reject) { $notes.Revisions.RejectAll() }
        else { $notes.Revisions.AcceptAll() }
        $null = $notes.Fields.Update()
        Test-Equal $notes.Revisions.Count 0 'remaining note revisions'
    }
    Test-Equal $doc.Revisions.Count 0 'remaining revisions'
}

function Close-TestDocument {
    if ($null -eq $doc) { return }
    try { $doc.ActiveWindow.View.RevisionsFilter.Markup = $originalMarkup }
    finally {
        $doc.Close([ref]0)
        $script:doc = $null
    }
}

function Test-Reopen($test) {
    $before = Get-Snapshot
    $script:reopenPath = Join-Path ([IO.Path]::GetTempPath()) ("CorrectEqn-" + [guid]::NewGuid().ToString('N') + '.docx')
    $doc.SaveAs2([string]$reopenPath, 16)
    Close-TestDocument
    $script:doc = $script:HarnessWord.Documents.Open([string]$reopenPath)
    $doc.ActiveWindow.View.RevisionsFilter.Markup = 2
    Test-Equal (Get-Snapshot) $before 'after saving and reopening'
    if ($test.Paste) {
        Test-Reference $test
        $position = $doc.Fields.Item(2).Result.End + 1
        $doc.Range($position, $position).Select()
    }
    else {
        $doc.Paragraphs.Item(3).Range.Characters.Item(1).Select()
        $script:HarnessWord.Selection.Collapse(1)
    }
    Test-Caret $test.Caret 'after repositioning'
}

function Test-Case($test) {
    $doc.ActiveWindow.View.Type = 3 # print layout
    $doc.ActiveWindow.View.RevisionsFilter.Markup = 2 # read in All Markup
    $doc.TrackRevisions = $false
    & $test.Setup
    $doc.TrackRevisions = !$test.Off
    Test-Equal $doc.TrackRevisions (!$test.Off) 'initial tracking'
    $before = Get-Snapshot
    $markup = if ($test.ContainsKey('Markup')) { $test.Markup } else { 2 }
    Use-Markup $markup { Invoke-Replacement $test }
    Test-Equal $doc.TrackRevisions (!$test.Off) 'tracking after replacement'
    Test-Caret $test.Caret 'after replacement'
    Test-Equal (Get-Paragraphs) $test.Replaced 'paragraphs after replacement'
    Test-Equal $doc.Content.OMaths.Count $test.Maths 'equations after replacement'
    Test-Reference $test

    switch ($test.After) {
        'Undo' {
            $null = $doc.Undo(1)
            Test-Equal (Get-Snapshot) $before 'after one undo'
            return
        }
        'Reject' {
            Complete-Revisions -Reject
            Test-Equal (Get-Snapshot) $before.Replace('tracking=True', 'tracking=False') 'after Reject All'
            Test-Equal (Get-Paragraphs) $test.Rejected 'paragraphs after Reject All'
            Test-Equal $doc.Content.OMaths.Count $test.RejectedMaths 'equations after Reject All'
            return
        }
        'Reopen' {
            Test-Reopen $test
            Test-Typing $test $markup
            return
        }
    }

    if ($test.Typed) { Test-Typing $test $markup }
    if ($test.Accepted) {
        Complete-Revisions
        Test-Equal (Get-Paragraphs) $test.Accepted 'paragraphs after Accept All'
        Test-Equal $doc.Content.OMaths.Count $test.AcceptedMaths 'equations after Accept All'
        Test-Reference $test
    }
}

$eqA = '\begin{equation}a\end{equation}'
$eqC = '\begin{equation}c\end{equation}'
$labA = '\begin{equation}a\label{eq:a}\end{equation}'
$labY = '\begin{equation}y\label{eq:b}\end{equation}'
$align = '\begin{align}a\\b\end{align}'

# Each variant shares its base case's replacement expectations. Maths counts the main story only.
$cases = [ordered]@{}

# Display equations in the body
$cases.D1 = @{
    Setup = { Set-Body @($eqA, 'end') @($eqA) }
    Index = 1; Latex = $eqC
    Caret = 72; Maths = 2
    Replaced = '0-36 <P>{U+1D450}#(1)<P><P> | 36-72 <P>{U+1D44E}#(1)<P><P> | 72-76 end<P>'
    Typed = '0-36 <P>{U+1D450}#(1)<P><P> | 36-72 <P>{U+1D44E}#(1)<P><P> | 72-77 Zend<P>'
    Accepted = '0-36 <P>{U+1D450}#(1)<P><P> | 36-40 end<P>'
    AcceptedMaths = 1
}
$cases.D2 = $cases.D1 + @{ Paste = $true }
$cases.D3 = $cases.D1 + @{ After = 'Undo' }
$cases.D4 = $cases.D1 + @{
    After = 'Reject'
    Rejected = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-40 end<P>'
    RejectedMaths = 1
}
$cases.D5 = @{
    Setup = { Set-Body @('before', '\[a\]') @('\[a\]') }
    Index = 1; Latex = '\[c\]'
    Caret = 13; Maths = 2
    Replaced = '0-7 before<P> | 7-10 {U+1D450}<P> | 10-13 {U+1D44E}<P> | 13-14 <P>'
    Typed = '0-7 before<P> | 7-10 {U+1D450}<P> | 10-13 {U+1D44E}<P> | 13-15 Z<P>'
    Accepted = '0-7 before<P> | 7-10 {U+1D450}<P> | 10-11 <P>'
    AcceptedMaths = 1
}
$cases.D6 = @{
    Setup = { Set-Body @($align, 'end') @($align) }
    Index = 1; Latex = '\begin{align}c\\d\end{align}'
    Caret = 140; Maths = 2
    Replaced = '0-70 <P>{U+1D450}#(1)<P>{U+1D451}#(2)<P><P> | 70-140 <P>{U+1D44E}#(1)<P>{U+1D44F}#(2)<P><P> | 140-144 end<P>'
    Typed = '0-70 <P>{U+1D450}#(1)<P>{U+1D451}#(2)<P><P> | 70-140 <P>{U+1D44E}#(1)<P>{U+1D44F}#(2)<P><P> | 140-145 Zend<P>'
    Accepted = '0-70 <P>{U+1D450}#(1)<P>{U+1D451}#(2)<P><P> | 70-74 end<P>'
    AcceptedMaths = 1
}
$cases.D7 = @{
    Setup = { Set-Body @('before', $eqA, 'end') @($eqA) }
    Index = 1; Latex = '\[c\]'; Paste = $true
    Caret = 46; Maths = 2
    Replaced = '0-7 before<P> | 7-10 {U+1D450}<P> | 10-46 <P>{U+1D44E}#(1)<P><P> | 46-50 end<P>'
    Typed = '0-7 before<P> | 7-10 {U+1D450}<P> | 10-46 <P>{U+1D44E}#(1)<P><P> | 46-51 Zend<P>'
    Accepted = '0-7 before<P> | 7-10 {U+1D450}<P> | 10-14 end<P>'
    AcceptedMaths = 1
}
$cases.D8 = $cases.D1 + @{ After = 'Reopen' }

# References and logos
$cases.D9 = @{
    Setup = { Set-Body @($labA, '\[y\]', 'end') @($labA, '\[y\]') }
    Index = 2; Latex = '\ref{eq:a}'; Paste = $true
    Caret = 73; Maths = 2
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-77 {U+1D466}<P> | 77-81 end<P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-75 1Z<P> | 75-78 {U+1D466}<P> | 78-82 end<P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-78 end<P>'
    AcceptedMaths = 1
}
$cases.D10 = $cases.D9 + @{
    After = 'Reject'
    Rejected = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-39 {U+1D466}<P> | 39-43 end<P>'
    RejectedMaths = 2
}
$cases.D11 = $cases.D9 + @{ After = 'Undo' }
$cases.D12 = @{
    Setup = { Set-Body @($labA, $labY, 'end') @($labA, $labY) }
    Index = 2; Latex = '\ref{eq:a}'
    Caret = 73; Maths = 2
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-110 <P>{U+1D466}#(2)<P><P> | 110-114 end<P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-75 1Z<P> | 75-111 <P>{U+1D466}#(2)<P><P> | 111-115 end<P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-78 end<P>'
    AcceptedMaths = 1
}
$cases.D13 = @{
    Setup = $cases.D9.Setup
    Index = 2; Latex = '\eqref{eq:a}'; Paste = $true
    Caret = 75; Maths = 2
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-76 (1)<P> | 76-79 {U+1D466}<P> | 79-83 end<P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-77 (1)Z<P> | 77-80 {U+1D466}<P> | 80-84 end<P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-76 (1)<P> | 76-80 end<P>'
    AcceptedMaths = 1
}
$cases.D14 = @{
    Setup = $cases.D9.Setup
    Index = 2; Latex = '\pageref{eq:a}'; Paste = $true
    Caret = 77; Maths = 2
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-78 1<P> | 78-81 {U+1D466}<P> | 81-85 end<P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-78 1<P> | 78-82 end<P>'
    AcceptedMaths = 1
}
$cases.D15 = @{
    Setup = { Set-Body @('\[y\]', 'end') @('\[y\]') }
    Index = 1; Latex = '\TeX'; Paste = $true
    Caret = 3; Maths = 1
    Replaced = '0-4 TEX<P> | 4-7 {U+1D466}<P> | 7-11 end<P>'
    Typed = '0-5 TEXZ<P> | 5-8 {U+1D466}<P> | 8-12 end<P>'
    Accepted = '0-4 TEX<P> | 4-8 end<P>'
    AcceptedMaths = 0
}
$cases.D16 = $cases.D15 + @{ After = 'Undo' }
$cases.D17 = @{
    Setup = { Set-Body @($labA, '\[y\]') @($labA, '\[y\]') }
    Index = 2; Latex = '\ref{eq:a}'; Paste = $true
    Caret = 73; Maths = 2
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-77 {U+1D466}<P> | 77-78 <P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-75 1Z<P> | 75-78 {U+1D466}<P> | 78-79 <P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-75 <P>'
    AcceptedMaths = 1
}
$cases.D18 = $cases.D9 + @{ After = 'Reopen' }

# Table cells
$cases.D19 = @{
    Setup = { Set-Cell '\[a\]' }
    Cell = $true; Latex = '\[c\]'
    Caret = 11; Maths = 2
    Replaced = '0-5 body<P> | 5-8 {U+1D450}<P> | 8-11 {U+1D44E}<P> | 11-12 <P>{U+0007} | 12-13 <P>{U+0007} | 13-14 <P>'
    Typed = '0-5 body<P> | 5-8 {U+1D450}<P> | 8-11 {U+1D44E}<P> | 11-13 Z<P>{U+0007} | 13-14 <P>{U+0007} | 14-15 <P>'
    Accepted = '0-5 body<P> | 5-8 {U+1D450}<P> | 8-9 <P>{U+0007} | 9-10 <P>{U+0007} | 10-11 <P>'
    AcceptedMaths = 1
}
$cases.D20 = @{
    Setup = { Set-Cell '\[a\]' 'text' }
    Cell = $true; Latex = '\[c\]'
    Caret = 11; Maths = 2
    Replaced = '0-5 body<P> | 5-8 {U+1D450}<P> | 8-11 {U+1D44E}<P> | 11-16 tail<P>{U+0007} | 16-17 <P>{U+0007} | 17-18 <P>'
    Typed = '0-5 body<P> | 5-8 {U+1D450}<P> | 8-11 {U+1D44E}<P> | 11-17 Ztail<P>{U+0007} | 17-18 <P>{U+0007} | 18-19 <P>'
    Accepted = '0-5 body<P> | 5-8 {U+1D450}<P> | 8-13 tail<P>{U+0007} | 13-14 <P>{U+0007} | 14-15 <P>'
    AcceptedMaths = 1
}
$cases.D21 = @{
    Setup = { Set-Cell '\[a\]' 'only' }
    Cell = $true; Latex = '\[c\]'
    Caret = 10; Maths = 1
    Replaced = '0-5 body<P> | 5-10 {U+1D450}{U+1D44E}<P> | 10-11 <P>{U+0007} | 11-12 <P>{U+0007} | 12-13 <P>'
    Typed = '0-5 body<P> | 5-10 {U+1D450}{U+1D44E}<P> | 10-12 Z<P>{U+0007} | 12-13 <P>{U+0007} | 13-14 <P>'
    Accepted = '0-5 body<P> | 5-8 {U+1D450}<P> | 8-9 <P>{U+0007} | 9-10 <P>{U+0007} | 10-11 <P>'
    AcceptedMaths = 1
}
$cases.D22 = @{
    Setup = { Set-Cell '\[y\]' }
    Cell = $true; Latex = '\TeX'; Paste = $true
    Caret = 8; Maths = 1
    Replaced = '0-5 body<P> | 5-9 TEX<P> | 9-12 {U+1D466}<P> | 12-13 <P>{U+0007} | 13-14 <P>{U+0007} | 14-15 <P>'
    Typed = '0-5 body<P> | 5-10 TEXZ<P> | 10-13 {U+1D466}<P> | 13-14 <P>{U+0007} | 14-15 <P>{U+0007} | 15-16 <P>'
    Accepted = '0-5 body<P> | 5-9 TEX<P> | 9-10 <P>{U+0007} | 10-11 <P>{U+0007} | 11-12 <P>'
    AcceptedMaths = 0
}
$cases.D23 = @{
    Setup = { Set-Cell '\[y\]' -Label }
    Cell = $true; Latex = '\ref{eq:a}'; Paste = $true
    Caret = 78; Maths = 2
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-41 body<P> | 41-79 1<P> | 79-82 {U+1D466}<P> | 82-83 <P>{U+0007} | 83-84 <P>{U+0007} | 84-85 <P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-41 body<P> | 41-80 1Z<P> | 80-83 {U+1D466}<P> | 83-84 <P>{U+0007} | 84-85 <P>{U+0007} | 85-86 <P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-41 body<P> | 41-79 1<P> | 79-80 <P>{U+0007} | 80-81 <P>{U+0007} | 81-82 <P>'
    AcceptedMaths = 1
}

# Footnotes
$cases.D24 = @{
    Setup = { Set-Note '\[a\]' }
    Note = $true; Latex = '\[c\]'
    Caret = 11; Maths = 0
    Replaced = '0-6 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-11 {U+1D450}<P> | 11-12 <P> | 12-15 {U+1D44E}<P>'
    Typed = '0-6 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-11 {U+1D450}<P> | 11-13 Z<P> | 13-16 {U+1D44E}<P>'
    Accepted = '0-6 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-11 {U+1D450}<P> | 11-12 <P> | 12-13 <P>'
    AcceptedMaths = 0
}
$cases.D25 = @{
    Setup = { Set-Note '\[y\]' -Label }
    Note = $true; Latex = '\ref{eq:a}'; Paste = $true
    Caret = 45; Maths = 1
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-42 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-48 1{U+1D466}<P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-42 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-49 1Z{U+1D466}<P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-42 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-46 1<P>'
    AcceptedMaths = 1
}
$cases.D26 = @{
    Setup = { Set-Note '\[y\]' -Label -Tail }
    Note = $true; Latex = '\ref{eq:a}'; Paste = $true
    Caret = 45; Maths = 1
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-42 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-46 1<P> | 46-49 {U+1D466}<P> | 49-54 tail<P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-42 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-47 1Z<P> | 47-50 {U+1D466}<P> | 50-55 tail<P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-42 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-46 1<P> | 46-51 tail<P>'
    AcceptedMaths = 1
}

# Track Changes off
$cases.D27 = @{
    Setup = $cases.D5.Setup
    Index = 1; Latex = '\[c\]'; Off = $true
    Caret = 10; Maths = 1
    Replaced = '0-7 before<P> | 7-10 {U+1D450}<P> | 10-11 <P>'
    Typed = '0-7 before<P> | 7-10 {U+1D450}<P> | 10-12 Z<P>'
}
$cases.D28 = @{
    Setup = $cases.D1.Setup
    Index = 1; Latex = $eqC; Off = $true
    Caret = 36; Maths = 1
    Replaced = '0-36 <P>{U+1D450}#(1)<P><P> | 36-40 end<P>'
    Typed = '0-36 <P>{U+1D450}#(1)<P><P> | 36-41 Zend<P>'
}
$cases.D29 = @{
    Setup = $cases.D9.Setup
    Index = 2; Latex = '\ref{eq:a}'; Paste = $true; Off = $true
    Caret = 73; Maths = 1
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-78 end<P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-75 1Z<P> | 75-79 end<P>'
}
$cases.D30 = @{
    Setup = $cases.D24.Setup
    Note = $true; Latex = '\[c\]'; Off = $true
    Caret = 11; Maths = 0
    Replaced = '0-6 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-11 {U+1D450}<P> | 11-12 <P>'
    Typed = '0-6 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-11 {U+1D450}<P> | 11-13 Z<P>'
}

# Inline replacements
$cases.D31 = @{
    Setup = { Set-Body @('see $a+b$ here') @('$a+b$') }
    Index = 1; Latex = '$c$'
    Caret = 11; Maths = 1
    Replaced = '0-17 see {U+1D450}{U+1D44E}+{U+1D44F} here<P>'
    Typed = '0-18 see {U+1D450}{U+1D44E}+{U+1D44F}Z here<P>'
    Accepted = '0-12 see {U+1D450} here<P>'
    AcceptedMaths = 1
}
$cases.D32 = @{
    Setup = { Set-Body @($labA, 'see $b$ here') @($labA, '$b$') }
    Index = 2; Latex = '\ref{eq:a}'
    Caret = 77; Maths = 2
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-85 see 1{U+1D44F} here<P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-86 see 1Z{U+1D44F} here<P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-83 see 1 here<P>'
    AcceptedMaths = 1
}
$cases.D33 = @{
    Setup = { Set-Body @('see $y$ here') @('$y$') }
    Index = 1; Latex = '\TeX'; Paste = $true
    Caret = 7; Maths = 1
    Replaced = '0-15 see TEX{U+1D466} here<P>'
    Typed = '0-16 see TEXZ{U+1D466} here<P>'
    Accepted = '0-13 see TEX here<P>'
    AcceptedMaths = 0
}

# Simple Markup (1) and No Markup (0)
$cases.D34 = $cases.D1 + @{ Markup = 1 }
$cases.D35 = $cases.D1 + @{ Markup = 0 }
$cases.D36 = $cases.D9 + @{ Markup = 1 }
$cases.D37 = $cases.D19 + @{ Markup = 1 }
$cases.D38 = $cases.D24 + @{ Markup = 1 }
$cases.D39 = $cases.D25 + @{ Markup = 0 }

# Display conversion before a deleted equation
$cases.D40 = @{
    Setup = { Set-DeletedEquation }
    Convert = $true
    Caret = 3; Maths = 2
    Replaced = '0-3 {U+1D44E}<P> | 3-4 <P> | 4-10 \[a\]<P> | 10-18 {U+1D44F} here<P>'
    Typed = '0-3 {U+1D44E}<P> | 3-5 Z<P> | 5-11 \[a\]<P> | 11-19 {U+1D44F} here<P>'
    Accepted = '0-3 {U+1D44E}<P> | 3-4 <P> | 4-10  here<P>'
    AcceptedMaths = 1
}
$cases.D41 = @{
    Setup = $cases.D40.Setup
    Convert = $true; Off = $true
    Caret = 3; Maths = 2
    Replaced = '0-3 {U+1D44E}<P> | 3-4 <P> | 4-12 {U+1D44F} here<P>'
    Typed = '0-3 {U+1D44E}<P> | 3-5 Z<P> | 5-13 {U+1D44F} here<P>'
    Accepted = '0-3 {U+1D44E}<P> | 3-4 <P> | 4-10  here<P>'
    AcceptedMaths = 1
}

# Inline LaTeX alone in a paragraph or cell
$cases.D42 = @{
    Setup = { Set-Body @($labA, '$y$', 'end') @($labA, '$y$') }
    Index = 2; Latex = '\ref{eq:a}'; Paste = $true
    Caret = 73; Maths = 2
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-77 {U+1D466}<P> | 77-81 end<P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-75 1Z<P> | 75-78 {U+1D466}<P> | 78-82 end<P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-78 end<P>'
    AcceptedMaths = 1
}
$cases.D43 = @{
    Setup = { Set-Body @('$y$', 'end') @('$y$') }
    Index = 1; Latex = '$c$'
    Caret = 2; Maths = 2
    Replaced = '0-3 {U+1D450}<P> | 3-6 {U+1D466}<P> | 6-10 end<P>'
    Typed = '0-4 {U+1D450}Z<P> | 4-7 {U+1D466}<P> | 7-11 end<P>'
    Accepted = '0-3 {U+1D450}<P> | 3-7 end<P>'
    AcceptedMaths = 1
}
$cases.D44 = @{
    Setup = $cases.D42.Setup
    Index = 2; Latex = '\ref{eq:a}'; Paste = $true; Off = $true
    Caret = 73; Maths = 1
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-74 1<P> | 74-78 end<P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-75 1Z<P> | 75-79 end<P>'
}
$cases.D45 = @{
    Setup = $cases.D43.Setup
    Index = 1; Latex = '$c$'; Off = $true
    Caret = 2; Maths = 1
    Replaced = '0-3 {U+1D450}<P> | 3-7 end<P>'
    Typed = '0-4 {U+1D450}Z<P> | 4-8 end<P>'
}
$cases.D46 = @{
    Setup = { Set-Cell '$y$' -Label }
    Cell = $true; Latex = '\ref{eq:a}'; Paste = $true
    Caret = 78; Maths = 2
    Replaced = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-41 body<P> | 41-81 1{U+1D466}<P>{U+0007} | 81-82 <P>{U+0007} | 82-83 <P>'
    Typed = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-41 body<P> | 41-82 1Z{U+1D466}<P>{U+0007} | 82-83 <P>{U+0007} | 83-84 <P>'
    Accepted = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-41 body<P> | 41-79 1<P>{U+0007} | 79-80 <P>{U+0007} | 80-81 <P>'
    AcceptedMaths = 1
}
$cases.D47 = @{
    Setup = { Set-Cell '$y$' }
    Cell = $true; Latex = '$c$'
    Caret = 9; Maths = 1
    Replaced = '0-5 body<P> | 5-10 {U+1D450}{U+1D466}<P>{U+0007} | 10-11 <P>{U+0007} | 11-12 <P>'
    Typed = '0-5 body<P> | 5-11 {U+1D450}{U+1D466}Z<P>{U+0007} | 11-12 <P>{U+0007} | 12-13 <P>'
    Accepted = '0-5 body<P> | 5-8 {U+1D450}<P>{U+0007} | 8-9 <P>{U+0007} | 9-10 <P>'
    AcceptedMaths = 1
}

# Reject All and one undo in cells and notes
$cases.D48 = $cases.D19 + @{
    After = 'Reject'
    Rejected = '0-5 body<P> | 5-8 {U+1D44E}<P> | 8-9 <P>{U+0007} | 9-10 <P>{U+0007} | 10-11 <P>'
    RejectedMaths = 1
}
$cases.D49 = $cases.D19 + @{ After = 'Undo' }
$cases.D50 = $cases.D22 + @{
    After = 'Reject'
    Rejected = '0-5 body<P> | 5-8 {U+1D466}<P> | 8-9 <P>{U+0007} | 9-10 <P>{U+0007} | 10-11 <P>'
    RejectedMaths = 1
}
$cases.D51 = $cases.D22 + @{ After = 'Undo' }
$cases.D52 = $cases.D23 + @{
    After = 'Reject'
    Rejected = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-41 body<P> | 41-44 {U+1D466}<P> | 44-45 <P>{U+0007} | 45-46 <P>{U+0007} | 46-47 <P>'
    RejectedMaths = 2
}
$cases.D53 = $cases.D23 + @{ After = 'Undo' }
$cases.D54 = $cases.D24 + @{
    After = 'Reject'
    Rejected = '0-6 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-11 {U+1D44E}<P>'
    RejectedMaths = 0
}
$cases.D55 = $cases.D24 + @{ After = 'Undo' }
$cases.D56 = $cases.D25 + @{
    After = 'Reject'
    Rejected = '0-36 <P>{U+1D44E}#(1)<P><P> | 36-42 bod{U+0002}y<P> | 0-8 {U+0002} first<P> | 8-11 {U+1D466}<P>'
    RejectedMaths = 1
}
$cases.D57 = $cases.D25 + @{ After = 'Undo' }

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = $script:HarnessConvert.DeclaringType.Assembly
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    # The harness sets English in Word. The editor entry points run in PowerShell.
    $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($false))
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        $reopenPath = $null
        $doc = $script:HarnessWord.Documents.Add()
        $originalMarkup = $doc.ActiveWindow.View.RevisionsFilter.Markup
        try { Test-Case $cases[$name] }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally {
            Close-TestDocument
            if ($reopenPath -and (Test-Path -LiteralPath $reopenPath)) { Remove-Item -LiteralPath $reopenPath }
        }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
