<#
.SYNOPSIS
Converts LaTeX in every kind of Word story with the built add-in, reports what happened, and checks it against the
expected results of spec 20261212-story-support (section 7).

.DESCRIPTION
For each story (main text, footnote, endnote, text box, header, footer, comment, and variants with a sibling story
of the same type) and each case (inline, display, numbered, reference, error), builds a new document in a hidden
Word, converts with the add-in's real code (tools/harness/ConversionHarness.ps1), and prints one block per case: messages
shown, the story text before and after, every other story that changed, the equations, the selection, whether
one undo restores every story, and whether the result survives saving as .docx and reopening. Each deviation from the expected result is printed as a FAIL line; the last line
counts them, and the exit code is 1 when there is any.
Word must not be running. Message boxes the add-in shows are answered automatically and may flash on screen.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Debug
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Story Footnote -Case Reference
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Story = @(),
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$body = 'Body text.'
$longBody = 'Body text that is long enough to cover the positions of the other stories.'
$mainEquation = '\begin{equation}\label{eq:m} z \end{equation}'

# Each case: the story's paragraphs, the LaTeX to convert, whether to start from a caret instead of a selection, and
# the expected outcome (Expect; ExpectInNotes for footnotes, endnotes and comments, ExpectOutside for every other
# non-main story, when they differ). Outcomes:
#   Inline, Display (caret at the start of the existing next paragraph), DisplayAdded (a new empty paragraph after the
#   equation takes the caret), Reference (`see (1) here`, caret after `)`), Refused:<message part>.
$numbersOnlyInMain = 'Refused:Automatic equation numbers can only be used in the main text'
$wholeParagraph = 'Refused:Select the whole paragraph'
$numbered = '\begin{equation}\label{eq:s} y \end{equation}'
$cases = [ordered]@{
    InlineSelected  = @{ Lines = @('see $x^2$ here'); Target = '$x^2$'; Expect = 'Inline' }
    InlineCaret     = @{ Lines = @('see $x^2$ here'); Target = '$x^2$'; Caret = 2; Expect = 'Inline' }
    InlineAtEnd     = @{ Lines = @('see $x^2$'); Target = '$x^2$'; Expect = 'Inline' }
    # An equation already right after the target: the caret must land after the converted one, not after this one.
    # The source is much longer than its equation, so a wrongly measured story length shows up here.
    InlineBeforeEquation = @{ Lines = @('see $\alpha+\beta+\gamma+\delta$ and $y$ end'); Target = '$\alpha+\beta+\gamma+\delta$'; PreConvert = '$y$'; Expect = 'Inline' }
    # A note's or comment's first paragraph starts with its reference mark, so a display equation there is refused.
    DisplayWithNext = @{ Lines = @('\[a+b\]', 'next'); Target = '\[a+b\]'; Expect = 'Display'; ExpectInNotes = $wholeParagraph }
    DisplayLast     = @{ Lines = @('intro', '\[a+b\]'); Target = '\[a+b\]'; Expect = 'DisplayAdded' }
    DisplayMiddle   = @{ Lines = @('intro', '\[a+b\]', 'next'); Target = '\[a+b\]'; Expect = 'Display' }
    Numbered        = @{ Lines = @($numbered, 'next'); Target = $numbered; Expect = 'Display'; ExpectInNotes = $wholeParagraph; ExpectOutside = $numbersOnlyInMain }
    NumberedSecond  = @{ Lines = @('intro', $numbered, 'next'); Target = $numbered; Expect = 'Display'; ExpectInNotes = $numbersOnlyInMain; ExpectOutside = $numbersOnlyInMain }
    # With (1) already in the main text.
    NumberedAfterMain = @{ Lines = @('intro', $numbered, 'next'); Target = $numbered; MainEquation = 'First'; Expect = 'Display'; ExpectInNotes = $numbersOnlyInMain; ExpectOutside = $numbersOnlyInMain }
    # A tagged, labeled equation, then a reference to it from the main text.
    Tagged          = @{ Lines = @('intro', '\[ y \tag{A}\label{eq:t} \]', 'next'); Target = '\[ y \tag{A}\label{eq:t} \]'; Expect = 'Display'; MainReference = '\eqref{eq:t}'; MainReferenceShows = '(' + [char]::ConvertFromUtf32(0x1D434) + ')' } # (A) in math italic, as the tag shows
    Reference       = @{ Lines = @('see \eqref{eq:m} here'); Target = '\eqref{eq:m}'; MainEquation = 'First'; Expect = 'Reference' }
    PageReference   = @{ Lines = @('see \pageref{eq:m} here'); Target = '\pageref{eq:m}'; MainEquation = 'First'; Expect = 'Reference'; Page = $true }
    # Plain main text at the positions the reference has in its own story: shows whether the main text is written to.
    ReferenceAfterText = @{ Lines = @('see \eqref{eq:m} here'); Target = '\eqref{eq:m}'; MainEquation = 'Last'; Expect = 'Reference' }
    # Then a new numbered equation before eq:m in the main text: the story's reference must follow to (2).
    # Labels are bookmarks, which Word keeps for the whole document: a label of the main text is taken everywhere.
    LabelTaken      = @{ Lines = @('intro', '\[ y \tag{B}\label{eq:m} \]', 'next'); Target = '\[ y \tag{B}\label{eq:m} \]'; MainEquation = 'First'; Expect = 'Refused:Label already used: eq:m' }
    ReferenceRenumbered = @{ Lines = @('see \eqref{eq:m} here'); Target = '\eqref{eq:m}'; MainEquation = 'First'; Expect = 'Reference'; Renumber = $true }
    Error           = @{ Lines = @('see $\foo$ here'); Target = '$\foo$'; Expect = 'Refused:Unsupported command' }
    # At the end of the story's last paragraph: in a footnote or endnote, InsertXML there put the result outside the
    # note, and it was lost on saving (spec E11).
    TaggedLast      = @{ Lines = @('intro', '\[ y \tag{A}\label{eq:t} \]'); Target = '\[ y \tag{A}\label{eq:t} \]'; Expect = 'DisplayAdded'; MainReference = '\eqref{eq:t}'; MainReferenceShows = '(' + [char]::ConvertFromUtf32(0x1D434) + ')' }
    ReferenceAtEnd  = @{ Lines = @('see \eqref{eq:m}'); Target = '\eqref{eq:m}'; MainEquation = 'First'; Expect = 'Reference'; AtEnd = $true }
    ErrorAtEnd      = @{ Lines = @('see $\foo$'); Target = '$\foo$'; Expect = 'Refused:Unsupported command' }
    # The harness answers No to the approximation question.
    ApproxDeclinedAtEnd = @{ Lines = @('see $a\shortmid b$'); Target = '$a\shortmid b$'; Expect = 'Refused:answered No' }
}
if (-not $Case) { $Case = @($cases.Keys) }

