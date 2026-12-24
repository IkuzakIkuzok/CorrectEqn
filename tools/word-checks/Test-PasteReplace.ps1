<#
.SYNOPSIS
Checks Paste LaTeX over a selected equation in hidden Word (20261224-paste-replace-equation).
Close Word first and use a test automation build. E20 and E22 are code reviews.
.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-PasteReplace.ps1 -Configuration Release -Case E3,E8
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$a = [char]::ConvertFromUtf32(0x1D44E)
$b = [char]::ConvertFromUtf32(0x1D44F)
$c = [char]::ConvertFromUtf32(0x1D450)
$x = [char]::ConvertFromUtf32(0x1D465)
$y = [char]::ConvertFromUtf32(0x1D466)
$sum = "$a+$b"
$square = "`r$c`r2`r"
$numbered = '\begin{equation}a\label{eq:a}\end{equation}'
$numberA = "`r$a#(1)`r"
$numberC = "`r$c#(1)`r"
$marker = "$([char]0x27E8)here$([char]0x27E9)"

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) {
        throw "$what expected [$(Format-StoryText $expected)], got [$(Format-StoryText $actual)]"
    }
}

function Get-Equations($story) {
    $items = foreach ($math in $story.OMaths) {
        $r = $math.Range
        "$($r.Start)-$($r.End)/$($math.Type)[$($r.Text)]"
    }
    return $items -join ' '
}

function Test-Story($story, [string]$text, [int]$paragraphs, [string]$equations) {
    Test-Equal $story.Text $text 'story text'
    Test-Equal $story.Paragraphs.Count $paragraphs 'paragraphs'
    Test-Equal (Get-Equations $story) $equations 'equations (start-end/type[text])'
}

function Get-Snapshot {
    $parts = @($doc.Content.Text, $doc.Content.Paragraphs.Count, (Get-Equations $doc.Content))
    foreach ($revision in $doc.Revisions) {
        $r = $revision.Range
        $parts += "revision $($revision.Type) $($r.Start)-$($r.End)[$($r.Text)]"
    }
    foreach ($bookmark in $doc.Bookmarks) {
        $r = $bookmark.Range
        $parts += "bookmark $($bookmark.Name) $($r.Start)-$($r.End)"
    }
    foreach ($comment in $doc.Comments) {
        $r = $comment.Scope
        $parts += "comment [$($comment.Range.Text)] $($r.Start)-$($r.End)[$($r.Text)]"
    }
    foreach ($field in $doc.Fields) { $parts += "field [$($field.Code.Text)][$($field.Result.Text)]" }
    return $parts -join "`n"
}

# Invoke-Paste selects the range in its own story before calling Paste.
function Test-Paste($range, [string]$latex, [string]$refusal = '') {
    if ($refusal) { $before = Get-Snapshot }
    $messages = @(Invoke-Paste $range $latex)
    $expected = if ($refusal) { "CorrectEqn: $refusal" } else { '' }
    Test-Equal ($messages -join ' | ') $expected "messages for [$latex]"
    Test-Equal $script:HarnessPasteResult (!$refusal) "Paste result for [$latex]"
    if ($refusal) { Test-Equal (Get-Snapshot) $before 'document after refusal' }
}

function Set-Inline([string]$prefix = 'p ', [string]$suffix = ' q', [switch]$Track) {
    $doc.Content.Text = $prefix + $suffix
    if ($Track) { $doc.TrackRevisions = $true }
    $start = $prefix.Length
    Test-Paste $doc.Range($start, $start) '$a+b$'
    Test-Story $doc.Content "$prefix$sum$suffix`r" 1 "$start-$($start + 5)/1[$sum]"
}

function Set-Alone([string]$latex = '\[a+b\]') {
    $doc.Content.Text = "before`r`rafter"
    Test-Paste $doc.Range(7, 7) $latex
    $paragraph = $doc.Paragraphs.Item(2).Range
    Test-Equal $paragraph.Start 7 'paragraph start'
    if ($latex -eq $numbered) {
        Test-Story $doc.Content "before`r$numberA`rafter`r" 3 "7-42/0[$numberA]"
        Test-Equal $paragraph.End 43 'numbered paragraph end'
        Test-Label
    }
    else {
        Test-Story $doc.Content "before`r$sum`rafter`r" 3 "7-12/0[$sum]"
        Test-Equal $paragraph.End 13 'paragraph end'
    }
}

