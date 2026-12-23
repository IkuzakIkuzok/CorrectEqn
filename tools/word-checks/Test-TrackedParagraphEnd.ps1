<#
.SYNOPSIS
Checks insertions at a paragraph's end with Track Changes on (spec 20261224-tracked-paragraph-end, T1-T13)
in a hidden Word. Close Word first. The conversion harness answers the add-in's message boxes automatically.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-TrackedParagraphEnd.ps1 -Configuration Release -Case T2,T7
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

# Character, Font.Size, Position, Spacing, then the run's w:position and w:spacing.
$tex = @('T 10.5 0 -1.75 0 -35', 'E 10.5 -2 -1.3 -4 -26', 'X 10.5 0 0 0 0')
$latex = @('L 10.5 0 -3.8 0 -76', 'A 7.5 2 -1.6 4 -32') + $tex

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [string]::Equals("$actual", "$expected")) {
        $script:failures += "$($what): [$(Format-StoryText "$actual")], expected [$(Format-StoryText "$expected")]"
    }
}

function Get-Slice($story, [int]$start, [int]$length = 0) {
    $range = $story.Duplicate
    $range.SetRange($start, $start + $length)
    return , $range
}

function Test-Letters($story, [int]$start, [string[]]$expected) {
    for ($i = 0; $i -lt $expected.Count; $i++) {
        $letter = Get-Slice $story ($start + $i) 1
        # Never read WordOpenXML of a space, even when the insertion is misplaced.
        if ($letter.Text -cne $expected[$i].Substring(0, 1)) {
            Test-Equal $letter.Text $expected[$i].Substring(0, 1) "letter $i"
            continue
        }
        $font = $letter.Font
        $xml = [xml]$letter.WordOpenXML
        $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable)
        $ns.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
        $run = $xml.SelectSingleNode('//w:body//w:r[w:t]', $ns)
        if (!$run) { throw "No text run for [$($letter.Text)] at $($letter.Start)." }
        $position = [int]$run.SelectSingleNode('w:rPr/w:position/@w:val', $ns).Value
        $spacing = [int]$run.SelectSingleNode('w:rPr/w:spacing/@w:val', $ns).Value
        Test-Equal "$($letter.Text) $($font.Size) $($font.Position) $($font.Spacing) $position $spacing" $expected[$i] "letter $i"
    }
}

$x = [char]::ConvertFromUtf32(0x1D465)
$y = [char]::ConvertFromUtf32(0x1D466)

# Reacquire the target after every edit. A note's own range excludes its reference and final mark.
function Get-Target($doc, [string]$kind) {
    switch ($kind) {
        'Main'     { return , $doc.Content }
        'Header'   { return , $doc.Sections.Item(1).Headers.Item(1).Range }
        'TextBox'  { return , $doc.Shapes.Item(1).TextFrame.TextRange }
        'Footnote' { return , $doc.Footnotes.Item(1).Range }
        'Endnote'  { return , $doc.Endnotes.Item(1).Range }
    }
}

function Get-Revisions($story) {
    foreach ($revision in $story.Revisions) { "$($revision.Type) [$($revision.Range.Text)]" }
}

function Test-Revisions($story, [string[]]$expected) {
    Test-Equal ((Get-Revisions $story | Sort-Object) -join ', ') (($expected | Sort-Object) -join ', ') 'revisions'
}

function Get-Snapshot($doc, [string]$kind, [switch]$Saved) {
    # Include the whole story so undo and save also check note boundaries and any following note.
    $story = (Get-Target $doc $kind).Duplicate
    $null = $story.Expand(6) # wdStory
    $parts = @("text [$($story.Text)]", "math $($story.OMaths.Count)")
    $parts += @(Get-Revisions $story)
    if (!$Saved) {
        $parts += @("tracking $($doc.TrackRevisions)", "paragraphs $($story.Paragraphs.Count)")
        foreach ($field in $story.Fields) {
            $parts += "field $($field.Type) [$($field.Code.Text)]=[$($field.Result.Text)]"
        }
    }
    return $parts -join '|'
}