# The story kinds. A kind ending in 2 (and HeaderLinked, HeaderFirstPage) has a sibling of the same story type with
# its own text, so a conversion that addresses the wrong instance of the story shows up as a change to the sibling.
$allKinds = @('Main', 'Footnote', 'Footnote2', 'Endnote', 'Endnote2', 'TextBox', 'TextBox2', 'Header', 'Header2',
    'HeaderLinked', 'HeaderFirstPage', 'Footer', 'Footer2', 'Comment', 'Comment2')
$sibling = 'Sibling text.'

function New-StoryDocument([string]$kind, [string[]]$lines, [string]$mainEquation, [string]$mainReference) {
    $word = $script:HarnessWord
    $doc = $word.Documents.Add()
    $doc.ActiveWindow.View.Type = 3 # print layout, so headers, footers and comments can take a selection
    $main = switch ($mainEquation) {
        'First' { @($script:mainEquation, $script:body) }
        'Last' { @($script:longBody, $script:mainEquation) }
        default { @($script:body) }
    }
    # The reference goes before the case's lines, so that the case's last line stays the last paragraph.
    if ($mainReference) { $main = @($main) + "see $mainReference here" }
    if ($kind -eq 'Main') { $main = @($main) + $lines }
    $doc.Content.Text = $main -join "`r"
    if ($mainEquation) {
        $first = $doc.Paragraphs.Item($(if ($mainEquation -eq 'Last') { 2 } else { 1 })).Range
        $messages = Invoke-Conversion $doc.Range($first.Start, $first.End - 1)
        if ($messages) { Write-Output "  setup messages: $($messages -join ' | ')" }
    }
    $text = $lines -join "`r"
    $end = $doc.Content.End - 1
    $bodyStart = $doc.Paragraphs.Item($(if ($mainEquation -eq 'First') { 2 } else { 1 })).Range.Start
    if ($kind -in 'Header2', 'HeaderLinked', 'Footer2') {
        # A second section on a new page: its header and footer are separate stories unless linked to the previous.
        $doc.Range($end, $end).InsertBreak(2) # wdSectionBreakNextPage
        $doc.Range($doc.Content.End - 1, $doc.Content.End - 1).InsertAfter('Second section.')
        $end = $doc.Content.End - 1
    }
    switch ($kind) {
        'Main' { }
        'Footnote' { $null = $doc.Footnotes.Add($doc.Range($end, $end)); $doc.Footnotes.Item(1).Range.Text = $text }
        'Footnote2' {
            $null = $doc.Footnotes.Add($doc.Range(4, 4)); $null = $doc.Footnotes.Add($doc.Range($end + 1, $end + 1))
            $doc.Footnotes.Item(1).Range.Text = $text; $doc.Footnotes.Item(2).Range.Text = $script:sibling
        }
        'Endnote' { $null = $doc.Endnotes.Add($doc.Range($end, $end)); $doc.Endnotes.Item(1).Range.Text = $text }
        'Endnote2' {
            $null = $doc.Endnotes.Add($doc.Range(4, 4)); $null = $doc.Endnotes.Add($doc.Range($end + 1, $end + 1))
            $doc.Endnotes.Item(1).Range.Text = $text; $doc.Endnotes.Item(2).Range.Text = $script:sibling
        }
        'TextBox' { $shape = $doc.Shapes.AddTextbox(1, 100, 100, 300, 150); $shape.TextFrame.TextRange.Text = $text }
        'TextBox2' {
            $first = $doc.Shapes.AddTextbox(1, 100, 100, 300, 100); $first.TextFrame.TextRange.Text = $script:sibling
            $second = $doc.Shapes.AddTextbox(1, 100, 300, 300, 150); $second.TextFrame.TextRange.Text = $text
        }
        'Header' { $doc.Sections.Item(1).Headers.Item(1).Range.Text = $text }
        'Header2' {
            $doc.Sections.Item(1).Headers.Item(1).Range.Text = $script:sibling
            $doc.Sections.Item(2).Headers.Item(1).LinkToPrevious = $false
            $doc.Sections.Item(2).Headers.Item(1).Range.Text = $text
        }
        # Converted through section 2, whose header is the same story as section 1's.
        'HeaderLinked' { $doc.Sections.Item(1).Headers.Item(1).Range.Text = $text }
        'HeaderFirstPage' {
            $doc.PageSetup.DifferentFirstPageHeaderFooter = -1
            $doc.Sections.Item(1).Headers.Item(1).Range.Text = $script:sibling
            $doc.Sections.Item(1).Headers.Item(2).Range.Text = $text # wdHeaderFooterFirstPage
        }
        'Footer' { $doc.Sections.Item(1).Footers.Item(1).Range.Text = $text }
        'Footer2' {
            $doc.Sections.Item(1).Footers.Item(1).Range.Text = $script:sibling
            $doc.Sections.Item(2).Footers.Item(1).LinkToPrevious = $false
            $doc.Sections.Item(2).Footers.Item(1).Range.Text = $text
        }
        # Anchored on the plain body paragraph, not on the main equation.
        'Comment' { $null = $doc.Comments.Add($doc.Range($bodyStart, $bodyStart + 4), $text) }
        'Comment2' {
            $null = $doc.Comments.Add($doc.Range($bodyStart, $bodyStart + 4), $text)
            $null = $doc.Comments.Add($doc.Range($bodyStart + 5, $bodyStart + 9), $script:sibling)
        }
    }
    return $doc
}

