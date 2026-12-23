<#
.SYNOPSIS
Checks references and TeX logos pasted next to equations (spec 20261224-insert-after-math, P1-P18)
in a hidden Word. Close Word first. The conversion harness answers the add-in's message boxes automatically.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-PasteAfterMath.ps1 -Configuration Release -Case P2,P5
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

# Reacquire the story after each edit. A table belongs to the main story.
function Get-Story($doc, [string]$kind) {
    switch ($kind) {
        'Footnote' { return , $doc.Footnotes.Item(1).Range }
        'Header'   { return , $doc.Sections.Item(1).Headers.Item(1).Range }
        'TextBox'  { return , $doc.Shapes.Item(1).TextFrame.TextRange }
        default    { return , $doc.Content }
    }
}

function Get-Revisions($story) {
    foreach ($revision in $story.Revisions) { "$($revision.Type) [$($revision.Range.Text)]" }
}

function Get-Snapshot($doc, $story) {
    $parts = @("tracking $($doc.TrackRevisions)", "text [$($story.Text)]", "math $($story.OMaths.Count)", "paragraphs $($story.Paragraphs.Count)")
    foreach ($field in $story.Fields) {
        $parts += "field $($field.Type) [$($field.Code.Text)]=[$($field.Result.Text)]"
    }
    $parts += @(Get-Revisions $story)
    return $parts -join "|"
}

function Set-UpDocument($doc, [string]$kind, [string]$target, [string]$source, [bool]$bold) {
    $doc.ActiveWindow.View.Type = 3 # print layout
    $doc.TrackRevisions = $false
    $first = '\begin{equation}x\label{eq:a}\end{equation}'
    $doc.Content.Text = "$first`ranchor"
    $messages = Invoke-Conversion (Get-Slice $doc.Content 0 $first.Length)
    if ($messages) { throw "Conversion of eq:a failed: $($messages -join ' | ')" }
    Test-Equal $doc.Bookmarks.Exists('CEq_eq_ca') $true 'initial bookmark for eq:a'
    Test-Equal $doc.Paragraphs.Item(2).Range.Text "anchor`r" 'anchor paragraph'
    switch ($kind) {
        'Main' {
            $doc.Content.InsertParagraphAfter()
            $doc.Paragraphs.Item($doc.Paragraphs.Count).Range.InsertBefore($target)
            $range = $doc.Paragraphs.Item($doc.Paragraphs.Count).Range
        }
        'Footnote' {
            $anchor = $doc.Paragraphs.Item(2).Range
            $note = $doc.Footnotes.Add((Get-Slice $anchor ($anchor.End - 1)))
            $note.Range.Text = $target
            $range = $note.Range
        }
        'Header' {
            $doc.Sections.Item(1).Headers.Item(1).Range.Text = $target
            $range = Get-Story $doc $kind
        }
        'TextBox' {
            $shape = $doc.Shapes.AddTextbox(1, 300, 60, 120, 40, $doc.Paragraphs.Item(2).Range)
            $shape.TextFrame.TextRange.Text = $target
            $range = $shape.TextFrame.TextRange
        }
        'Cell' {
            $doc.Content.InsertParagraphAfter()
            $table = $doc.Tables.Add($doc.Paragraphs.Item($doc.Paragraphs.Count).Range, 1, 2)
            $table.Cell(1, 1).Range.Text = $target
            $table.Cell(1, 2).Range.Text = 'z'
            $range = $table.Cell(1, 1).Range
        }
    }
    if ($bold) { $range.Font.Bold = -1 }
    $offset = $range.Text.IndexOf($source, [StringComparison]::Ordinal)
    if ($offset -lt 0) { throw "Missing $source in $kind." }
    $messages = Invoke-Conversion (Get-Slice $range ($range.Start + $offset) $source.Length)
    if ($messages) { throw "Conversion of $source failed: $($messages -join ' | ')" }
}

function Test-StoryText($doc, $story, [string]$kind, [string]$expected, [string]$when) {
    if ($kind -eq 'Cell') {
        Test-Equal $doc.Tables.Item(1).Cell(1, 1).Range.Text "$expected`r`a" "$when cell (1,1)"
        Test-Equal $doc.Tables.Item(1).Cell(1, 2).Range.Text "z`r`a" "$when cell (1,2)"
    }
    else { Test-Equal $story.Text $expected "$when story text" }
}

