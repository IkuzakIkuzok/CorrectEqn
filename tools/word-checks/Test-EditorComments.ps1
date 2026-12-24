<#
.SYNOPSIS
Checks that the LaTeX editor refuses an equation a posted comment would lose (spec 20261221-editor-comments,
section 7, A2-A6) with the built add-in in a hidden Word.

.DESCRIPTION
Builds documents, converts LaTeX with the add-in's real code (tools/harness/ConversionHarness.ps1), adds comments, and calls
the add-in's LatexEditorCommand.ReadEquation and LatexSelectionConverter.InsertFromEditor by reflection, as the
editor does when it opens on an equation and replaces it. Prints one block per case with a FAIL line for each
deviation from the expected result; the last line counts the failed cases, and the exit code is 1 when there is any.
"Unchanged" compares every story's text, the comments (text and scope) and the equations' ranges.
Word must not be running. Message boxes the add-in shows are answered automatically and may flash on screen.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorComments.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorComments.ps1 -Case Refused,Kept
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$commented = 'Equations with comments cannot be edited in the editor.'
$tracked = 'Equations with tracked changes cannot be edited in the editor.'

# Math italic letters as Word shows converted text. Code points: Windows PowerShell 5.1 reads a script without a BOM
# as ANSI.
function Get-Italic([char]$letter) { [char]::ConvertFromUtf32(0x1D44E + [int]$letter - [int][char]'a') }
$oldEquation = "$(Get-Italic 'a')=$(Get-Italic 'b')"
$newEquation = "$(Get-Italic 'a')=$(Get-Italic 'b')$(Get-Italic 'c')"

function Test-Equal($actual, $expected, [string]$what) {
    if ("$actual" -ne "$expected") { $script:failures += "${what}: [$actual], expected [$expected]" }
}

function New-Document([string[]]$lines) {
    $doc = $script:HarnessWord.Documents.Add()
    $doc.ActiveWindow.View.Type = 3 # print layout, so notes can take a selection
    $doc.Content.Text = $lines -join "`r"
    return $doc
}

# Converts the first occurrence of the text in the range's story.
function Convert-Text($story, [string]$text) {
    $range = $story.Duplicate
    $null = $range.Expand(6) # wdStory
    if (-not $range.Find.Execute($text.Replace('^', '^^'))) { throw "Setup: not found: $text" }
    $messages = Invoke-Conversion $range
    if ($messages) { throw "Setup: conversion messages for ${text}: $($messages -join ' | ')" }
}

# Converts the whole paragraph (without its mark).
function Convert-Paragraph($paragraph) {
    $range = $paragraph.Duplicate
    $range.SetRange($paragraph.Start, $paragraph.End - 1)
    $messages = Invoke-Conversion $range
    if ($messages) { throw "Setup: conversion messages: $($messages -join ' | ')" }
}

function Get-Snapshot($doc) {
    $parts = @()
    foreach ($story in $doc.StoryRanges) {
        for ($current = $story; $null -ne $current; $current = $current.NextStoryRange) {
            $parts += "story $($current.StoryType) [$(Format-StoryText $current.Text)]"
            foreach ($math in $current.OMaths) { $parts += "  equation $($math.Range.Start)-$($math.Range.End)" }
        }
    }
    foreach ($comment in $doc.Comments) {
        $parts += "comment [$($comment.Range.Text)] scope $($comment.Scope.Start)-$($comment.Scope.End) [$(Format-StoryText $comment.Scope.Text)]"
    }
    return ($parts -join "`n")
}

# ReadEquation's refusal for the equation (null when the editor would open).
function Read-Equation($equation) {
    $equation.Range.Select()
    $covers = $script:CoversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $script:conditions = $script:conditionsConstructor.Invoke(@($covers, $script:emptyMacros))
    $arguments = [object[]]@($equation, $script:conditions, $null, $false)
    $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
    return $script:ReadEquation.Invoke($null, $arguments)
}