# The range holding the case's text. Returned wrapped in a one-element array: PowerShell would otherwise enumerate
# a Word Range on output.
function Get-StoryRange($doc, [string]$kind) {
    switch ($kind) {
        'Main' { return , $doc.StoryRanges.Item(1) }
        { $_ -in 'Footnote', 'Footnote2' } { return , (Get-NoteRange $doc.Footnotes) }
        { $_ -in 'Endnote', 'Endnote2' } { return , (Get-NoteRange $doc.Endnotes) }
        'TextBox' { return , $doc.Shapes.Item(1).TextFrame.TextRange }
        'TextBox2' { return , $doc.Shapes.Item(2).TextFrame.TextRange }
        'Header' { return , $doc.Sections.Item(1).Headers.Item(1).Range }
        'Header2' { return , $doc.Sections.Item(2).Headers.Item(1).Range }
        'HeaderLinked' { return , $doc.Sections.Item(2).Headers.Item(1).Range }
        'HeaderFirstPage' { return , $doc.Sections.Item(1).Headers.Item(2).Range }
        'Footer' { return , $doc.Sections.Item(1).Footers.Item(1).Range }
        'Footer2' { return , $doc.Sections.Item(2).Footers.Item(1).Range }
        { $_ -in 'Comment', 'Comment2' } { return , (Get-NoteRange $doc.Comments) }
    }
}