function Test-Paste($story, [int]$at, [string]$command) {
    $messages = Invoke-Paste (Get-Slice $story $at) $command
    Test-Equal $script:HarnessPasteResult $true 'paste result'
    Test-Equal ($messages -join ' | ') '' 'paste messages'
}

function Test-Saved($doc, [int]$at, [string]$command, [string]$after, [string[]]$letters) {
    # Repeat the paste after both undos so saving cannot affect the undo check.
    Test-Paste $doc.Content $at $command
    Test-Equal (Get-Snapshot $doc $doc.Content) $after 'before saving'
    $folder = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-PasteAfterMath-' + [guid]::NewGuid().ToString('N'))
    $path = Join-Path $folder 'paste.docx'
    $null = New-Item -ItemType Directory -Path $folder
    try {
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $reopened = $script:HarnessWord.Documents.Open([string]$path)
        try {
            Test-Equal (Get-Snapshot $reopened $reopened.Content) $after 'after reopening'
            if ($letters) { Test-Letters $reopened.Content $at $letters }
        }
        finally { $reopened.Close([ref]0) }
    }
    finally {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
        [IO.Directory]::Delete($folder)
    }
}

function Test-Insertion($doc, [string]$command, [string]$result, [string]$kind = 'Main', [string]$tail = ' here',
                        [string]$source = '$x$', [string[]]$letters, [string[]]$revisions,
                        [switch]$AtStart, [switch]$Bold, [switch]$Save) {
    $lead = 'see '
    if ($source -eq '\[x\]') { $lead = '' }
    Set-UpDocument $doc $kind "$lead$source$tail" $source ([bool]$Bold)
    if ($revisions) { $doc.TrackRevisions = $true }

    $story = Get-Story $doc $kind
    $mathCount = $story.OMaths.Count
    $paragraphs = $story.Paragraphs.Count
    $fields = $story.Fields.Count
    $main = $kind -in @('Main', 'Cell')
    Test-Equal $mathCount $(if ($main) { 2 } else { 1 }) 'initial equations'
    Test-Equal $fields $(if ($main) { 1 } else { 0 }) 'initial fields'
    Test-Equal $story.Revisions.Count 0 'initial revisions'
    # Save values, since Word moves the equation range as the document changes.
    $math = $story.OMaths.Item($mathCount).Range
    $start = $math.Start
    $end = $math.End
    $text = $math.Text
    if ($source -eq '$f''$') {
        Test-Equal $text ([char]::ConvertFromUtf32(0x1D453) + [char]0x2032) 'italic f and prime'
    }
    $left = $lead
    $right = $tail
    if ($kind -eq 'Main') {
        $left = $doc.Paragraphs.Item(1).Range.Text + "anchor`r" + $left
        if ($source -eq '\[x\]') {
            Test-Equal $paragraphs 4 'display with trailing paragraph'
            $right += "`r"
        }
    }
    if ($kind -notin @('Cell', 'Footnote')) { $right += "`r" }
    Test-StoryText $doc $story $kind "$left$text$right" 'before paste'
    if ($AtStart) { $at = $start; $right = $text + $right }
    else { $at = $end; $left += $text }

    $before = Get-Snapshot $doc $story
    Test-Paste $story $at $command
    $story = Get-Story $doc $kind
    $after = Get-Snapshot $doc $story
    Test-StoryText $doc $story $kind "$left$result$right" 'after paste'
    Test-Equal $story.OMaths.Count $mathCount 'equation count'
    Test-Equal $story.Paragraphs.Count $paragraphs 'paragraph count'
    $math = $story.OMaths.Item($mathCount).Range
    Test-Equal $math.Text $text 'equation text'
    if (!$AtStart) {
        Test-Equal $math.Start $start 'equation start'
        Test-Equal $math.End $end 'equation end'
    }
    if ($letters) {
        Test-Equal $story.Fields.Count $fields 'fields after logo'
        $caret = $at + $result.Length
        Test-Letters $story $at $letters
    }
    else {
        Test-Equal $story.Fields.Count ($fields + 1) 'fields after reference'
        $field = $story.Fields.Item($fields + 1)
        if ($command -ceq '\pageref{eq:a}') {
            Test-Equal $field.Code.Text ' PAGEREF CEq_eq_ca \h \* CHARFORMAT ' 'field code'
        }
        else { Test-Equal $field.Code.Text ' REF CEq_eq_ca \h \* CHARFORMAT ' 'field code' }
        Test-Equal $field.Result.Text '1' 'field result'
        Test-Equal $field.Result.OMaths.Count 0 'math zones in field result'
        # The field end mark occupies one position after the result.
        $caret = $field.Result.End + 1
        if ($result -eq '(1)') { $caret++ }
        if ($AtStart) {
            Test-Equal ($end - $start) 2 'initial equation length'
            Test-Equal ($math.End - $math.Start) 2 'shifted equation length'
            Test-Equal $math.Start ($field.Result.End + 2) 'equation after field end mark and parenthesis'
        }
        if ($Bold) {
            Test-Equal $field.Result.Font.Bold 0 'field result bold'
            $see = Get-Slice $story $doc.Paragraphs.Item(3).Range.Start 3
            Test-Equal $see.Text 'see' 'bold prefix'
            Test-Equal $see.Font.Bold -1 'prefix bold'
        }
    }
    $inserted = Get-Slice $story $at ($caret - $at)
    Test-Equal $inserted.Text $result 'inserted text'
    Test-Equal $inserted.OMaths.Count 0 'math zones in inserted text'
    if ($kind -eq 'Footnote') {
        Test-Equal $doc.Footnotes.Count 1 'footnote count'
        Test-Equal $story.Paragraphs.Count 1 'footnote paragraphs'
    }
    if ($revisions) {
        Test-Equal $doc.TrackRevisions $true 'tracking after paste'
        Test-Equal ((Get-Revisions $story | Sort-Object) -join ', ') (($revisions | Sort-Object) -join ', ') 'revisions'
    }

    $script:HarnessWord.Selection.TypeText('Z')
    $story = Get-Story $doc $kind
    Test-StoryText $doc $story $kind "$left$($result)Z$right" 'after typing Z'
    $typed = Get-Slice $story $caret 1
    Test-Equal $typed.Text 'Z' 'character at caret'
    Test-Equal $typed.OMaths.Count 0 'math zones in Z'
    $null = $doc.Undo(1)
    Test-Equal (Get-Snapshot $doc (Get-Story $doc $kind)) $after 'after undoing Z'
    $null = $doc.Undo(1)
    Test-Equal (Get-Snapshot $doc (Get-Story $doc $kind)) $before 'after undoing paste'
    if ($revisions) { Test-Equal $doc.TrackRevisions $true 'tracking after undo' }
    if ($Save) { Test-Saved $doc $at $command $after $letters }
}

