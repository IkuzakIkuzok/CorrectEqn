<#
.SYNOPSIS
Checks that section breaks survive conversion, paste and editor insertion in hidden Word (K1-K19).

.DESCRIPTION
Checks the document text, equations, selection and section settings, including after Undo,
accepting revisions and reopening a saved document. Close Word first and use a test automation build.
Message boxes are answered automatically. Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-SectionBreaks.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-SectionBreaks.ps1 -Case K1,K2
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) {
        $script:failures += "$what expected [$(Format-StoryText $expected)], got [$(Format-StoryText $actual)]"
    }
}

function New-Sections([string]$text, [int]$breakType = 2) {
    $doc.Content.Text = $text
    $doc.Range($text.Length, $text.Length).InsertBreak($breakType)
    $doc.Range($doc.Content.End - 1, $doc.Content.End - 1).InsertAfter('second')
    $first = $doc.Sections.Item(1)
    $second = $doc.Sections.Item(2)
    if ($breakType -eq 3) {
        # Changing orientation would force the continuous section to start on a new page.
        $second.PageSetup.SectionStart = 0
        $first.PageSetup.LeftMargin = 144
    }
    else { $first.PageSetup.Orientation = 1 }
    $first.Headers.Item(1).Range.Text = 'H1'
    $second.Headers.Item(1).LinkToPrevious = $false
    $second.Headers.Item(1).Range.Text = 'H2'
}

# Capture values, since Word updates live ranges during an edit.
function Get-Sections {
    $items = foreach ($section in $doc.Sections) {
        $range = $section.Range
        $setup = $section.PageSetup
        $header = $section.Headers.Item(1).Range.Text -replace "`r", ''
        "[$($range.Start)-$($range.End) start=$($setup.SectionStart) orient=$($setup.Orientation) header=$header]"
    }
    return "$($doc.Sections.Count) $($items -join ' ')"
}

function Get-ExpectedSections([int]$boundary, [int]$secondStart = 2, [int]$orientation = 1) {
    # Section 2 always contains 'second' and its paragraph mark.
    return "2 [0-$boundary start=2 orient=$orientation header=H1] [$boundary-$($boundary + 7) start=$secondStart orient=0 header=H2]"
}

function Get-Original {
    return @{ Text = $doc.Content.Text; Sections = Get-Sections }
}

function Test-Undo($before) {
    $null = $doc.Undo(1)
    Test-Equal $doc.Content.Text $before.Text 'text after one Undo'
    Test-Equal (Get-Sections) $before.Sections 'sections after one Undo'
}

function Test-State($text, $type, [string]$selection, [string]$sections) {
    if ($null -ne $text) { Test-Equal $doc.Content.Text $text 'text' }
    if ($null -eq $type) { Test-Equal $doc.OMaths.Count 0 'equations' }
    else {
        Test-Equal $doc.OMaths.Count 1 'equations'
        if ($doc.OMaths.Count -eq 1) { Test-Equal $doc.OMaths.Item(1).Type $type 'equation type' }
    }
    $selected = $script:HarnessWord.Selection
    Test-Equal "$($selected.Start)-$($selected.End)" $selection 'selection'
    Test-Equal (Get-Sections) $sections 'sections'
}

function Test-Margins($secondMargin) {
    Test-Equal $doc.Sections.Item(1).PageSetup.LeftMargin ([single]144) 'section 1 left margin'
    Test-Equal $doc.Sections.Item(2).PageSetup.LeftMargin $secondMargin 'section 2 left margin'
}

function Test-Conversion($range, [string]$message = '') {
    $messages = @(Invoke-Conversion $range)
    Test-Equal ($messages -join ' | ') $message 'conversion messages'
}

function Test-Paste($range, [string]$latex, [string]$message = '') {
    $messages = @(Invoke-Paste $range $latex)
    Test-Equal ($messages -join ' | ') $message 'paste messages'
    Test-Equal $script:HarnessPasteResult ($message -eq '') 'paste result'
}

function Test-NoMessages {
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    Test-Equal ([CorrectEqnHarness.DialogWatcher]::Take() -join ' | ') '' 'unexpected messages'
}