# The first note or comment: from its start to the paragraph holding the sibling's text, or to the end of the story.
# After an edit, Word's Footnote/Comment ranges can be wrong (one note's equation reported in the next note's range),
# and a collapsed range kept at the sibling's start is moved by the edit, so the end is found by the sibling's text.
function Get-NoteRange($notes) {
    $range = $notes.Item(1).Range.Duplicate
    $null = $range.Expand(6) # wdStory
    $start = $range.Start
    $end = $range.End
    $sibling = $range.Duplicate
    if ($sibling.Find.Execute($script:sibling)) { $end = $sibling.Paragraphs.Item(1).Range.Start }
    $range.SetRange($start, $end)
    return , $range
}

# Text of every story in the document, every instance included (NextStoryRange), keyed by type and instance.
function Get-AllStories($doc) {
    $result = [ordered]@{}
    $pairs = Invoke-InWord 'AllStories' @($doc)
    for ($i = 0; $i -lt $pairs.Length; $i += 2) {
        $result[[string]$pairs[$i]] = $pairs[$i + 1]
    }
    return $result
}

function Compare-Stories($before, $after) {
    $changed = @()
    foreach ($key in @($before.Keys) + @($after.Keys | Where-Object { -not $before.Contains($_) })) {
        if ($before[$key] -ne $after[$key]) { $changed += "$key [$(Format-StoryText $before[$key])] -> [$(Format-StoryText $after[$key])]" }
    }
    return $changed
}

# Compares the content of two story snapshots of different documents: per story type, the texts of its non-empty
# instances in sorted order. Saving and reopening adds or drops empty stories (separators, empty headers) and can
# reorder text boxes; neither is a change of content.
function Compare-Contents($before, $after) {
    $changed = @()
    $types = @($before.Keys) + @($after.Keys) | ForEach-Object { $_.Split('.')[0] } | Sort-Object -Unique
    foreach ($type in $types) {
        $old = Get-TypeContent $before $type
        $new = Get-TypeContent $after $type
        if ($old -ne $new) { $changed += "story type $type [$(Format-StoryText $old)] -> [$(Format-StoryText $new)]" }
    }
    return $changed
}

# The texts of a story type's instances that hold more than control characters and spaces (separator stories hold
# only control characters), sorted and joined.
function Get-TypeContent($snapshot, [string]$type) {
    $texts = @($snapshot.Keys | Where-Object { $_.Split('.')[0] -eq $type } | ForEach-Object { [string]$snapshot[$_] } |
            Where-Object { ($_ -replace '[\x00-\x20]', '') -ne '' } | Sort-Object)
    return ($texts -join ' || ')
}

# CorrectEqn's reference fields in every story: code and result.
function Get-References($doc) {
    return [string](Invoke-InWord 'References' @($doc))
}

# Saves the document as .docx, opens a copy, and returns what differs (spec A13): story texts, the equations of the
# converted note and its sibling, bookmarks, reference fields.
function Test-Persisted($doc, [string]$kind) {
    $stories = Get-AllStories $doc
    $bookmarks = @($doc.Bookmarks | ForEach-Object { $_.Name }) -join ','
    $references = Get-References $doc
    $equations = (Get-StoryRange $doc $kind).OMaths.Count
    $saved = Join-Path $script:persistFolder 'case.docx'
    $copy = Join-Path $script:persistFolder 'copy.docx'
    $doc.SaveAs2([string]$saved, 16) # wdFormatXMLDocument
    Copy-Item $saved $copy -Force
    $reopened = $script:HarnessWord.Documents.Open([string]$copy)
    $lost = @()
    try {
        foreach ($change in (Compare-Contents $stories (Get-AllStories $reopened))) { $lost += "after reopening: $change" }
        if ((@($reopened.Bookmarks | ForEach-Object { $_.Name }) -join ',') -ne $bookmarks) { $lost += 'after reopening: bookmarks differ' }
        if ((Get-References $reopened) -ne $references) { $lost += "after reopening: reference fields differ [$(Get-References $reopened)] vs [$references]" }
        # Not $notes = $(if ...): the subexpression would enumerate the collection.
        $notes = $null
        if ($kind -like 'Footnote*') { $notes = $reopened.Footnotes }
        elseif ($kind -like 'Endnote*') { $notes = $reopened.Endnotes }
        if ($null -ne $notes) {
            # Each note's own range is reliable in a freshly opened document.
            $inNote = $notes.Item(1).Range.OMaths.Count
            if ($inNote -ne $equations) { $lost += "after reopening: $inNote equations in the converted note, expected $equations" }
            if ($notes.Count -ge 2 -and $notes.Item(2).Range.OMaths.Count -ne 0) { $lost += 'after reopening: an equation is in the sibling note' }
        }
    }
    finally { $reopened.Close([ref]0) }
    return $lost
}