function Test-Conversion($range) {
    $messages = Invoke-Conversion $range
    if ($messages) { throw "Conversion failed: $($messages -join ' | ')" }
}

function Set-NumberedEquation($doc, [string]$following = 'anchor') {
    $first = '\begin{equation}x\label{eq:a}\end{equation}'
    $doc.Content.Text = "$first`r$following"
    Test-Conversion (Get-Slice $doc.Content 0 $first.Length)
    Test-Equal $doc.Bookmarks.Exists('CEq_eq_ca') $true 'initial bookmark for eq:a'
}

function Set-Note($doc, [switch]$Endnote, [switch]$Two) {
    Set-NumberedEquation $doc 'anchor two'
    $anchor = $doc.Paragraphs.Item(2).Range
    if ($Two) {
        $later = $doc.Footnotes.Add((Get-Slice $anchor ($anchor.End - 1)))
        $later.Range.Text = 'later'
    }
    $at = Get-Slice $anchor ($anchor.Start + 6)
    if ($Endnote) { $note = $doc.Endnotes.Add($at) }
    else { $note = $doc.Footnotes.Add($at) }
    $note.Range.Text = 'see '
}

function Set-InlineEquation($doc, [string]$kind) {
    Set-NumberedEquation $doc
    $anchor = $doc.Paragraphs.Item(2).Range
    switch ($kind) {
        'Header'   { $doc.Sections.Item(1).Headers.Item(1).Range.Text = 'see $x$' }
        'TextBox'  {
            $shape = $doc.Shapes.AddTextbox(1, 300, 60, 120, 40, $anchor)
            $shape.TextFrame.TextRange.Text = 'see $x$'
        }
        'Footnote' {
            $note = $doc.Footnotes.Add((Get-Slice $anchor ($anchor.End - 1)))
            $note.Range.Text = 'see $x$'
        }
    }
    $target = Get-Target $doc $kind
    Test-Conversion (Get-Slice $target ($target.Start + 4) 3)
    $target = Get-Target $doc $kind
    Test-Equal $target.OMaths.Count 1 'initial equations'
    return $target.OMaths.Item(1).Range.End
}

function Test-Paste($story, [int]$at, [string]$command) {
    $messages = Invoke-Paste (Get-Slice $story $at) $command
    Test-Equal $script:HarnessPasteResult $true 'paste result'
    Test-Equal ($messages -join ' | ') '' 'paste messages'
}

function Test-Saved($doc, [string]$kind, [int]$at, [string]$after, [string]$expected) {
    # Repeat the paste after both undos so saving cannot affect the undo check.
    Test-Paste (Get-Target $doc $kind) $at '$y$'
    Test-Equal (Get-Snapshot $doc $kind) $after 'before saving'
    $folder = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-TrackedParagraphEnd-' + [guid]::NewGuid().ToString('N'))
    $path = Join-Path $folder 'paste.docx'
    $null = New-Item -ItemType Directory -Path $folder
    try {
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $reopened = $script:HarnessWord.Documents.Open([string]$path)
        try { Test-Equal (Get-Snapshot $reopened $kind -Saved) $expected 'after reopening' }
        finally { $reopened.Close([ref]0) }
    }
    finally {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
        [IO.Directory]::Delete($folder)
    }
}

