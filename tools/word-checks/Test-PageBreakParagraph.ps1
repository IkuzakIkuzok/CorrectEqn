<#
.SYNOPSIS
Checks that a page break ending its paragraph in the main text is refused before Word hangs, in hidden Word (H1-H21).

.DESCRIPTION
Close Word first and use a test automation build. Run on a separate desktop with a timeout because a regression
can hang Word. The harness answers message boxes automatically. Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 600 tools/word-checks/Test-PageBreakParagraph.ps1 -Configuration Release
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$ff = [string][char]12
$prefix = "a`rx$ff`r"
$last = 'see $y$ here'
$message = 'This document has a page break that can make Word stop responding. Save the document, close it and open it again, then try again.'

function Assert-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) {
        throw "$what expected [$(Format-StoryText $expected)], got [$(Format-StoryText $actual)]"
    }
}

function Assert-Paragraph([int]$number, [string]$bounds, [string]$text) {
    $range = $doc.Paragraphs.Item($number).Range
    Assert-Equal "$($range.Start)-$($range.End)" $bounds "setup: paragraph $number range"
    if ($text) { Assert-Equal $range.Text $text "setup: paragraph $number text" }
}

function New-HangingDocument([string]$tail = $last) {
    $doc.Content.Text = "$prefix$tail"
    Assert-Equal $doc.Paragraphs.Count 4 'setup: paragraphs'
    Assert-Paragraph 2 '2-4' "x$ff"
}

function Get-LastStart {
    $doc.Paragraphs.Item($doc.Paragraphs.Count).Range.Start
}

function Select-Formula {
    $start = Get-LastStart
    $doc.Range($start + 4, $start + 7).Select()
    Assert-Equal $word.Selection.Text '$y$' 'setup: selection'
}

function Set-EndCaret {
    $end = $doc.Content.End - 1
    $doc.Range($end, $end).Select()
}

function Get-MainStory {
    $story = $doc.StoryRanges.Item(1)
    $story.TextRetrievalMode.IncludeHiddenText = $true
    $story.TextRetrievalMode.IncludeFieldCodes = $false
    return ,$story
}

function Add-PageFieldAndHideSpace {
    $null = $doc.Fields.Add($doc.Range(4, 4), 33)
    $start = $doc.Paragraphs.Item(2).Range.Start
    $doc.Range($start + 3, $start + 4).Font.Hidden = $true
}

function Save-TestDocument {
    $script:tempPath = Join-Path $env:TEMP ("CorrectEqn-$([guid]::NewGuid()).docx")
    $doc.SaveAs2([string]$tempPath, 16)
}

function Open-SavedDocument {
    $doc.Close([ref]0)
    $script:doc = $null
    $script:doc = $word.Documents.Open($tempPath, $false, $false, $false)
}

# Keep only values, since a live range moves with edits. Never read revisions on a refused document.
function Get-State {
    $selection = $word.Selection
    [pscustomobject]@{
        Text = $doc.Content.Text
        Selection = "$($selection.StoryType):$($selection.Start)-$($selection.End)"
        Equations = $doc.OMaths.Count
        Bookmarks = (@($doc.Bookmarks) | ForEach-Object { $_.Name }) -join ','
    }
}

function Assert-Unchanged($before) {
    $after = Get-State
    Assert-Equal $after.Text $before.Text 'document text'
    Assert-Equal $after.Selection $before.Selection 'selection'
    Assert-Equal $after.Equations $before.Equations 'equations'
    Assert-Equal $after.Bookmarks $before.Bookmarks 'bookmarks'
}

function Assert-Refusal($messages, $before) {
    Assert-Equal $messages.Count 1 'message count'
    Assert-Equal $messages[0] "CorrectEqn: $message" 'message'
    Assert-Equal $before.Equations 0 'setup: equations'
    Assert-Unchanged $before
}

function Test-RefusedConversion {
    $before = Get-State
    $messages = @(Invoke-Conversion $word.Selection.Range)
    Assert-Refusal $messages $before
}