$cases = [ordered]@{
    P1 = { Test-Insertion $doc '\ref{eq:a}' '1' }
    P2 = { Test-Insertion $doc '\eqref{eq:a}' '(1)' -Save }
    P3 = { Test-Insertion $doc '\pageref{eq:a}' '1' }
    P4 = { Test-Insertion $doc '\TeX' 'TEX' -Letters $tex }
    P5 = { Test-Insertion $doc '\LaTeX' 'LATEX' -Letters $latex -Save }
    P6 = { Test-Insertion $doc '\eqref{eq:a}' '(1)' -Tail 'here' }
    P7 = { Test-Insertion $doc '\ref{eq:a}' '1' -Tail '' }
    P8 = { Test-Insertion $doc '\eqref{eq:a}' '(1)' -Source '$f''$' }
    P9 = { Test-Insertion $doc '\ref{eq:a}' '1' -Kind Cell -Tail '' }
    P10 = { Test-Insertion $doc '\eqref{eq:a}' '(1)' -Kind Footnote }
    P11 = { Test-Insertion $doc '\TeX' 'TEX' -Kind Footnote -Tail '' -Letters $tex }
    P12 = { Test-Insertion $doc '\LaTeX' 'LATEX' -Kind Header -Letters $latex }
    P13 = { Test-Insertion $doc '\ref{eq:a}' '1' -Kind TextBox -Tail '' }
    P14 = { Test-Insertion $doc '\eqref{eq:a}' '(1)' -Revisions @('1 [(1)]', '3 [1]') }
    P15 = { Test-Insertion $doc '\LaTeX' 'LATEX' -Letters $latex -Revisions @('1 [LATEX]', '3 [L]', '3 [A]', '3 [T]', '3 [E]') }
    P16 = { Test-Insertion $doc '\ref{eq:a}' '1' -Source '\[x\]' -Tail '' }
    P17 = { Test-Insertion $doc '\eqref{eq:a}' '(1)' -AtStart }
    P18 = { Test-Insertion $doc '\eqref{eq:a}' '(1)' -Bold }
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