# Selects the equation and replaces it as the editor does; adds a failure for any message.
function Replace-Equation($equation, [string]$latex) {
    $equation.Range.Select()
    $stray = @([CorrectEqnHarness.DialogWatcher]::Take())
    if ($stray) { $script:failures += "messages before the replacement: $($stray -join ' | ')" }
    $result = $script:InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $latex, $true, $script:conditions))
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
    Test-Equal $result $true 'InsertFromEditor result'
    if ($messages) { $script:failures += "messages of the replacement: $($messages -join ' | ')" }
}

# The inline document: "see $a=b$ here" with $a=b$ converted (math 4-9), "end"; the comment's scope from the block.
function New-InlineDocument([scriptblock]$scope, [string[]]$lines = @('see $a=b$ here', 'end'), [int]$paragraph = 1) {
    $doc = New-Document $lines
    Convert-Text $doc.Paragraphs.Item($paragraph).Range '$a=b$'
    $math = $doc.Paragraphs.Item($paragraph).Range.OMaths.Item(1).Range
    $range = & $scope $doc $math
    $null = $doc.Comments.Add($range, 'note')
    return $doc
}

$refusedScopes = [ordered]@{
    'the equals sign' = { param($doc, $math) $doc.Range($math.Start + 1, $math.Start + 2) }
    'the equation' = { param($doc, $math) $doc.Range($math.Start, $math.End) }
    'see a=b' = { param($doc, $math) $doc.Range(0, $math.End) }
    'a=b here' = { param($doc, $math) $doc.Range($math.Start, $doc.Paragraphs.Item(1).Range.End - 1) }
    'space and a' = { param($doc, $math) $doc.Range($math.Start - 1, $math.Start + 1) }
    'b and space' = { param($doc, $math) $doc.Range($math.End - 1, $math.End + 1) }
    'empty at the start' = { param($doc, $math) $doc.Range($math.Start, $math.Start) }
}

$keptScopes = [ordered]@{
    'the sentence' = @{ Scope = { param($doc, $math) $doc.Range(0, $doc.Paragraphs.Item(1).Range.End - 1) }; Grows = $true }
    'the space before' = @{ Scope = { param($doc, $math) $doc.Range($math.Start - 1, $math.Start) }; Grows = $false }
    'the space after' = @{ Scope = { param($doc, $math) $doc.Range($math.End, $math.End + 1) }; Grows = $false }
    'see' = @{ Scope = { param($doc, $math) $doc.Range(0, 3) }; Grows = $false }
}