function Test-Label {
    Test-Equal $doc.Bookmarks.Count 1 'bookmarks'
    $label = $doc.Bookmarks.Item('CEq_eq_ca').Range
    Test-Equal $label.Start 12 'bookmark start'
    Test-Equal $label.End 40 'bookmark end'
}

function Test-Undo([string]$before) {
    [void]$doc.Undo(1)
    Test-Equal (Get-Snapshot) $before 'document after one Undo'
}

function Test-AloneReplacement($range, [string]$latex) {
    $before = Get-Snapshot
    Test-Paste $range $latex
    Test-Story $doc.Content "before`r$c`rafter`r" 3 "7-9/0[$c]"
    if ($latex -eq '\[c\]') {
        Test-Equal $script:HarnessWord.Selection.Start 10 'caret start'
        Test-Equal $script:HarnessWord.Selection.End 10 'caret end'
    }
    Test-Undo $before
}

function Test-Table([string]$math) {
    Test-Story $doc.Content "$math`r`a`r`a`r`a`r" 4 "0-$($math.Length)/0[$math]"
    Test-Equal $doc.Tables.Count 1 'tables'
    $table = $doc.Tables.Item(1)
    Test-Equal $table.Rows.Count 1 'rows'
    Test-Equal $table.Columns.Count 2 'columns'
    Test-Equal $table.Cell(1, 1).Range.Text "$math`r`a" 'first cell'
    Test-Equal $table.Cell(1, 2).Range.Text "`r`a" 'other cell'
}

function Test-EditorOpening($refusal, $text, [bool]$restored) {
    $equation = $doc.OMaths.Item(1)
    $equation.Range.Select()
    $arguments = [object[]]@($equation, $conditions, $null, $false)
    Test-Equal ($readEquation.Invoke($null, $arguments)) $refusal 'ReadEquation refusal'
    Test-Equal $arguments[3] $restored 'restored'
    Test-Equal $arguments[2] $text 'editor text'
}

