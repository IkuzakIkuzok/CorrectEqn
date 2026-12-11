<#
.SYNOPSIS
Converts LaTeX in every kind of Word story with the built add-in and reports what happened.

.DESCRIPTION
For each story (main text, footnote, endnote, text box, header, footer, comment, and variants with a sibling story
of the same type) and each case (inline, display, numbered, reference, error), builds a new document in a hidden
Word, converts with the add-in's real code (tools/ConversionHarness.ps1), and prints one block per case: messages
shown, the story text before and after, every other story that changed, the equations, the selection, and whether
one undo restores every story.
Word must not be running.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Debug
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Story Footnote -Case Reference
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Story = @(),
    [string[]]$Case = @('InlineSelected', 'InlineCaret', 'InlineAtEnd', 'DisplayWithNext', 'DisplayLast', 'Numbered', 'NumberedSecond', 'NumberedAfterMain', 'Reference', 'ReferenceAfterText', 'Error', 'InlineBeforeEquation')
)

. (Join-Path $PSScriptRoot 'ConversionHarness.ps1')

$body = 'Body text.'
$longBody = 'Body text that is long enough to cover the positions of the other stories.'
$mainEquation = '\begin{equation}\label{eq:m} z \end{equation}'

# Each case: the story's paragraphs, the LaTeX to convert, and whether to start from a caret instead of a selection.
$cases = [ordered]@{
    InlineSelected  = @{ Lines = @('see $x^2$ here'); Target = '$x^2$' }
    InlineCaret     = @{ Lines = @('see $x^2$ here'); Target = '$x^2$'; Caret = 2 }
    InlineAtEnd     = @{ Lines = @('see $x^2$'); Target = '$x^2$' }
    DisplayWithNext = @{ Lines = @('\[a+b\]', 'next'); Target = '\[a+b\]' }
    DisplayLast     = @{ Lines = @('intro', '\[a+b\]'); Target = '\[a+b\]' }
    Numbered        = @{ Lines = @('\begin{equation}\label{eq:s} y \end{equation}', 'next'); Target = '\begin{equation}\label{eq:s} y \end{equation}' }
    # Not in the first paragraph: a note's or comment's first paragraph starts with its reference mark.
    NumberedSecond  = @{ Lines = @('intro', '\begin{equation}\label{eq:s} y \end{equation}', 'next'); Target = '\begin{equation}\label{eq:s} y \end{equation}' }
    # With (1) already in the main text: shows whether the story's numbers continue the main text's.
    NumberedAfterMain = @{ Lines = @('intro', '\begin{equation}\label{eq:s} y \end{equation}', 'next'); Target = '\begin{equation}\label{eq:s} y \end{equation}'; MainEquation = 'First' }
    Reference       = @{ Lines = @('see \eqref{eq:m} here'); Target = '\eqref{eq:m}'; MainEquation = 'First' }
    # Plain main text at the positions the reference has in its own story: shows whether the main text is written to.
    ReferenceAfterText = @{ Lines = @('see \eqref{eq:m} here'); Target = '\eqref{eq:m}'; MainEquation = 'Last' }
    Error           = @{ Lines = @('see $\foo$ here'); Target = '$\foo$' }
    # An equation already right after the target: the caret must land after the converted one, not after this one.
    # The source is much longer than its equation, so a wrongly measured story length shows up here.
    InlineBeforeEquation = @{ Lines = @('see $\alpha+\beta+\gamma+\delta$ and $y$ end'); Target = '$\alpha+\beta+\gamma+\delta$'; PreConvert = '$y$' }
}

# The story kinds. A kind ending in 2 (and HeaderLinked, HeaderFirstPage) has a sibling of the same story type with
# its own text, so a conversion that addresses the wrong instance of the story shows up as a change to the sibling.
$allKinds = @('Main', 'Footnote', 'Footnote2', 'Endnote', 'Endnote2', 'TextBox', 'TextBox2', 'Header', 'Header2',
    'HeaderLinked', 'HeaderFirstPage', 'Footer', 'Footer2', 'Comment', 'Comment2')
$sibling = 'Sibling text.'

function New-StoryDocument([string]$kind, [string[]]$lines, [string]$mainEquation) {
    $word = $script:HarnessWord
    $doc = $word.Documents.Add()
    $doc.ActiveWindow.View.Type = 3 # print layout, so headers, footers and comments can take a selection
    $main = switch ($mainEquation) {
        'First' { @($script:mainEquation, $script:body) }
        'Last' { @($script:longBody, $script:mainEquation) }
        default { @($script:body) }
    }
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
        { $_ -in 'Footnote', 'Footnote2' } { return , $doc.Footnotes.Item(1).Range }
        { $_ -in 'Endnote', 'Endnote2' } { return , $doc.Endnotes.Item(1).Range }
        'TextBox' { return , $doc.Shapes.Item(1).TextFrame.TextRange }
        'TextBox2' { return , $doc.Shapes.Item(2).TextFrame.TextRange }
        'Header' { return , $doc.Sections.Item(1).Headers.Item(1).Range }
        'Header2' { return , $doc.Sections.Item(2).Headers.Item(1).Range }
        'HeaderLinked' { return , $doc.Sections.Item(2).Headers.Item(1).Range }
        'HeaderFirstPage' { return , $doc.Sections.Item(1).Headers.Item(2).Range }
        'Footer' { return , $doc.Sections.Item(1).Footers.Item(1).Range }
        'Footer2' { return , $doc.Sections.Item(2).Footers.Item(1).Range }
        { $_ -in 'Comment', 'Comment2' } { return , $doc.Comments.Item(1).Range }
    }
}

# Text of every story in the document, every instance included (NextStoryRange), keyed by type and instance.
function Get-AllStories($doc) {
    $result = [ordered]@{}
    foreach ($story in $doc.StoryRanges) {
        $index = 1
        $current = $story
        while ($null -ne $current) {
            $result["$($current.StoryType).$index"] = $current.Text
            $current = $current.NextStoryRange
            $index++
        }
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
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($kind in $Story) {
        foreach ($name in $Case) {
            $spec = $cases[$name]
            Write-Output "== $kind / $name"
            $doc = New-StoryDocument $kind $spec.Lines ([string]$spec.MainEquation)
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
                if (-not (Compare-Stories $storiesBefore $storiesAfter)) {
                    # Undoing here would undo the setup instead.
                    Write-Output "  one undo restores: (document unchanged)"
                }
                else {
                    $null = $doc.Undo(1)
                    $left = Compare-Stories $storiesBefore (Get-AllStories $doc)
                    Write-Output "  one undo restores: $(if ($left) { 'False -> ' + ($left -join ' | ') } else { 'True' })"
                }
            }
            catch { Write-Output "  HARNESS ERROR: $($_.Exception.Message)" }
            finally { $doc.Close([ref]0) }
        }
    }
}
finally { Stop-ConversionHarness }
