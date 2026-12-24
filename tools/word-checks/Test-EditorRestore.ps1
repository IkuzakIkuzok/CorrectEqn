<#
.SYNOPSIS
Checks reopening the last editor insertion in hidden Word (E1-E20, E23 and E24).

.DESCRIPTION
Close Word first and use a test automation build. The editor entry points run in PowerShell.
Paste LaTeX runs in Word. Message boxes are answered automatically.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorRestore.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorRestore.ps1 -Case E6,E7
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$source = "x_i  +`n  \frac12"
$vect = '\newcommand{\vect}[1]{\mathbf{#1}}'
$numberedA = '\begin{equation}a\label{eq:a}\end{equation}'
$numberedB = '\begin{equation}x \label{eq:b}\end{equation}'

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) { throw "$($what): [$actual], expected [$expected]" }
}

function Get-Caret($story, [int]$offset) {
    $range = $story.Duplicate
    $range.SetRange($story.Start + $offset, $story.Start + $offset)
    return ,$range
}

function Insert-EditorText([string]$text, [switch]$Display, [switch]$Replacing,
    $macros = [CorrectEqn.Core.Latex.LatexMacros]::Empty, [string]$refusal = '', [string]$acceptedQuestion = '') {
    $conditions = $conditionsConstructor.Invoke(@([bool]$Display, $macros))
    Test-Equal ([CorrectEqnHarness.DialogWatcher]::Take().Length) 0 'messages before insertion'
    $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $text, [bool]$Replacing, $conditions)
    if ($acceptedQuestion) { [CorrectEqnHarness.DialogWatcher]::AnswerYesNext() }
    $result = $insertFromEditor.Invoke($null, $arguments)
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
    Test-Equal ($messages -join ' | ') ($acceptedQuestion + $refusal) "messages inserting [$text]"
    Test-Equal $result ($refusal -eq '') "InsertFromEditor [$text]"
}

function Insert-Inline([string]$text = $source, $macros = [CorrectEqn.Core.Latex.LatexMacros]::Empty) {
    $doc.Content.Text = 'ab cd'
    $doc.Range(2, 2).Select()
    Insert-EditorText $text -Macros $macros
    Test-Equal $doc.OMaths.Count 1 'inserted equation count'
}

function Insert-Numbered {
    $doc.Content.Text = "before`r`rafter"
    (Get-Caret $doc.Paragraphs.Item(2).Range 0).Select()
    Insert-EditorText $numberedB -Display
}

function Paste-Equation($range, [string]$text) {
    $messages = @(Invoke-Paste $range $text)
    Test-Equal ($messages -join ' | ') '' "paste messages for [$text]"
    Test-Equal $script:HarnessPasteResult $true "paste [$text]"
}

function Get-Math($equation) {
    $xml = [Xml.Linq.XElement]::Parse($equation.Range.WordOpenXML, [Xml.Linq.LoadOptions]::PreserveWhitespace)
    $math = @($xml.Descendants($m + 'oMath'))[0]
    if ($null -eq $math) { throw 'Missing m:oMath' }
    return $math
}

# Without a restored source, expect the writer's exact result under the new session's conditions.
function Test-Opening($equation, $restoredText = $null, $macros = [CorrectEqn.Core.Latex.LatexMacros]::Empty,
    [switch]$WholeParagraph) {
    $equation.Range.Select()
    $covers = $coversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    if ($WholeParagraph) { Test-Equal $covers $true 'paragraph coverage' }
    $conditions = $conditionsConstructor.Invoke(@($covers, $macros))
    $arguments = [object[]]@($equation, $conditions, $null, $false)
    $refusal = $readEquation.Invoke($null, $arguments)
    Test-Equal $refusal $null 'ReadEquation refusal'
    Test-Equal $arguments[3] ($null -ne $restoredText) 'restored'
    if ($null -ne $restoredText) {
        Test-Equal $arguments[2] $restoredText 'original source'
    }
    else {
        $mode = if ($covers) { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }
        $expected = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write((Get-Math $equation), $mode, $macros)
        Test-Equal $arguments[2] $expected 'written-back LaTeX'
    }
}

function Test-Pair($a, $b, [switch]$Notes) {
    $format = [Xml.Linq.SaveOptions]::DisableFormatting
    Test-Equal (Get-Math $a).ToString($format) (Get-Math $b).ToString($format) 'm:oMath'
    Test-Equal ($a.Range.Start -eq $b.Range.Start) (-not $Notes) 'equal start'
    Test-Equal ($a.Range.End -eq $b.Range.End) (-not $Notes) 'equal end'
}

function Remove-SurroundingText {
    $doc.Range($doc.OMaths.Item(1).Range.End, $doc.Content.End - 1).Text = ''
    $doc.Range(0, $doc.OMaths.Item(1).Range.Start).Text = ''
}