function Test-EditorTarget($range, $refusal, [switch]$Equation) {
    $range.Select()
    $arguments = [object[]]@($script:HarnessWord.Selection.Range.Duplicate, $null)
    $result = $checkEditorTarget.Invoke($null, $arguments)
    Test-NoMessages
    Test-Equal $result $refusal 'CheckEditorTarget refusal'
    $math = $arguments[1]
    if ($Equation) {
        Test-Equal "$($math.Range.Start)-$($math.Range.End)" '0-6' 'editor equation range'
        Test-Equal $math.Type 0 'editor equation type'
    }
    else { Test-Equal $math $null 'editor equation' }
}

function Save-AndReopen {
    $script:savedPath = Join-Path ([IO.Path]::GetTempPath()) "CorrectEqn-$([guid]::NewGuid()).docx"
    $doc.SaveAs2([string]$script:savedPath, 16)
    $doc.Close([ref]0)
    $script:doc = $null
    $script:doc = $script:HarnessWord.Documents.Open([string]$script:savedPath)
}

$latex = '$$x^2$$'
$x = [char]::ConvertFromUtf32(0x1D465)
$y = [char]::ConvertFromUtf32(0x1D466)
$square = "`r$x`r2`r"
$suffix = "`fsecond`r"
$displayText = "$square$suffix"
$displaySections = Get-ExpectedSections 7
$ordinaryText = "$square`rsecond`r"
$ordinarySection = '1 [0-14 start=2 orient=0 header=]'
$refusal = 'Select text only.'
$refusalMessage = "CorrectEqn: $refusal"