$cases = [ordered]@{
    # A2: comments that a replacement would lose or cut.
    Refused = {
        foreach ($name in $refusedScopes.Keys) {
            $doc = New-InlineDocument $refusedScopes[$name]
            try {
                $before = Get-Snapshot $doc
                Test-Equal (Read-Equation $doc.Paragraphs.Item(1).Range.OMaths.Item(1)) $commented "${name}: ReadEquation"
                Test-Equal (Get-Snapshot $doc) $before "${name}: unchanged"
            }
            catch { $script:failures += "${name}: HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
            finally { $doc.Close([ref]0) }
        }
        return $null
    }
    # A3: comments a replacement keeps.
    Kept = {
        foreach ($name in $keptScopes.Keys) {
            $doc = New-InlineDocument $keptScopes[$name].Scope
            try {
                $scopeText = Format-StoryText $doc.Comments.Item(1).Scope.Text
                $equation = $doc.Paragraphs.Item(1).Range.OMaths.Item(1)
                Test-Equal (Read-Equation $equation) $null "${name}: ReadEquation"
                Replace-Equation $equation '$a=bc$'
                Test-Equal (Format-StoryText $doc.Paragraphs.Item(1).Range.Text) "see $newEquation here$([char]0x00B6)" "${name}: paragraph after"
                $expected = if ($keptScopes[$name].Grows) { $scopeText.Replace($oldEquation, $newEquation) } else { $scopeText }
                Test-Equal $doc.Comments.Count 1 "${name}: comments after"
                if ($doc.Comments.Count -eq 1) { Test-Equal (Format-StoryText $doc.Comments.Item(1).Scope.Text) $expected "${name}: comment scope after" }
            }
            catch { $script:failures += "${name}: HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
            finally { $doc.Close([ref]0) }
        }
        # Across paragraphs: from "intro" (after "in") to "end" (before "d").
        $doc = New-InlineDocument { param($doc, $math) $doc.Range(2, $doc.Paragraphs.Item(3).Range.Start + 2) } @('intro', 'see $a=b$ here', 'end') 2
        try {
            $scopeText = Format-StoryText $doc.Comments.Item(1).Scope.Text
            $equation = $doc.Paragraphs.Item(2).Range.OMaths.Item(1)
            Test-Equal (Read-Equation $equation) $null 'across paragraphs: ReadEquation'
            Replace-Equation $equation '$a=bc$'
            Test-Equal $doc.Comments.Count 1 'across paragraphs: comments after'
            if ($doc.Comments.Count -eq 1) {
                Test-Equal (Format-StoryText $doc.Comments.Item(1).Scope.Text) $scopeText.Replace($oldEquation, $newEquation) 'across paragraphs: comment scope after'
            }
        }
        catch { $script:failures += "across paragraphs: HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { $doc.Close([ref]0) }
        return $null
    }
    # A4: a comment on a display equation's paragraph gets the equation's range as its scope.
    Display = {
        $doc = New-Document @('intro', '\[ a=b \]', 'end')
        Convert-Paragraph $doc.Paragraphs.Item(2).Range
        $null = $doc.Comments.Add($doc.Paragraphs.Item(2).Range, 'note')
        $before = Get-Snapshot $doc
        Test-Equal (Read-Equation $doc.Paragraphs.Item(2).Range.OMaths.Item(1)) $commented 'ReadEquation'
        Test-Equal (Get-Snapshot $doc) $before 'unchanged'
        return $doc
    }
    # A5: an equation in a footnote is not compared with main-text comments at the same positions.
    Footnote = {
        $doc = New-Document @('0123456789abcdefghijklmnopqrstuvwxyz', 'end')
        $null = $doc.Footnotes.Add($doc.Range(36, 36))
        # Not the note's first paragraph: a display equation there is refused (it holds the note's reference mark).
        $doc.Footnotes.Item(1).Range.Text = "intro`r\[ y \tag{A} \]"
        Convert-Paragraph $doc.Footnotes.Item(1).Range.Paragraphs.Item(2).Range
        $math = $doc.Footnotes.Item(1).Range.OMaths.Item(1).Range
        $null = $doc.Comments.Add($doc.Range($math.Start, $math.End), 'main')
        $scope = $doc.Comments.Item(1).Scope
        Test-Equal "$($scope.StoryType) $($scope.Start)-$($scope.End)" "1 $($math.Start)-$($math.End)" 'setup: main-text comment at the equation positions'
        Test-Equal (Read-Equation $doc.Footnotes.Item(1).Range.OMaths.Item(1)) $null 'ReadEquation'
        return $doc
    }
    # A6: tracked changes are reported first.
    TrackedFirst = {
        $doc = New-Document @('see $a=b$ here', 'end')
        $doc.TrackRevisions = $true
        Convert-Text $doc.Paragraphs.Item(1).Range '$a=b$'
        $doc.TrackRevisions = $false
        $math = $doc.Paragraphs.Item(1).Range.OMaths.Item(1).Range
        $null = $doc.Comments.Add($doc.Range($math.Start + 1, $math.Start + 2), 'note')
        Test-Equal (Read-Equation $doc.Paragraphs.Item(1).Range.OMaths.Item(1)) $tracked 'ReadEquation'
        return $doc
    }
}

# powershell -File passes "-Case A,B" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $emptyMacros = [CorrectEqn.Core.Latex.LatexMacros]::Empty
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $CoversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    if ($null -eq $ReadEquation -or $null -eq $InsertFromEditor) { throw 'ReadEquation or InsertFromEditor not found in the built add-in.' }
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        $doc = $null
        try { $doc = & $cases[$name] }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { if ($null -ne $doc) { $doc.Close([ref]0) } }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