function Get-Equations($story) {
    $items = @()
    $count = $story.OMaths.Count
    for ($i = 1; $i -le $count; $i++) {
        $math = $story.OMaths.Item($i)
        $items += "{0}:[{1}]" -f $(if ($math.Type -eq 0) { 'display' } else { 'inline' }), (Format-StoryText $math.Range.Text)
    }
    if (-not $items) { return '(none)' }
    return $items -join ' '
}

if (-not $Story) { $Story = $allKinds }
$caseCount = 0
$persistFolder = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqnStoryCheck'
$null = New-Item -ItemType Directory -Force $persistFolder
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($kind in $Story) {
        foreach ($name in $Case) {
            $spec = $cases[$name]
            Write-Output "== $kind / $name"
            $expect = $spec.Expect
            if ($kind -ne 'Main' -and $spec.ExpectOutside) { $expect = $spec.ExpectOutside }
            if ($kind -match '^(Footnote|Endnote)' -and $spec.ExpectInNotes) { $expect = $spec.ExpectInNotes }
            if ($kind -like 'Comment*') { $expect = 'Refused:Conversion is not available in comments' }
            $failures = @()
            $doc = New-StoryDocument $kind $spec.Lines ([string]$spec.MainEquation) ([string]$spec.MainReference)
            try {
                if ($spec.PreConvert) {
                    $pre = (Get-StoryRange $doc $kind).Duplicate
                    if (-not $pre.Find.Execute($spec.PreConvert.Replace('^', '^^'))) { throw "Not found: $($spec.PreConvert)" }
                    $messages = Invoke-Conversion $pre
                    if ($messages) { Write-Output "  setup messages: $($messages -join ' | ')" }
                }
                $storiesBefore = Get-AllStories $doc
                # The whole story the case's text is in: the object's own range (Footnotes(1).Range etc.) can miss
                # paragraphs added after it. Not from a function: PowerShell enumerates a Range a function returns.
                # Not $story either: PowerShell names ignore case, and $Story is the [string[]] parameter.
                $whole = (Get-StoryRange $doc $kind).Duplicate
                $null = $whole.Expand(6) # wdStory
                $storyBefore = $whole.Text
                $paragraphsBefore = $whole.Paragraphs.Count
                # Find, not an index into Text: the text of an equation does not match its document positions.
                $target = (Get-StoryRange $doc $kind).Duplicate
                if (-not $target.Find.Execute($spec.Target.Replace('^', '^^'))) { throw "Target not found: $($spec.Target)" }
                if ($spec.Caret) { $target.SetRange($target.Start + $spec.Caret, $target.Start + $spec.Caret) }
                Write-Output "  target:       story $($target.StoryType), $($target.Start)-$($target.End) [$(Format-StoryText $target.Text)]"

                $messages = Invoke-Conversion $target

                # The whole story the case's text is in: the object's own range (Footnotes(1).Range etc.) can miss
                # paragraphs added after it. Not from a function: PowerShell enumerates a Range a function returns.
                # Not $story either: PowerShell names ignore case, and $Story is the [string[]] parameter.
                $whole = (Get-StoryRange $doc $kind).Duplicate
                $null = $whole.Expand(6) # wdStory
                $storyAfter = $whole.Text
                $storiesAfter = Get-AllStories $doc
                # Every changed story except the case's own one (the only one whose text was the case's text).
                $others = foreach ($key in $storiesBefore.Keys) {
                    if ($storiesBefore[$key] -ne $storyBefore) { Compare-Stories ([ordered]@{ $key = $storiesBefore[$key] }) ([ordered]@{ $key = $storiesAfter[$key] }) }
                }
                $selection = $script:HarnessWord.Selection
                Write-Output "  messages:     $(if ($messages) { $messages -join ' | ' } else { '(none)' })"
                Write-Output "  story before: $(Format-StoryText $storyBefore) ($paragraphsBefore paragraphs)"
                Write-Output "  story after:  $(Format-StoryText $storyAfter) ($($whole.Paragraphs.Count) paragraphs)"
                Write-Output "  other stories changed: $(if ($others) { $others -join ' | ' } else { 'none' })"
                Write-Output "  equations:    $(Get-Equations $whole)"
                # The note, comment, text box, header or footer itself, not only its story (notes and comments share one).
                $container = (Get-StoryRange $doc $kind).Duplicate
                Write-Output "  selection:    story $($selection.StoryType), $($selection.Start)-$($selection.End), in this story $($selection.Range.InRange($whole)), in this $($kind -replace '\d$', '') $($selection.Range.InRange($container))"

                # Checks shared by every outcome.
                if ($others) { $failures += 'another story changed' }
                if ($expect -like 'Refused:*') {
                    $wanted = $expect.Substring('Refused:'.Length)
                    if (-not ($messages | Where-Object { $_ -like "*$wanted*" })) { $failures += "expected the message '$wanted'" }
                    if (Compare-Stories $storiesBefore $storiesAfter) { $failures += 'the document changed' }
                }
                else {
                    if ($messages) { $failures += 'unexpected message' }
                    if ($selection.Start -ne $selection.End) { $failures += 'selection not collapsed' }
                    if (-not $selection.Range.InRange($container)) { $failures += 'caret outside the converted note/comment/box/header' }
                    $paragraphsExpected = $paragraphsBefore + $(if ($expect -eq 'DisplayAdded') { 1 } else { 0 })
                    if ($whole.Paragraphs.Count -ne $paragraphsExpected) { $failures += "paragraphs $($whole.Paragraphs.Count), expected $paragraphsExpected" }
                    $caret = $selection.Start
                    # The converted equation: the last one that starts before the caret (an equation set up before it,
                    # such as eq:m in the main text or $y$ after it, is not).
                    $math = $null
                    for ($i = 1; $i -le $container.OMaths.Count; $i++) {
                        if ($container.OMaths.Item($i).Range.Start -lt $caret) { $math = $container.OMaths.Item($i) }
                    }
                    if ($expect -ne 'Reference' -and $null -eq $math) { $failures += 'no equation before the caret'; $expect = 'none' }
                    switch ($expect) {
                        'Inline' {
                            if ($math.Type -ne 1) { $failures += 'not an inline equation' }
                            if ($caret -ne $math.Range.End) { $failures += "caret $caret, expected $($math.Range.End) (right after the equation)" }
                        }
                        { $_ -in 'Display', 'DisplayAdded' } {
                            if ($math.Type -ne 0) { $failures += 'not a display equation' }
                            $paragraphEnd = $math.Range.Paragraphs.Item(1).Range.End
                            if ($caret -ne $paragraphEnd) { $failures += "caret $caret, expected $paragraphEnd (start of the next paragraph)" }
                            $next = $selection.Paragraphs.Item(1).Range.Text
                            $nextExpected = $(if ($expect -eq 'Display') { "next`r" } else { "`r" })
                            if ($next -ne $nextExpected) { $failures += "caret paragraph [$(Format-StoryText $next)], expected [$(Format-StoryText $nextExpected)]" }
                            if ($kind -eq 'Main' -and $name -like 'Numbered*') {
                                $number = $(if ($spec.MainEquation -eq 'First') { '(2)' } else { '(1)' })
                                if (-not $math.Range.Text.Contains($number)) { $failures += "number is not $number" }
                            }
                            if ($name -eq 'Tagged' -and -not $math.Range.Text.Contains('(')) { $failures += 'tag missing' }
                        }
                        'Reference' {
                            if ($spec.AtEnd) {
                                $paragraphEnd = $selection.Paragraphs.Item(1).Range.End - 1
                                if ($caret -ne $paragraphEnd) { $failures += "caret $caret, expected $paragraphEnd (end of the paragraph, after the reference)" }
                                if (-not $container.Text.Contains('see (1)')) { $failures += 'reference does not show (1)' }
                            }
                            else {
                                $here = $container.Duplicate
                                if (-not $here.Find.Execute(' here')) { $failures += 'text after the reference missing' }
                                elseif ($caret -ne $here.Start) { $failures += "caret $caret, expected $($here.Start) (right after the reference)" }
                                $shown = if ($spec.Page) { '1' } else { '(1)' }
                                if (-not $container.Text.Contains("see $shown here")) { $failures += "reference does not show $shown" }
                            }
                            if ($spec.Page) {
                                $pages = @($container.Fields | Where-Object { $_.Type -eq 37 }) # wdFieldPageRef
                                if ($pages.Count -ne 1) { $failures += "PAGEREF fields: $($pages.Count), expected 1" }
                                elseif ($pages[0].Code.Text -cne ' PAGEREF CEq_eq_cm \h \* CHARFORMAT ' -or $pages[0].Result.Text -cne '1') {
                                    $failures += "unexpected PAGEREF [$($pages[0].Code.Text)] showing [$($pages[0].Result.Text)]"
                                }
                            }
                            else {
                                $references = @($container.Fields | Where-Object { $_.Type -eq 3 }).Count # wdFieldRef
                                if ($references -ne 1) { $failures += "REF fields: $references, expected 1" }
                            }
                        }
                    }
                }

                if (-not (Compare-Stories $storiesBefore $storiesAfter)) {
                    # Undoing here would undo the setup instead.
                    Write-Output "  one undo restores: (document unchanged)"
                }
                else {
                    $null = $doc.Undo(1)
                    $left = Compare-Stories $storiesBefore (Get-AllStories $doc)
                    Write-Output "  one undo restores: $(if ($left) { 'False -> ' + ($left -join ' | ') } else { 'True' })"
                    if ($left) { $failures += 'one undo does not restore every story' }
                    $null = $doc.Redo(1)
                    if (Compare-Stories $storiesAfter (Get-AllStories $doc)) { $failures += 'redo does not give the conversion back (follow-up skipped)' }
                    elseif ($spec.MainReference) {
                        $reference = $doc.StoryRanges.Item(1).Duplicate
                        if (-not $reference.Find.Execute($spec.MainReference)) { throw "Not found: $($spec.MainReference)" }
                        $followUp = Invoke-Conversion $reference
                        $mainText = $doc.StoryRanges.Item(1).Text
                        Write-Output "  main reference: $(if ($followUp) { $followUp -join ' | ' } else { '(none)' }) -> $(Format-StoryText $mainText)"
                        if ($followUp -or -not $mainText.Contains("see $($spec.MainReferenceShows) here")) { $failures += "main-text reference does not show $($spec.MainReferenceShows)" }
                    }
                    elseif ($spec.Renumber) {
                        # A new first paragraph: inserting at position 0 would go into eq:m.
                        $doc.Paragraphs.Item(1).Range.InsertParagraphBefore()
                        $doc.Range(0, 0).InsertBefore('\begin{equation}\label{eq:n} w \end{equation}')
                        $first = $doc.StoryRanges.Item(1).Paragraphs.Item(1).Range
                        $followUp = Invoke-Conversion $doc.Range($first.Start, $first.End - 1)
                        $container = (Get-StoryRange $doc $kind).Duplicate
                        Write-Output "  after renumbering: $(if ($followUp) { $followUp -join ' | ' } else { '(none)' }) -> $(Format-StoryText $container.Text)"
                        if ($followUp -or -not $container.Text.Contains('see (2) here')) { $failures += 'reference not updated to (2)' }
                    }
                }
                if ($expect -notlike 'Refused:*') {
                    $lost = @(Test-Persisted $doc $kind)
                    Write-Output "  reopened:     $(if ($lost) { 'differs' } else { 'same' })"
                    $failures += $lost
                }
            }
            catch { $failures += "HARNESS ERROR: $($_.Exception.Message)" }
            finally {
                $doc.Close([ref]0)
                Remove-Item (Join-Path $persistFolder '*.docx') -ErrorAction SilentlyContinue
            }
            Write-Output "  expected:     $expect"
            foreach ($failure in $failures) { Write-Output "  FAIL: $failure" }
            $script:caseCount++
            if ($failures) { $script:failedCases += "$kind / $name" }
        }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($script:caseCount) cases, $($script:failedCases.Count) failed$(if ($script:failedCases) { ': ' + ($script:failedCases -join ', ') })"
if ($script:failedCases) { exit 1 }