$cases = [ordered]@{
    K1 = {
        New-Sections $latex
        $before = Get-Original
        Test-Conversion $doc.Range(0, 8)
        Test-State $displayText 0 '7-7' $displaySections
        Test-Undo $before
    }
    K2 = {
        New-Sections 'see $x^2$'
        $before = Get-Original
        Test-Conversion $doc.Range(4, 10)
        Test-State "see $displayText" 1 '10-10' (Get-ExpectedSections 11)
        Test-Undo $before
    }
    K3 = {
        New-Sections 'abc'
        $before = Get-Original
        Test-Paste $doc.Range(0, 4) $latex
        Test-State $displayText 0 '7-7' $displaySections
        Test-Undo $before
    }
    K4 = {
        New-Sections 'abc'
        Test-Paste $doc.Range(0, 4) '$x$'
        Test-State "$x$suffix" 0 '2-2' (Get-ExpectedSections 3)
    }
    K5 = {
        New-Sections 'abc'
        $doc.Range(0, 4).Select()
        $conditions = $conditionsConstructor.Invoke(@($true, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
        $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, 'x^2', $false, $conditions)
        $result = $insertFromEditor.Invoke($null, $arguments)
        Test-NoMessages
        Test-Equal $result $true 'InsertFromEditor result'
        Test-State $displayText 0 '7-7' $displaySections
    }
    K6 = {
        New-Sections 'abc'
        Test-Paste $doc.Range(0, 4) '\TeX'
        Test-State "TEX$suffix" $null '3-3' (Get-ExpectedSections 4)
    }
    K7 = {
        New-Sections $latex 4
        Test-Conversion $doc.Range(0, 8)
        Test-State $displayText 0 '7-7' (Get-ExpectedSections 7 -SecondStart 3)
    }
    K8 = {
        New-Sections $latex
        $doc.TrackRevisions = $true
        Test-Conversion $doc.Range(0, 8)
        Test-State "$square$latex$suffix" 1 '14-14' (Get-ExpectedSections 14)
        Test-Equal $doc.Revisions.Count 2 'revisions'
        $doc.Revisions.AcceptAll()
        Test-State $displayText 0 '7-7' $displaySections
    }
    K9 = {
        New-Sections 'abc'
        $doc.TrackRevisions = $true
        Test-Paste $doc.Range(0, 4) '$x$'
        Test-State "${x}abc$suffix" 1 '2-2' (Get-ExpectedSections 6)
        $doc.Revisions.AcceptAll()
        Test-State "$x$suffix" 0 '2-2' (Get-ExpectedSections 3)
    }
    K10 = {
        New-Sections $latex
        Test-Conversion $doc.Range(7, 8)
        Test-State $displayText 0 '7-7' $displaySections
    }
    K11 = {
        New-Sections 'x'
        $before = Get-Original
        Test-Conversion $doc.Range(0, $doc.Content.End) $refusalMessage
        Test-State $before.Text $null '0-9' $before.Sections
    }
    K12 = {
        New-Sections 'abc'
        $before = Get-Original
        Test-Paste $doc.Range(0, 7) 'x' $refusalMessage
        Test-State $before.Text $null '0-7' $before.Sections
    }
    K13 = {
        New-Sections 'abc'
        $before = Get-Original
        Test-EditorTarget $doc.Range(0, 7) $refusal
        Test-State $before.Text $null '0-7' $before.Sections
        Test-EditorTarget $doc.Range(0, 4) $null
        Test-State $before.Text $null '0-4' $before.Sections
    }
    K14 = {
        New-Sections $latex
        Test-Conversion $doc.Range(0, 8)
        Test-State $displayText 0 '7-7' $displaySections
        Save-AndReopen
        Test-State $displayText 0 '0-0' $displaySections
        $end = $doc.OMaths.Item(1).Range.End
        $doc.Range($end, $end).Select()
        $script:HarnessWord.Selection.TypeText('t')
        # Check the break directly without assuming the two UTF-16 units Word typed.
        Test-State $null 0 '8-8' (Get-ExpectedSections 9)
        $end = $doc.Sections.Item(1).Range.End
        Test-Equal $doc.Range($end - 1, $end).Text "`f" 'last character of section 1'
        $script:HarnessWord.Selection.TypeBackspace()
        Test-State $displayText 0 '6-6' $displaySections
    }
    K15 = {
        New-Sections $latex
        Test-Conversion $doc.Range(0, 7)
        Test-State $displayText 0 '7-7' $displaySections
        Test-EditorTarget $doc.Range(0, 7) $null -Equation
        Test-State $displayText 0 '0-7' $displaySections
    }
    K16 = {
        $doc.Content.Text = "$latex`rsecond"
        Test-Conversion $doc.Range(0, 7)
        Test-State $ordinaryText 0 '7-7' $ordinarySection
        Test-EditorTarget $doc.Paragraphs.Item(1).Range $refusal
        Test-State $ordinaryText 0 '0-7' $ordinarySection
    }
    K17 = {
        # InsertBreak gives the manual page break its own paragraph.
        $doc.Content.Text = $latex
        $doc.Range(7, 7).InsertBreak(7)
        $doc.Range($doc.Content.End - 1, $doc.Content.End - 1).InsertAfter('second')
        Test-Equal $doc.Content.Text "$latex`r`f`rsecond`r" 'page break paragraph'
        Test-Conversion $doc.Range(0, 9)
        Test-State $ordinaryText 0 '7-7' $ordinarySection
    }
    K18 = {
        $doc.Content.Text = "abc`fsecond"
        Test-Equal $doc.Paragraphs.Count 1 'paragraphs before paste'
        Test-Paste $doc.Range(0, 4) '$y$'
        Test-State "${y}second`r" 1 '2-2' '1 [0-9 start=2 orient=0 header=]'
    }
    K19 = {
        New-Sections $latex 3
        $before = Get-Original
        $secondMargin = $doc.Sections.Item(2).PageSetup.LeftMargin
        $continuous = Get-ExpectedSections 7 -SecondStart 0 -Orientation 0
        Test-Conversion $doc.Range(0, 8)
        Test-State $displayText 0 '7-7' $continuous
        Test-Margins $secondMargin
        Test-Undo $before
        Test-Margins $secondMargin
        $null = $doc.Redo(1)
        Test-State $displayText 0 '7-7' $continuous
        Test-Margins $secondMargin
        Save-AndReopen
        Test-State $displayText 0 '0-0' $continuous
        Test-Margins $secondMargin
    }
}

# powershell -File passes "-Case K1,K2" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = $script:HarnessConvert.DeclaringType.Assembly
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($false))
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $insertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $checkEditorTarget = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CheckEditorTarget', $flags)
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        $script:savedPath = $null
        $script:doc = $script:HarnessWord.Documents.Add()
        try {
            & $cases[$name]
            Test-NoMessages
        }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally {
            if ($null -ne $doc) { $doc.Close([ref]0) }
            if ($savedPath -and (Test-Path -LiteralPath $savedPath)) { Remove-Item -LiteralPath $savedPath }
        }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