$cases = [ordered]@{
    E1 = {
        Set-Inline
        $before = Get-Snapshot
        Test-Paste $doc.OMaths.Item(1).Range '$c^2$'
        Test-Story $doc.Content "p $square q`r" 1 "2-8/1[$square]"
        Test-Undo $before
    }
    E2 = {
        Set-Inline -Suffix ''
        Test-Paste $doc.OMaths.Item(1).Range '\[c\]' ("To paste a display equation, place the cursor in an empty paragraph or select the whole paragraph. / \[" + $marker + 'c\]')
    }
    E3 = {
        Set-Alone
        Test-AloneReplacement $doc.Paragraphs.Item(2).Range '\[c\]'
    }
    E4 = {
        Set-Alone
        Test-AloneReplacement $doc.OMaths.Item(1).Range '$c$'
    }
    E5 = {
        Set-Alone '$a+b$'
        Test-AloneReplacement $doc.Paragraphs.Item(2).Range '$c$'
    }
    E6 = {
        Set-Alone $numbered
        $before = Get-Snapshot
        Test-Paste $doc.Paragraphs.Item(2).Range '\begin{equation}c\label{eq:a}\end{equation}'
        Test-Story $doc.Content "before`r$numberC`rafter`r" 3 "7-42/0[$numberC]"
        Test-Label
        Test-Undo $before
    }
    E7 = {
        Set-Alone $numbered
        $end = $doc.Content.End - 1
        Test-Paste $doc.Range($end, $end) '\eqref{eq:a}'
        Test-Story $doc.Content "before`r$numberA`rafter(1)`r" 3 "7-42/0[$numberA]"
        Test-Paste $doc.Paragraphs.Item(2).Range '\[c\]' 'Cannot replace: the label eq:a is referenced in the document.'
    }
    E8 = {
        $null = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        Test-Paste $doc.Range(0, 0) '$a+b$'
        Test-Table $sum
        foreach ($target in 'Paragraph', 'Cell') {
            $range = $doc.Tables.Item(1).Cell(1, 1).Range
            if ($target -eq 'Paragraph') { $range = $range.Paragraphs.Item(1).Range }
            Test-Equal $range.Start 0 "$target start"
            Test-Equal $range.End 6 "$target end"
            Test-Paste $range '$c$'
            Test-Table $c
            [void]$doc.Undo(1)
            Test-Table $sum
        }
    }
    E9 = {
        $doc.Content.Text = 'anchor'
        $box = $doc.Shapes.AddTextbox(1, 100, 100, 200, 60, $doc.Paragraphs.Item(1).Range)
        $story = $box.TextFrame.TextRange
        $story.Text = "x`r`ry"
        $at = $story.Duplicate
        $at.SetRange(2, 2)
        Test-Paste $at '\[a\]'
        Test-Story $box.TextFrame.TextRange "x`r$a`ry`r" 3 "2-4/0[$a]"
        $paragraph = $box.TextFrame.TextRange.Paragraphs.Item(2).Range
        Test-Equal $paragraph.Start 2 'text box paragraph start'
        Test-Equal $paragraph.End 5 'text box paragraph end'
        Test-Paste $paragraph '\[c\]'
        Test-Story $box.TextFrame.TextRange "x`r$c`ry`r" 3 "2-4/0[$c]"
        Test-Equal $doc.Content.Text "anchor`r" 'main story'
        [void]$doc.Undo(1)
        Test-Story $box.TextFrame.TextRange "x`r$a`ry`r" 3 "2-4/0[$a]"
    }
    E10 = {
        Set-Inline
        Test-Paste $doc.Range(1, 8) '$c$' 'Select text only.'
    }
    E11 = {
        Set-Inline
        Test-Paste $doc.Range(3, 3) '$c$' 'Cannot paste inside an equation or a field.'
    }
    E12 = {
        Set-Inline
        Test-Paste $doc.Range(2, 4) '$c$' 'Select text only.'
    }
    E13 = {
        Set-Inline -Track
        Test-Equal $doc.Revisions.Count 1 'setup revisions'
        Test-Equal $doc.Revisions.Item(1).Type 1 'tracked insertion'
        Test-Paste $doc.OMaths.Item(1).Range '$c$' 'Equations with tracked changes cannot be replaced by pasting.'
    }
    E14 = {
        Set-Inline
        $before = Get-Snapshot
        $doc.TrackRevisions = $true
        Test-Paste $doc.OMaths.Item(1).Range '$c$'
        # Word includes both revisions in the equation range.
        Test-Story $doc.Content "p $c$sum q`r" 1 "2-9/1[$c$sum]"
        Test-Equal $doc.Revisions.Count 2 'revisions'
        $inserted = $doc.Revisions.Item(1)
        Test-Equal $inserted.Type 1 'insertion'
        Test-Equal $inserted.Range.Start 2 'insertion start'
        Test-Equal $inserted.Range.End 4 'insertion end'
        Test-Equal $inserted.Range.Text $c 'inserted text'
        $deleted = $doc.Revisions.Item(2)
        Test-Equal $deleted.Type 2 'deletion'
        Test-Equal $deleted.Range.Text $sum 'deleted text'
        $doc.TrackRevisions = $false
        Test-Undo $before
        Test-Equal $doc.Revisions.Count 0 'revisions after undo'
    }
    E15 = {
        Set-Inline -Prefix 'see p '
        $null = $doc.Comments.Add($doc.Range(6, 11), 'note')
        Test-Paste $doc.OMaths.Item(1).Range '$c$' 'Equations with comments cannot be replaced by pasting.'
    }
    E16 = {
        Set-Inline -Prefix 'see p '
        $comment = $doc.Comments.Add($doc.Range(0, 3), 'note')
        $commentText = $comment.Range.Text
        Test-Paste $doc.OMaths.Item(1).Range '$c$'
        Test-Story $doc.Content "see p $c q`r" 1 "6-8/1[$c]"
        Test-Equal $doc.Comments.Count 1 'comments'
        Test-Equal $doc.Comments.Item(1).Scope.Text 'see' 'comment scope'
        Test-Equal $doc.Comments.Item(1).Range.Text $commentText 'comment text'
    }
    E17 = {
        Set-Alone $numbered
        $doc.Content.InsertAfter("`rp  q")
        $at = $doc.Paragraphs.Last.Range.Start + 2
        Test-Paste $doc.Range($at, $at) '$x$'
        Test-Story $doc.Content "before`r$numberA`rafter`rp $x q`r" 4 "7-42/0[$numberA] 51-53/1[$x]"
        Test-Paste $doc.OMaths.Item(2).Range '\eqref{eq:a}'
        Test-Story $doc.Content "before`r$numberA`rafter`rp (1) q`r" 4 "7-42/0[$numberA]"
        Test-Equal $doc.Fields.Count 2 'fields'
        Test-Equal $doc.Fields.Item(1).Code.Text ' SEQ Equation \* ARABIC ' 'number field'
        Test-Equal $doc.Fields.Item(2).Code.Text ' REF CEq_eq_ca \h \* CHARFORMAT ' 'reference field'
    }
    E18 = {
        Set-Alone
        Test-Paste $doc.Paragraphs.Item(2).Range '\[c\]'
        Test-Story $doc.Content "before`r$c`rafter`r" 3 "7-9/0[$c]"
        $script:HarnessWord.Selection.TypeText('z')
        Test-Story $doc.Content "before`r$c`rzafter`r" 3 "7-9/0[$c]"
        $path = [string](Join-Path $env:TEMP "CorrectEqn-$([guid]::NewGuid()).docx")
        try {
            $doc.SaveAs2($path, 16)
            Close-HarnessDocument $doc
            $reopened = $script:HarnessWord.Documents.Open($path)
            try { Test-Story $reopened.Content "before`r$c`rzafter`r" 3 "7-9/0[$c]" }
            finally { Close-HarnessDocument $reopened }
        }
        finally {
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
        }
    }
    E19 = {
        $doc.Content.Text = 'ab cd'
        $doc.Range(2, 2).Select()
        $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
        try {
            $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, 'x  +y', $false, $conditions)
            Test-Equal ($insert.Invoke($null, $arguments)) $true 'editor insertion'
            Test-Story $doc.Content "ab$x+$y cd`r" 1 "2-7/1[$x+$y]"
            Test-EditorOpening $null 'x  +y' $true
            Test-Paste $doc.OMaths.Item(1).Range 'x  +y'
            Test-Story $doc.Content "ab$x+$y cd`r" 1 "2-7/1[$x+$y]"
            Test-EditorOpening $null 'x+y' $false
        }
        finally {
            $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
        }
    }
    E21 = {
        $doc.Content.Text = 'p ^ q'
        $null = $doc.OMaths.Add($doc.Range(2, 3))
        Test-Story $doc.Content "p ^ q`r" 1 '2-3/1[^]'
        Test-EditorOpening 'This equation cannot be written as LaTeX (U+005E in m:t).' $null $false
        $before = Get-Snapshot
        Test-Paste $doc.OMaths.Item(1).Range '$c$'
        Test-Story $doc.Content "p $c q`r" 1 "2-4/1[$c]"
        Test-Undo $before
    }
}

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (!$Case) { $Case = @($cases.Keys) }
foreach ($id in $Case) {
    if (!$cases.Contains($id)) { throw "Unknown case $id" }
}
$failed = 0
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = $script:HarnessConvert.DeclaringType.Assembly
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    # The harness sets English in Word. The editor entry points run in PowerShell.
    $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($false))
    $conditions = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0].Invoke(
        @($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
    $readEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    foreach ($id in $Case) {
        Write-Output "== $id"
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $doc.TrackRevisions = $false
            & $cases[$id]
        }
        catch {
            $failed++
            Write-Output "  FAIL: $($_.Exception.Message) $($_.ScriptStackTrace)"
        }
        finally {
            foreach ($open in @($script:HarnessWord.Documents)) {
                $open.TrackRevisions = $false
                Close-HarnessDocument $open
            }
        }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $failed failures"
if ($failed) { exit 1 }
