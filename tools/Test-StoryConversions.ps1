<#
.SYNOPSIS
Converts LaTeX in every kind of Word story with the built add-in and reports what happened.

.DESCRIPTION
For each story (main text, footnote, endnote, text box, header, footer, comment) and each case (inline, display,
numbered, reference, error), builds a new document in a hidden Word, converts with the add-in's real code
(tools/ConversionHarness.ps1), and prints one block per case: messages shown, whether the main text changed,
the story text after the conversion, its equations, the selection, and whether one undo restores both texts.
Word must not be running.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Configuration Debug
powershell -ExecutionPolicy Bypass -File tools/Test-StoryConversions.ps1 -Story Footnote -Case Reference
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Story = @('Main', 'Footnote', 'Endnote', 'TextBox', 'Header', 'Footer', 'Comment'),
    [string[]]$Case = @('InlineSelected', 'InlineCaret', 'InlineAtEnd', 'DisplayWithNext', 'DisplayLast', 'Numbered', 'NumberedSecond', 'NumberedAfterMain', 'Reference', 'ReferenceAfterText', 'Error')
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
}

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
    switch ($kind) {
        'Main' { }
        'Footnote' { $null = $doc.Footnotes.Add($doc.Range($end, $end)); $doc.Footnotes.Item(1).Range.Text = $text }
        'Endnote' { $null = $doc.Endnotes.Add($doc.Range($end, $end)); $doc.Endnotes.Item(1).Range.Text = $text }
        'TextBox' { $shape = $doc.Shapes.AddTextbox(1, 100, 100, 300, 150); $shape.TextFrame.TextRange.Text = $text }
        'Header' { $doc.Sections.Item(1).Headers.Item(1).Range.Text = $text }
        'Footer' { $doc.Sections.Item(1).Footers.Item(1).Range.Text = $text }
        'Comment' { $null = $doc.Comments.Add($doc.Range(0, 4), $text) }
    }
    return $doc
}

# Returns the range wrapped in a one-element array: PowerShell would otherwise enumerate a Word Range on output.
function Get-StoryRange($doc, [string]$kind) {
    switch ($kind) {
        'Main' { return , $doc.StoryRanges.Item(1) }
        'Footnote' { return , $doc.Footnotes.Item(1).Range }
        'Endnote' { return , $doc.Endnotes.Item(1).Range }
        'TextBox' { return , $doc.Shapes.Item(1).TextFrame.TextRange }
        'Header' { return , $doc.Sections.Item(1).Headers.Item(1).Range }
        'Footer' { return , $doc.Sections.Item(1).Footers.Item(1).Range }
        'Comment' { return , $doc.Comments.Item(1).Range }
    }
}

function Get-Equations($doc, $storyType) {
    $items = @()
    $count = $doc.StoryRanges.Item($storyType).OMaths.Count
    for ($i = 1; $i -le $count; $i++) {
        $math = $doc.StoryRanges.Item($storyType).OMaths.Item($i)
        $items += "{0}:[{1}]" -f $(if ($math.Type -eq 0) { 'display' } else { 'inline' }), (Format-StoryText $math.Range.Text)
    }
    if (-not $items) { return '(none)' }
    return $items -join ' '
}

Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($kind in $Story) {
        foreach ($name in $Case) {
            $spec = $cases[$name]
            Write-Output "== $kind / $name"
            $doc = New-StoryDocument $kind $spec.Lines ([string]$spec.MainEquation)
            try {
                # The object's own range (Footnotes(1).Range etc.) can miss paragraphs added after it, so results are
                # read from the whole story.
                $storyType = (Get-StoryRange $doc $kind).StoryType
                $mainBefore = $doc.StoryRanges.Item(1).Text
                $storyBefore = $doc.StoryRanges.Item($storyType).Text
                $paragraphsBefore = $doc.StoryRanges.Item($storyType).Paragraphs.Count
                # Find, not an index into Text: the text of an equation does not match its document positions.
                $target = (Get-StoryRange $doc $kind).Duplicate
                if (-not $target.Find.Execute($spec.Target.Replace('^', '^^'))) { throw "Target not found: $($spec.Target)" }
                if ($spec.Caret) { $target.SetRange($target.Start + $spec.Caret, $target.Start + $spec.Caret) }
                Write-Output "  target:       story $($target.StoryType), $($target.Start)-$($target.End) [$(Format-StoryText $target.Text)]"

                $messages = Invoke-Conversion $target

                # A Word Range assigned to a variable is enumerated by PowerShell, so read the story each time.
                $storyAfter = $doc.StoryRanges.Item($storyType).Text
                $paragraphsAfter = $doc.StoryRanges.Item($storyType).Paragraphs.Count
                $mainAfter = $doc.StoryRanges.Item(1).Text
                $selection = $script:HarnessWord.Selection
                Write-Output "  messages:     $(if ($messages) { $messages -join ' | ' } else { '(none)' })"
                if ($kind -ne 'Main') { Write-Output "  main changed: $($mainAfter -ne $mainBefore)$(if ($mainAfter -ne $mainBefore) { ' -> ' + (Format-StoryText $mainAfter) })" }
                Write-Output "  story before: $(Format-StoryText $storyBefore) ($paragraphsBefore paragraphs)"
                Write-Output "  story after:  $(Format-StoryText $storyAfter) ($paragraphsAfter paragraphs)"
                Write-Output "  equations:    $(Get-Equations $doc $storyType)"
                Write-Output "  selection:    story $($selection.StoryType), $($selection.Start)-$($selection.End)"
                if ($storyAfter -eq $storyBefore -and $mainAfter -eq $mainBefore) {
                    # Undoing here would undo the setup instead.
                    Write-Output "  one undo restores: (document unchanged)"
                }
                else {
                    $null = $doc.Undo(1)
                    $storyText = $doc.StoryRanges.Item($storyType).Text
                    $restored = ($storyText -eq $storyBefore) -and ($doc.StoryRanges.Item(1).Text -eq $mainBefore)
                    Write-Output "  one undo restores: $restored$(if (-not $restored) { ' -> story ' + (Format-StoryText $storyText) + ', main ' + (Format-StoryText $doc.StoryRanges.Item(1).Text) })"
                }
            }
            catch { Write-Output "  HARNESS ERROR: $($_.Exception.Message)" }
            finally { $doc.Close([ref]0) }
        }
    }
}
finally { Stop-ConversionHarness }