function Test-Insertion($doc, [string]$kind, [int]$at, [string]$left, [string]$right,
                        [string]$command = '$y$', [string]$result = $y, [string[]]$otherRevisions = @(),
                        [string[]]$letters, [switch]$Save, [switch]$DeletedMark, [int]$notes = 1) {
    $doc.TrackRevisions = $true
    $target = Get-Target $doc $kind
    Test-Equal $target.Text "$left$right" 'before paste'
    if ($DeletedMark) { Test-Revisions $target @("2 [`r]") }
    else { Test-Equal $target.Revisions.Count 0 'initial revisions' }
    $paragraphs = $target.Paragraphs.Count
    $maths = $target.OMaths.Count
    $fields = $target.Fields.Count
    $before = Get-Snapshot $doc $kind
    Test-Paste $target $at $command
    $after = Get-Snapshot $doc $kind
    if ($Save) { $savedState = Get-Snapshot $doc $kind -Saved }
    $target = Get-Target $doc $kind
    Test-Equal $doc.TrackRevisions $true 'tracking after paste'
    Test-Equal $target.Text "$left$result$right" 'after paste'
    Test-Equal $target.Paragraphs.Count $paragraphs 'paragraph count'
    Test-Revisions $target (@("1 [$result]") + $otherRevisions)
    if ($kind -in @('Footnote', 'Endnote')) {
        if ($kind -eq 'Footnote') { Test-Equal $doc.Footnotes.Count $notes 'footnote count' }
        else { Test-Equal $doc.Endnotes.Count $notes 'endnote count' }
        if ($notes -eq 2) {
            $later = $doc.Footnotes.Item(2).Range
            Test-Equal $later.Text 'later' 'second note'
            Test-Equal $later.Revisions.Count 0 'second note revisions'
        }
        Test-Equal $target.Paragraphs.Count 1 'note paragraphs'
        $whole = $target.Duplicate
        $null = $whole.Expand(6) # wdStory
        Test-Revisions $whole (@("1 [$result]") + $otherRevisions)
    }

    $caret = $at + $result.Length
    if ($command -ceq '$y$') {
        $maths++
        $math = $target.OMaths.Item($maths).Range
        Test-Equal $math.Text $y 'inserted equation'
        Test-Equal $math.Start $at 'equation start'
        Test-Equal $math.End $caret 'equation end'
    }
    elseif ($letters) {
        Test-Letters $target $at $letters
    }
    else {
        $fields++
        $field = $target.Fields.Item($fields)
        Test-Equal $field.Code.Text ' REF CEq_eq_ca \h \* CHARFORMAT ' 'field code'
        Test-Equal $field.Result.Text '1' 'field result'
        Test-Equal $field.Result.OMaths.Count 0 'math zones in field result'
        # The field end mark occupies one position after the result.
        $caret = $field.Result.End + 1
        if ($result -eq '(1)') { $caret++ }
    }
    Test-Equal $target.OMaths.Count $maths 'equation count'
    Test-Equal $target.Fields.Count $fields 'field count'
    if ($command -cne '$y$') {
        $inserted = Get-Slice $target $at ($caret - $at)
        Test-Equal $inserted.Text $result 'inserted text'
        Test-Equal $inserted.OMaths.Count 0 'math zones in inserted text'
    }

    $script:HarnessWord.Selection.TypeText('Z')
    $target = Get-Target $doc $kind
    Test-Equal $target.Text "$left$($result)Z$right" 'after typing Z'
    $typed = Get-Slice $target $caret 1
    Test-Equal $typed.Text 'Z' 'character at caret'
    Test-Equal $typed.OMaths.Count 0 'math zones in Z'
    $null = $doc.Undo(1)
    Test-Equal (Get-Snapshot $doc $kind) $after 'after undoing Z'
    $null = $doc.Undo(1)
    Test-Equal (Get-Snapshot $doc $kind) $before 'after undoing paste'
    if ($Save) { Test-Saved $doc $kind $at $after $savedState }
}