function Get-LabelRow([string]$label) {
    $rows = $readRows.Invoke($null, [object[]]@($doc.Content))
    foreach ($row in $rows) {
        if ($row.GetType().GetProperty('Label', $flags).GetValue($row) -ceq $label) { return $row }
    }
    throw "No numbered row with label $label"
}

$cases = [ordered]@{
    E1 = {
        Insert-Inline
        Test-Opening $doc.OMaths.Item(1) $source
    }
    E2 = {
        Insert-Inline
        $doc.Range(0, 0).InsertBefore('zz')
        $doc.Range(0, 0).Select()
        $script:HarnessWord.Selection.TypeText('qq')
        $doc.Range(0, 2).Text = ''
        Test-Opening $doc.OMaths.Item(1) $source
    }
    E3 = {
        Insert-Inline
        (Get-Caret $doc.OMaths.Item(1).Range 1).Select()
        $script:HarnessWord.Selection.TypeText('k')
        Test-Opening $doc.OMaths.Item(1)
    }
    E4 = {
        Insert-Inline
        $null = $doc.Undo(1)
        Test-Equal $doc.Content.Text "ab cd`r" 'text after Undo'
        $null = $doc.Redo(1)
        Test-Opening $doc.OMaths.Item(1)
    }
    E5 = {
        Insert-Inline
        $doc.OMaths.Item(1).Range.Select()
        $script:HarnessWord.Selection.Cut()
        $end = $doc.Content.End - 1
        $doc.Range($end, $end).Select()
        $script:HarnessWord.Selection.Paste()
        Test-Opening $doc.OMaths.Item(1)
    }
    E6 = {
        $doc.Content.Text = 'anchor'
        $a = $doc.Shapes.AddTextbox(1, 100, 100, 150, 40, $doc.Paragraphs.Item(1).Range)
        $b = $doc.Shapes.AddTextbox(1, 300, 100, 150, 40, $doc.Paragraphs.Item(1).Range)
        $a.TextFrame.TextRange.Text = 'ab cd'
        $b.TextFrame.TextRange.Text = 'ab cd'
        Paste-Equation (Get-Caret $b.TextFrame.TextRange 2) $source
        (Get-Caret $a.TextFrame.TextRange 2).Select()
        Insert-EditorText $source
        $first = $a.TextFrame.TextRange.OMaths.Item(1)
        $second = $b.TextFrame.TextRange.OMaths.Item(1)
        Test-Equal $first.Range.StoryType $second.Range.StoryType 'text box story type'
        Test-Pair $first $second
        Test-Opening $second
        Test-Opening $first $source
    }
    E7 = {
        $doc.Content.Text = 'one two'
        $note = $doc.Footnotes.Add($doc.Range(3, 3))
        $note.Range.Text = 'ab cd'
        $end = $doc.Content.End - 1
        $note = $doc.Footnotes.Add($doc.Range($end, $end))
        $note.Range.Text = 'ab cd'
        Paste-Equation (Get-Caret $doc.Footnotes.Item(2).Range 2) $source
        (Get-Caret $doc.Footnotes.Item(1).Range 2).Select()
        Insert-EditorText $source
        $first = $doc.Footnotes.Item(1).Range.OMaths.Item(1)
        $second = $doc.Footnotes.Item(2).Range.OMaths.Item(1)
        Test-Pair $first $second -Notes
        Test-Opening $second
        Test-Opening $first $source
    }
    E8 = {
        $doc.Content.Text = 'ab cd'
        $header = $doc.Sections.Item(1).Headers.Item(1)
        $header.Range.Text = 'ab cd'
        Paste-Equation $doc.Range(2, 2) $source
        (Get-Caret $header.Range 2).Select()
        Insert-EditorText $source
        $main = $doc.OMaths.Item(1)
        $other = $header.Range.OMaths.Item(1)
        Test-Pair $main $other
        Test-Opening $main
        Test-Opening $other $source
    }
    E9 = {
        $other = $script:HarnessWord.Documents.Add()
        $other.Content.Text = 'ab cd'
        Paste-Equation $other.Range(2, 2) $source
        $doc.Activate()
        Insert-Inline
        Test-Pair $doc.OMaths.Item(1) $other.OMaths.Item(1)
        $other.Activate()
        Test-Opening $other.OMaths.Item(1)
        $doc.Activate()
        Test-Opening $doc.OMaths.Item(1) $source
    }
    E10 = {
        Insert-Inline
        Test-Opening $doc.OMaths.Item(1) -Macros ([CorrectEqn.Core.Latex.LatexMacros]::Parse($vect))
    }
    E11 = {
        $text = '\vect x  +y'
        Insert-Inline $text ([CorrectEqn.Core.Latex.LatexMacros]::Parse($vect))
        Test-Opening $doc.OMaths.Item(1) $text ([CorrectEqn.Core.Latex.LatexMacros]::Parse("% c`n$vect"))
    }
    E12 = {
        $failNextRemember.SetValue($null, $true)
        Insert-Inline
        Test-Equal $isHolding.GetValue($null) $false 'held after failure'
        Test-Opening $doc.OMaths.Item(1)
        $null = $doc.Undo(1)
        Test-Equal $doc.Content.Text "ab cd`r" 'text after one Undo'
    }
    E13 = {
        Insert-Inline 'x'
        Remove-SurroundingText
        Test-Opening $doc.OMaths.Item(1) -WholeParagraph
    }
    E14 = {
        Insert-Inline '$x  $'
        Remove-SurroundingText
        Test-Opening $doc.OMaths.Item(1) '$x  $' -WholeParagraph
    }
    E15 = {
        Insert-Numbered
        Test-Opening $doc.OMaths.Item(1) $numberedB
        $doc.Range(0, 0).InsertParagraphBefore()
        Paste-Equation $doc.Range(0, 0) $numberedA
        $row = Get-LabelRow 'eq:b'
        Test-Equal $row.GetType().GetProperty('Number', $flags).GetValue($row) '2' 'renumbered eq:b'
        Test-Opening $doc.OMaths.Item(2)
    }
    E16 = {
        Insert-Inline
        Test-Opening $doc.OMaths.Item(1) $source
        Insert-EditorText 'y_j ' -Replacing
        Test-Opening $doc.OMaths.Item(1) 'y_j '
    }
    E17 = {
        Insert-Inline
        $end = $doc.Content.End - 1
        $doc.Range($end, $end).Select()
        Insert-EditorText '\ref{eq:none}' -Refusal 'CorrectEqn: Label not found: eq:none'
        Test-Opening $doc.OMaths.Item(1) $source
    }
    E18 = {
        $doc.Content.Text = "`rab cd"
        Paste-Equation $doc.Range(0, 0) $numberedA
        (Get-Caret $doc.Paragraphs.Last.Range 2).Select()
        Insert-EditorText $source
        $end = $doc.Content.End - 1
        $doc.Range($end, $end).Select()
        Insert-EditorText '\eqref{eq:a}'
        Test-Opening $doc.OMaths.Item(2)
    }
    E19 = {
        Insert-Inline
        Close-HarnessDocument $doc
        $other = $script:HarnessWord.Documents.Add()
        $other.Content.Text = 'ab cd'
        Paste-Equation $other.Range(2, 2) $source
        Test-Opening $other.OMaths.Item(1)
    }
    E20 = {
        Insert-Inline
        $other = $script:HarnessWord.Documents.Add()
        $null = $documentClosing.Invoke($null, [object[]]@($other))
        Test-Equal $isHolding.GetValue($null) $true 'held after closing B'
        $null = $documentClosing.Invoke($null, [object[]]@($doc))
        Test-Equal $isHolding.GetValue($null) $false 'held after closing A'
        Close-HarnessDocument $doc
    }
    E23 = {
        Insert-Numbered
        $row = Get-LabelRow 'eq:b'
        $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $row, 'eq:c')
        Test-Equal ($renameLabel.Invoke($null, $arguments)) $null 'RenameLabel refusal'
        $null = Get-LabelRow 'eq:c'
        Test-Opening $doc.OMaths.Item(1)
    }
    E24 = {
        $doc.Content.Text = 'ab cd'
        $doc.Range(3, 3).Select()
        $question = "CorrectEqn: This cannot be converted as written, but it can after correcting this name: /  / \alhpa $([char]0x2192) \alpha / Nothing else is changed. / Correct it and convert? [answered Yes]"
        Insert-EditorText '$\alhpa$' -AcceptedQuestion $question
        Test-Equal $doc.OMaths.Count 1 'inserted equation count'
        Test-Opening $doc.OMaths.Item(1) '$\alpha$'
    }
}

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($false))
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $coversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $readEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $insertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $last = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion')
    $forget = $last.GetMethod('Forget', $flags)
    $documentClosing = $last.GetMethod('DocumentClosing', $flags)
    $failNextRemember = $last.GetProperty('FailNextRemember', $flags)
    $isHolding = $last.GetProperty('IsHolding', $flags)
    $view = $addin.GetType('CorrectEqn.Numbering.EquationLabelView')
    $readRows = $view.GetMethod('ReadRows', $flags)
    $renameLabel = $view.GetMethod('RenameLabel', $flags)
    foreach ($name in $Case) {
        Write-Output "== $name"
        $doc = $script:HarnessWord.Documents.Add()
        try { & $cases[$name] }
        catch {
            Write-Output "  FAIL: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"
            $failedCases += $name
        }
        finally {
            $null = $forget.Invoke($null, @())
            $failNextRemember.SetValue($null, $false)
            foreach ($open in @($script:HarnessWord.Documents)) { Close-HarnessDocument $open }
        }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