function Test-InlineConversion {
    Select-Formula
    $messages = @(Invoke-Conversion $word.Selection.Range)
    Assert-Equal $messages.Count 0 "messages [$($messages -join ' | ')]"
    Assert-Equal $doc.OMaths.Count 1 'equations'
    Assert-Equal ([int]$doc.OMaths.Item(1).Type) 1 'inline equation type'
}

function Get-Messages {
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    return [CorrectEqnHarness.DialogWatcher]::Take()
}

function Test-EditorTarget {
    New-HangingDocument 'see'
    Set-EndCaret
    $before = Get-State
    $arguments = [object[]]@($word.Selection.Range.Duplicate, $null)
    $result = $target.GetMethod('CheckEditorTarget', $flags).Invoke($null, $arguments)
    Assert-Equal $result $message 'CheckEditorTarget refusal'
    Assert-Equal $arguments[1] $null 'CheckEditorTarget equation'
    Assert-Equal @(Get-Messages).Count 0 'CheckEditorTarget message count'
    Assert-Unchanged $before
}

function Test-Detection([bool]$expected) {
    $before = Get-State
    $result = $target.GetMethod('HasUnstablePageBreak', $flags).Invoke($null, @($doc.psobject.BaseObject))
    Assert-Equal $result $expected 'HasUnstablePageBreak'
    Assert-Unchanged $before
}