$cases = [ordered]@{
    T1 = {
        $doc.Content.Text = "anchor`rsee `rnext"
        Test-Equal $doc.Paragraphs.Count 3 'initial paragraphs'
        Test-Insertion $doc Main ($doc.Paragraphs.Item(2).Range.End - 1) "anchor`rsee " "`rnext`r" -Save
    }
    T2 = {
        $doc.Content.Text = 'anchor'
        $doc.Sections.Item(1).Headers.Item(1).Range.Text = 'see '
        $header = Get-Target $doc Header
        Test-Equal $header.Paragraphs.Count 1 'initial paragraphs'
        Test-Insertion $doc Header ($header.End - 1) 'see ' "`r" -Save
    }
    T3 = {
        $doc.Content.Text = 'anchor'
        $shape = $doc.Shapes.AddTextbox(1, 300, 60, 120, 40, $doc.Paragraphs.Item(1).Range)
        $shape.TextFrame.TextRange.Text = 'see '
        $box = Get-Target $doc TextBox
        Test-Equal $box.Paragraphs.Count 1 'initial paragraphs'
        Test-Insertion $doc TextBox ($box.End - 1) 'see ' "`r"
    }
    T4 = {
        $at = Set-InlineEquation $doc TextBox
        Test-Insertion $doc TextBox $at "see $x" "`r" '\ref{eq:a}' '1' @('3 [1]')
    }
    T5 = {
        $at = Set-InlineEquation $doc Header
        Test-Insertion $doc Header $at "see $x" "`r" '\LaTeX' 'LATEX' @('3 [L]', '3 [A]', '3 [T]', '3 [E]') -Letters $latex
    }
    T6 = {
        Set-NumberedEquation $doc
        $doc.Content.InsertParagraphAfter()
        $doc.Paragraphs.Item(3).Range.InsertBefore('\[x\]')
        Test-Conversion (Get-Slice $doc.Content $doc.Paragraphs.Item(3).Range.Start 5)
        Test-Equal $doc.Paragraphs.Count 4 'display with trailing paragraph'
        Test-Equal $doc.OMaths.Count 2 'initial equations'
        $left = $doc.Paragraphs.Item(1).Range.Text + "anchor`r$x"
        Test-Insertion $doc Main $doc.OMaths.Item(2).Range.End $left "`r`r" '\eqref{eq:a}' '(1)' @('3 [1]')
    }
    T7 = {
        Set-Note $doc
        Test-Insertion $doc Footnote $doc.Footnotes.Item(1).Range.End 'see ' '' -Save
    }
    T8 = {
        Set-Note $doc -Two
        Test-Insertion $doc Footnote $doc.Footnotes.Item(1).Range.End 'see ' '' -Notes 2
    }
    T9 = {
        Set-Note $doc -Endnote
        Test-Insertion $doc Endnote $doc.Endnotes.Item(1).Range.End 'see ' ''
    }
    T10 = {
        $at = Set-InlineEquation $doc Footnote
        Test-Insertion $doc Footnote $at "see $x" '' '\TeX' 'TEX' @('3 [T]', '3 [E]') -Letters $tex
    }
    T11 = {
        Set-NumberedEquation $doc "see `rnext"
        $at = $doc.Paragraphs.Item(2).Range.End - 1
        $doc.TrackRevisions = $true
        $mark = Get-Slice $doc.Content $at 1
        $mark.Text = ''
        $left = $doc.Paragraphs.Item(1).Range.Text + 'see '
        # The view determines whether the already deleted mark appears in Range.Text.
        $right = $doc.Content.Text.Substring($left.Length)
        Test-Insertion $doc Main $at $left $right -DeletedMark -OtherRevisions @("2 [`r]")
    }
    T12 = {
        $doc.Content.Text = 'anchor'
        $doc.Sections.Item(1).Headers.Item(1).Range.Text = 'see $x$'
        $header = Get-Target $doc Header
        $doc.TrackRevisions = $true
        Test-Conversion (Get-Slice $header ($header.Start + 4) 3)
        Test-Revisions (Get-Target $doc Header) @("1 [$x`r]", ('2 [$x$' + "`r]"))
    }
    T13 = {
        $doc.Content.Text = "anchor`r`rnext"
        $doc.TrackRevisions = $true
        Test-Paste $doc.Content $doc.Paragraphs.Item(2).Range.Start '\[y\]'
        Test-Revisions $doc.Content @("1 [$y`r]", "2 [`r]")
    }
}

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        try {
            $doc = $script:HarnessWord.Documents.Add()
            $doc.TrackRevisions = $false
            & $cases[$name]
        }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { foreach ($open in @($script:HarnessWord.Documents)) { $open.Close([ref]0) } }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