$cases = [ordered]@{
    H1 = {
        New-HangingDocument
        Select-Formula
        Test-RefusedConversion
    }
    H2 = {
        New-HangingDocument
        $caret = (Get-LastStart) + 5
        $doc.Range($caret, $caret).Select()
        Test-RefusedConversion
    }
    H3 = {
        New-HangingDocument 'see'
        Set-EndCaret
        $before = Get-State
        $messages = @(Invoke-Paste $word.Selection.Range '$z$')
        Assert-Equal $script:HarnessPasteResult $false 'paste result'
        Assert-Refusal $messages $before
    }
    H4 = {
        Test-EditorTarget
    }
    H5 = {
        Test-EditorTarget
        $before = Get-State
        $constructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
        $conditions = $constructor.Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
        $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
        $arguments = [object[]]@($word.psobject.BaseObject, '$z$', $false, $conditions)
        $result = $insert.Invoke($null, $arguments)
        $messages = @(Get-Messages)
        Assert-Equal $result $false 'InsertFromEditor result'
        Assert-Refusal $messages $before
    }
    H6 = {
        $doc.Content.Text = 'see'
        $note = $doc.Footnotes.Add($doc.Range(1, 1))
        $note.Range.Text = 'n $y$'
        $doc.Range(0, 0).InsertBefore($prefix)
        $range = $note.Range.Duplicate
        $range.SetRange($range.Start + 2, $range.Start + 5)
        $range.Select()
        Assert-Equal ([int]$word.Selection.StoryType) 2 'setup: footnote story'
        Assert-Equal $word.Selection.Text '$y$' 'setup: footnote selection'
        Test-RefusedConversion
        Assert-Equal $note.Range.Text 'n $y$' 'footnote'
    }
    H7 = {
        $doc.Content.Text = "see`r"
        Set-EndCaret
        $messages = @(Invoke-Paste $word.Selection.Range '\begin{equation}x\label{a}\end{equation}')
        Assert-Equal $script:HarnessPasteResult $true 'setup: paste result'
        Assert-Equal $messages.Count 0 'setup: paste messages'
        $doc.Range(0, 0).InsertBefore($prefix)
        $doc.OMaths.Item(1).Range.Select()
        $before = Get-State
        Assert-Equal $before.Equations 1 'setup: equations'
        Assert-Equal $before.Bookmarks 'CEq_a' 'setup: bookmarks'
        $view = $addin.GetType('CorrectEqn.Numbering.EquationLabelView')
        $rows = $view.GetMethod('ReadRows', $flags).Invoke($null, [object[]]@($word.Selection.Range))
        Assert-Equal @($rows).Count 1 'rows'
        $row = @($rows)[0]
        Assert-Equal ($row.GetType().GetProperty('Label', $flags).GetValue($row)) 'a' 'label'
        $arguments = [object[]]@($word.psobject.BaseObject, $row, 'b')
        $result = $view.GetMethod('RenameLabel', $flags).Invoke($null, $arguments)
        Assert-Equal $result $message 'RenameLabel refusal'
        Assert-Unchanged $before
    }
    H8 = {
        $doc.Content.Text = "a`rx`r$ff`r$last"
        Assert-Equal $doc.Paragraphs.Count 5 'setup: paragraphs'
        Assert-Paragraph 3 '4-5' $ff
        Select-Formula
        Test-RefusedConversion
    }
    H9 = {
        $doc.Content.Text = "a`rx${ff}y`r$last"
        Assert-Equal $doc.Paragraphs.Count 4 'setup: paragraphs'
        Assert-Paragraph 2 '2-4' "x$ff"
        Select-Formula
        Test-RefusedConversion
    }
    H10 = {
        $doc.Content.Text = "a`rxq`r$last"
        # Replace All creates the same paragraph shape. Do not use Find again after this call.
        $find = $doc.Content.Find
        [void]$find.Execute('q', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2)
        Assert-Equal $doc.Paragraphs.Count 4 'setup: paragraphs'
        Assert-Paragraph 2 '2-4' "x$ff"
        Select-Formula
        Test-RefusedConversion
    }
    H11 = {
        New-HangingDocument
        Save-TestDocument
        Select-Formula
        Test-RefusedConversion
        $doc.Save()
        Open-SavedDocument
        # Verify the repair before doing anything that reads revisions.
        Assert-Equal $doc.Paragraphs.Count 3 'reopened paragraphs'
        Assert-Equal $doc.Paragraphs.Item(2).Range.Text "x$ff`r" 'reopened paragraph 2'
        Test-InlineConversion
        Assert-Equal $doc.Revisions.Count 0 'revisions after reopening and converting'
    }
    H12 = {
        $doc.Content.Text = "a`rx`ry`r$last"
        $doc.Range(3, 3).Select()
        $word.Selection.InsertBreak(7)
        $end = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range.End - 1
        $doc.Range($end, $end).Select()
        $word.Selection.InsertBreak(2)
        Test-InlineConversion
    }
    H13 = {
        $doc.Content.Text = "a`rx${ff}q`r$last"
        Save-TestDocument
        Open-SavedDocument
        Assert-Equal $doc.Paragraphs.Item(2).Range.Text "x${ff}q`r" 'reopened paragraph 2'
        Test-InlineConversion
    }
    H14 = {
        $doc.Content.Text = "a`rxy`r$last"
        $doc.Range(3, 3).Select()
        $word.Selection.InsertBreak(3)
        Test-InlineConversion
        Assert-Equal $doc.Sections.Count 2 'sections'
    }
    H15 = {
        $doc.Content.Text = "see  here`rhid den`rfoot`rcell`r$last"
        Add-PageFieldAndHideSpace
        $end = $doc.Paragraphs.Item(3).Range.End - 1
        $null = $doc.Footnotes.Add($doc.Range($end, $end))
        $null = $doc.Tables.Add($doc.Paragraphs.Item(4).Range, 1, 2)
        $start = Get-LastStart
        $doc.Range($start, $start).InsertBefore("x$ff`r")
        $story = Get-MainStory
        Assert-Equal "$($story.Start)-$($story.End)" '0-69' 'setup: main story'
        Assert-Equal ($story.Text.Length -lt ($story.End - $story.Start)) $true 'setup: text shorter than story'
        Assert-Equal $doc.Paragraphs.Count 9 'setup: paragraphs'
        Assert-Paragraph ($doc.Paragraphs.Count - 2) '53-55' "x$ff"
        Assert-Equal $doc.Paragraphs.Item(8).Range.Text "`r" 'setup: empty paragraph'
        Select-Formula
        Test-Detection $true
        Test-RefusedConversion
    }
    H16 = {
        $doc.Content.Text = "see  here`rhid den`rx${ff}q`r$last"
        Save-TestDocument
        Open-SavedDocument
        Add-PageFieldAndHideSpace
        Test-Detection $false
        Test-InlineConversion
    }
    H17 = {
        # A paragraph mark in the field code masks the extra paragraph in the count.
        $doc.Content.Text = "start`rmiddle`rsee `$y`$ end"
        $p = $doc.Paragraphs.Item(2).Range.Start
        $null = $doc.Fields.Add($doc.Range($p, $p), (-1), "IF 1 = 1 `"yes`ryes`" `"no`"", $false)
        $doc.Range(0, 0).InsertBefore($prefix)
        Assert-Paragraph 2 '2-4' "x$ff"
        $story = Get-MainStory
        $marks = $story.Text.Split([char]13).Length - 1
        Assert-Equal $doc.Paragraphs.Count 6 'setup: paragraphs'
        Assert-Equal ($marks + $story.Sections.Count - 1) $doc.Paragraphs.Count 'setup: matching paragraph counts'
        Select-Formula
        Test-RefusedConversion
    }
    H18 = {
        # Table markers and hidden field codes cancel in the length but shift the break's text index.
        $doc.Content.Text = "t`rmid`rtail here"
        $null = $doc.Tables.Add($doc.Paragraphs.Item(1).Range, 1, 24)
        $p = (Get-LastStart) + 4
        $null = $doc.Fields.Add($doc.Range($p, $p), 33)
        $end = $doc.Content.End - 1
        $doc.Range($end, $end).InsertBefore(' $y$')
        $start = Get-LastStart
        $doc.Range($start, $start).InsertBefore("x$ff`r")
        $story = Get-MainStory
        $text = $story.Text
        Assert-Equal $text.Length ($story.End - $story.Start) 'setup: matching lengths'
        $index = $text.IndexOf([char]12)
        Assert-Equal ($index -ge 0) $true 'setup: break in text'
        $p = $story.Start + $index
        Assert-Equal ($doc.Range($p, $p + 1).Text -ne $ff) $true 'setup: shifted break'
        $end = $doc.Content.End - 1
        $doc.Range($end - 3, $end).Select()
        Assert-Equal $word.Selection.Text '$y$' 'setup: selection'
        Test-RefusedConversion
    }
    H19 = {
        $doc.Content.Text = "start`rmiddle`rsee `$y`$ end"
        $p = $doc.Paragraphs.Item(2).Range.Start
        $field = $doc.Fields.Add($doc.Range($p, $p), (-1), "IF 1 = 2 `"yes`" `"no`" x$ff`r", $false)
        Assert-Equal $field.Code.Text.Contains($ff) $true 'setup: break in field code'
        Assert-Equal $doc.Paragraphs.Count 3 'setup: paragraphs'
        $story = Get-MainStory
        Assert-Equal $story.Text.Contains($ff) $false 'setup: break in story text'
        Test-InlineConversion
    }
    H20 = {
        $doc.Content.Text = "a`rx$ff$ff`r$last"
        Assert-Paragraph 3 '4-5' $ff
        Select-Formula
        Test-RefusedConversion
    }
    H21 = {
        New-HangingDocument
        $doc.Range(2, 5).Font.Hidden = $true
        Assert-Paragraph 2 '2-4'
        Select-Formula
        Test-RefusedConversion
    }
}

# powershell -File passes "-Case H1,H2" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $word = $script:HarnessWord
    $addin = $script:HarnessConvert.DeclaringType.Assembly
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    $target = $addin.GetType('CorrectEqn.Conversion.ConversionTarget')
    $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($false))
    foreach ($name in $Case) {
        Write-Output "== $name"
        $tempPath = $null
        $doc = $word.Documents.Add()
        try {
            & $cases[$name]
        }
        catch {
            Write-Output "  FAIL: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"
            $failedCases += $name
        }
        finally {
            if ($null -ne $doc) { $doc.Close([ref]0) }
            if ($tempPath -and (Test-Path -LiteralPath $tempPath)) { Remove-Item -LiteralPath $tempPath }
        }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
