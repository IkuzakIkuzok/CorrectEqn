<#
.SYNOPSIS
Checks conversion, paste, editor insertion and the Labels window with content controls in hidden Word.

.DESCRIPTION
Close Word first and use a test automation build. The harness answers message boxes automatically.
Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-ContentControls.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-ContentControls.ps1 -Case C1,C2
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$insertionRefused = 'Word does not allow inserting here: the place is in a content control that does not accept it, or editing of the document is restricted.'
$coveredControlTracked = 'A range that covers a whole content control cannot be converted while Track Changes is on. Turn Track Changes off and try again.'
$displayInContentControl = 'A display equation cannot be placed in a content control that holds only its paragraph: Word reads it as an inline equation when the document is opened again. Remove the content control, or write the LaTeX as an inline equation.'
$italicX = [char]::ConvertFromUtf32(0x1D465)
$italicY = [char]::ConvertFromUtf32(0x1D466)
$inline = 'see $x+1$ here'
$replacement = '\begin{equation}b\label{a}\end{equation}'

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) {
        $script:failures += "$what expected [$(Format-StoryText $expected)], got [$(Format-StoryText $actual)]"
    }
}

function Find-Range([string]$text) {
    $range = $doc.Content
    if (-not $range.Find.Execute($text)) { throw "Setup: could not find $text" }
    return $range
}

function Get-Caret([string]$text = 'x+1') {
    $position = (Find-Range $text).Start + 1
    return $doc.Range($position, $position)
}

function Add-Control([int]$type, $range, [switch]$LockContents, [switch]$LockControl) {
    if ($type -eq 7) {
        # Word accepts a group only on the selection.
        $range.Select()
        return $script:HarnessWord.Selection.Range.ContentControls.Add(7)
    }
    $control = $doc.ContentControls.Add($type, $range)
    if ($type -in 3, 4) { [void]$control.DropdownListEntries.Add('item') }
    if ($LockContents) { $control.LockContents = $true }
    if ($LockControl) { $control.LockContentControl = $true }
    return $control
}

function Get-CoveredRange($control) {
    $range = $control.Range.Duplicate
    $range.SetRange($range.Start - 1, $range.End + 1)
    return $range
}

function Get-ControlState {
    $items = foreach ($control in $doc.ContentControls) {
        "$([int]$control.Type) at $($control.Range.Start)-$($control.Range.End)"
    }
    return "$($doc.ContentControls.Count): $($items -join ', ')"
}

function Test-Refusal([scriptblock]$operation, [string]$message = $insertionRefused) {
    $text = $doc.Content.Text
    $maths = $doc.OMaths.Count
    $controls = Get-ControlState
    $messages = @(& $operation)
    Test-Equal $messages.Count 1 'message count'
    Test-Equal ($messages -join ' | ') "CorrectEqn: $message" 'message'
    Test-Equal $doc.Content.Text $text 'text after refusal'
    Test-Equal $doc.OMaths.Count $maths 'equations after refusal'
    Test-Equal (Get-ControlState) $controls 'controls after refusal'
}

function Test-NoMessages($messages) {
    Test-Equal $messages.Count 0 "message count ($($messages -join ' | '))"
}

function Test-Range($range, [int]$start, [int]$end, [string]$what) {
    Test-Equal $range.Start $start "$what start"
    Test-Equal $range.End $end "$what end"
}

function Test-Control([int]$type, [int]$start, [int]$end) {
    Test-Equal $doc.ContentControls.Count 1 'controls'
    $control = $doc.ContentControls.Item(1)
    Test-Equal ([int]$control.Type) $type 'control type'
    Test-Range $control.Range $start $end 'control'
}

function Test-Equation([int]$type, [switch]$InControl) {
    Test-Equal $doc.OMaths.Count 1 'equations'
    $math = $doc.OMaths.Item(1)
    Test-Equal ([int]$math.Type) $type 'equation type'
    if ($InControl) {
        Test-Equal $doc.ContentControls.Count 1 'controls'
        Test-Equal $math.Range.ParentContentControl.ID $doc.ContentControls.Item(1).ID 'equation parent control'
    }
}

function Test-InlineInControl([int]$end) {
    Test-Equation 1 -InControl
    Test-Range $doc.OMaths.Item(1).Range 5 $end 'equation'
    Test-Control 0 5 $end
}

function Invoke-Editor($range, [string]$text, [switch]$Replacing, [switch]$Setup, [switch]$Refused) {
    $range.Select()
    Test-NoMessages @([CorrectEqnHarness.DialogWatcher]::Take())
    $covers = $Setup -or $coversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $conditions = $conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
    $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $text, [bool]$Replacing, $conditions)
    $result = $insertFromEditor.Invoke($null, $arguments)
    Test-Equal $result (-not $Refused) 'InsertFromEditor result'
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    return [CorrectEqnHarness.DialogWatcher]::Take()
}

function Add-NumberedEquation([string]$latex = '\begin{equation}a\label{a}\end{equation}') {
    Test-NoMessages @(Invoke-Editor $doc.Range(0, 0) $latex -Setup)
}

function Add-ReferenceControl([int]$type) {
    Add-NumberedEquation
    $end = $doc.Content.End - 1
    $doc.Range($end, $end).InsertAfter('see \ref{a} here')
    return Add-Control $type (Find-Range '\ref{a}')
}

function Get-LabelRows {
    return $readRows.Invoke($null, [object[]]@($doc.Paragraphs.Item(1).Range))
}

function Test-Logo([int]$type, [switch]$Covered) {
    $doc.Content.Text = 'see \TeX here'
    $control = Add-Control $type (Find-Range '\TeX')
    $target = if ($Covered) { Get-CoveredRange $control } else { $control.Range }
    Test-NoMessages @(Invoke-Conversion $target)
    Test-Equal $doc.Content.Text "see TEX here`r" 'logo text'
    Test-Control $type 5 8
}

function Test-CoveredPaste([switch]$LockControl, [switch]$Editor) {
    $doc.Content.Text = 'see x+1 here'
    $control = Add-Control 0 (Find-Range 'x+1') -LockControl:$LockControl
    $id = $control.ID
    Test-Range $control.Range 5 8 'initial control'
    if ($Editor) { Test-NoMessages @(Invoke-Editor $doc.Range(4, 9) '$y$') }
    else { Test-NoMessages @(Invoke-Paste $doc.Range(4, 9) '$y$') }
    Test-InlineInControl 7
    Test-Equal $doc.ContentControls.Item(1).ID $id 'control ID'
    if ($LockControl) { Test-Equal $doc.ContentControls.Item(1).LockContentControl $true 'LockContentControl' }
}

function Test-Saved([scriptblock]$check) {
    $folder = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-ContentControls-' + [guid]::NewGuid().ToString('N'))
    $path = Join-Path $folder 'control.docx'
    $null = New-Item -ItemType Directory -Path $folder
    try {
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $script:doc = $null
        $reopened = $script:HarnessWord.Documents.Open([string]$path)
        try {
            $doc = $reopened
            & $check
        }
        finally { Close-HarnessDocument $reopened }
    }
    finally {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
        [IO.Directory]::Delete($folder)
    }
}

# Each script block starts with a new document, including variants of the same case.
$cases = [ordered]@{
    C1 = {
        $doc.Content.Text = $inline
        $control = Add-Control 0 (Find-Range '$x+1$')
        Test-Range $control.Range 5 10 'initial control'
        Test-NoMessages @(Invoke-Conversion (Get-Caret))
        Test-InlineInControl 9
        Test-Equal $doc.Content.Text "see $italicX+1 here`r" 'text'
    }
    C2 = {
        $doc.Content.Text = 'name see $x+1$ here'
        $null = Add-Control 1 (Find-Range 'name')
        Test-NoMessages @(Invoke-Conversion (Get-Caret))
        Test-Equation 1
        Test-Range $doc.OMaths.Item(1).Range 11 15 'equation'
        Test-Control 1 1 5
        Test-Equal $doc.ContentControls.Item(1).Range.Text 'name' 'control text'
    }
    C3 = {
        $doc.Content.Text = 'see $x+1$ here name'
        $null = Add-Control 0 (Find-Range 'name')
        Test-NoMessages @(Invoke-Conversion (Get-Caret))
        Test-Equation 1
        Test-Range $doc.OMaths.Item(1).Range 4 8 'equation'
        Test-Control 0 15 19
        Test-Equal $doc.ContentControls.Item(1).Range.Text 'name' 'control text'
    }
    C4 = {
        $doc.Content.Text = $inline
        $null = Add-Control 7 $doc.Paragraphs.Item(1).Range
        Test-Refusal { Invoke-Conversion (Get-Caret) }
    }
    C5 = {
        $doc.Content.Text = $inline
        $control = Add-Control 0 (Find-Range '+1$ he')
        Test-Range $control.Range 7 13 'initial control'
        Test-Refusal { Invoke-Conversion (Get-Caret) } 'No equation to convert was found at the cursor.'
    }
    C6 = {
        $doc.Content.Text = 'see \ref{a} here'
        $null = Add-Control 0 (Find-Range 'see')
        Test-Refusal { Invoke-Conversion (Get-Caret 'ref') } 'Label not found: a'
    }
    C7 = @(
        {
            Add-NumberedEquation
            $null = Add-Control 0 $doc.Paragraphs.Item(1).Range
            Test-Equal @(Get-LabelRows).Count 1 'rows in paragraph control'
        }
        {
            Add-NumberedEquation
            $null = Add-Control 0 $doc.OMaths.Item(1).Range
            Test-Equal @(Get-LabelRows).Count 1 'rows in equation control'
        }
        {
            Add-NumberedEquation
            $null = Add-Control 7 $doc.Paragraphs.Item(1).Range
            Test-Equal @(Get-LabelRows).Count 1 'rows in group'
        }
    )
    C8 = {
        Add-NumberedEquation '\begin{align}a\label{a}\\b\label{b}\end{align}'
        $null = Add-Control 0 $doc.Paragraphs.Item(1).Range
        Test-Equal @(Get-LabelRows).Count 2 'align rows'
    }
    C9 = {
        Add-NumberedEquation
        $null = Add-Control 0 $doc.Paragraphs.Item(1).Range -LockContents
        $rows = @(Get-LabelRows)
        Test-Equal $rows.Count 1 'rows'
        $result = $renameLabel.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $rows[0], 'b'))
        Test-Equal $result $null 'RenameLabel result'
        Test-Equal $doc.Bookmarks.Count 1 'bookmarks'
        Test-Equal $doc.Bookmarks.Item(1).Name 'CEq_b' 'bookmark name'
        Test-Equal $doc.ContentControls.Count 1 'controls'
    }
    C10 = {
        $doc.Content.Text = $inline
        $control = Add-Control 1 (Find-Range '$x+1$')
        Test-Refusal { Invoke-Conversion $control.Range }
    }
    C11 = {
        $doc.Content.Text = $inline
        $control = Add-Control 0 (Find-Range '$x+1$') -LockContents
        Test-Refusal { Invoke-Conversion $control.Range }
    }
    C12 = {
        $doc.Content.Text = $inline
        $null = Add-Control 7 $doc.Paragraphs.Item(1).Range
        Test-Refusal { Invoke-Conversion (Find-Range '$x+1$') }
    }
    C13 = {
        $control = Add-ReferenceControl 1
        Test-Refusal { Invoke-Conversion $control.Range }
    }
    C14 = {
        $doc.Content.Text = 'see  here'
        $control = Add-Control 1 $doc.Range(4, 4)
        Test-Refusal { Invoke-Paste $control.Range '$x$' }
    }
    C15 = {
        $doc.Content.Text = 'see  here'
        $control = Add-Control 0 $doc.Range(4, 4) -LockContents
        Test-Refusal { Invoke-Paste $control.Range '$x$' }
    }
    C16 = {
        $doc.Content.Text = 'see  here'
        $control = Add-Control 1 $doc.Range(4, 4)
        Test-Refusal { Invoke-Editor $control.Range '$x$' -Refused }
    }
    C17 = @(
        {
            $doc.Content.Text = $inline
            $control = Add-Control 6 (Find-Range '$x+1$')
            Test-Refusal { Invoke-Conversion $control.Range }
        }
        {
            $doc.Content.Text = $inline
            $control = Add-Control 3 (Find-Range '$x+1$')
            Test-Refusal { Invoke-Conversion $control.Range }
        }
    )
    C18 = {
        $doc.Content.Text = $inline
        $null = Add-Control 1 (Find-Range '$x+1$')
        Test-Refusal { Invoke-Conversion (Get-Caret) }
    }
    C19 = { Test-Logo 1 }
    C20 = @(
        {
            $doc.Content.Text = 'x+1'
            $null = Add-Control 0 (Find-Range 'x+1')
            Test-Refusal { Invoke-Conversion $doc.Paragraphs.Item(1).Range } $displayInContentControl
            [void]$doc.Undo(1)
            Test-Equal $doc.ContentControls.Count 0 'controls after undo'
        }
        {
            $doc.Content.Text = "x+1`rnext"
            $null = Add-Control 0 (Find-Range 'x+1')
            Test-Refusal { Invoke-Conversion $doc.Paragraphs.Item(1).Range } $displayInContentControl
        }
    )
    C21 = {
        $doc.Content.Text = 'x+1'
        $null = Add-Control 1 (Find-Range 'x+1')
        Test-Refusal { Invoke-Conversion $doc.Paragraphs.Item(1).Range } $displayInContentControl
        [void]$doc.Undo(1)
        Test-Equal $doc.ContentControls.Count 0 'controls after undo'
    }
    C22 = {
        $doc.Content.Text = 'x+1'
        $null = Add-Control 0 (Find-Range 'x+1') -LockControl
        Test-Refusal { Invoke-Conversion $doc.Paragraphs.Item(1).Range } $displayInContentControl
    }
    C23 = {
        $doc.Content.Text = $inline
        $control = Add-Control 0 (Find-Range '$x+1$')
        Test-NoMessages @(Invoke-Conversion (Get-CoveredRange $control))
        Test-InlineInControl 9
    }
    C24 = { Test-CoveredPaste }
    C25 = { Test-Logo 0 -Covered }
    C26 = {
        $control = Add-ReferenceControl 0
        Test-NoMessages @(Invoke-Conversion (Get-CoveredRange $control))
        Test-Equal $doc.ContentControls.Count 1 'controls'
        $contents = $doc.ContentControls.Item(1).Range
        Test-Equal $contents.Text '1' 'reference text'
        Test-Equal $contents.Fields.Count 1 'reference fields'
    }
    C27 = {
        Add-NumberedEquation
        $null = Add-Control 0 $doc.Paragraphs.Item(1).Range
        Test-NoMessages @(Invoke-Editor $doc.OMaths.Item(1).Range $replacement -Replacing)
        Test-Equation 0
        Test-Control 0 1 36
    }
    C28 = {
        Add-NumberedEquation
        $null = Add-Control 0 $doc.Paragraphs.Item(1).Range -LockContents
        Test-Refusal { Invoke-Editor $doc.OMaths.Item(1).Range $replacement -Replacing -Refused }
        [void]$doc.Undo(1)
        Test-Equal $doc.ContentControls.Item(1).LockContents $false 'LockContents after undo'
    }
    C29 = {
        $doc.Content.Text = $inline
        $control = Add-Control 0 (Find-Range '$x+1$') -LockControl
        Test-NoMessages @(Invoke-Conversion (Get-CoveredRange $control))
        Test-InlineInControl 9
        Test-Equal $doc.ContentControls.Item(1).LockContentControl $true 'LockContentControl'
    }
    C30 = {
        $doc.Content.Text = 'see x+1 here'
        $control = Add-Control 0 (Find-Range 'x+1') -LockControl
        Test-Range $control.Range 5 8 'initial control'
        Test-Refusal { Invoke-Paste $doc.Range(0, 9) '$y$' }
    }
    C31 = {
        $doc.Content.Text = 'see x+1 here'
        $control = Add-Control 0 (Find-Range 'x+1')
        $id = $control.ID
        Test-NoMessages @(Invoke-Paste $doc.Range(4, 9) '$y$')
        Test-InlineInControl 7
        [void]$doc.Undo(1)
        Test-Equal $doc.Content.Text "see x+1 here`r" 'text after undo'
        Test-Equal $doc.OMaths.Count 0 'equations after undo'
        Test-Control 0 5 8
        Test-Equal $doc.ContentControls.Item(1).ID $id 'control ID after undo'
    }
    C32 = {
        $doc.Content.Text = 'x+1 y'
        $null = Add-Control 0 (Find-Range 'x+1')
        Test-NoMessages @(Invoke-Conversion $doc.Paragraphs.Item(1).Range)
        Test-Equation 0
        Test-Equal $doc.ContentControls.Count 0 'controls'
    }
    C33 = {
        $doc.Content.Text = "before`rx+1`rafter"
        $null = Add-Control 0 $doc.Range(0, $doc.Paragraphs.Item(3).Range.End - 1)
        Test-NoMessages @(Invoke-Conversion $doc.Paragraphs.Item(2).Range)
        Test-Equation 0 -InControl
        Test-Saved { Test-Equation 0 -InControl }
    }
    C34 = {
        $doc.Content.Text = 'body'
        $note = $doc.Footnotes.Add($doc.Range(4, 4))
        $note.Range.Text = 'see x+1 here'
        $source = $note.Range.Duplicate
        if (-not $source.Find.Execute('x+1')) { throw 'Setup: missing footnote text' }
        $control = Add-Control 0 $source
        $target = $note.Range.Duplicate
        $target.SetRange($control.Range.Start - 1, $control.Range.End + 1)
        Test-NoMessages @(Invoke-Paste $target '$y$')
        Test-Equal $note.Range.Text "see $italicY here" 'footnote text'
        Test-Equal $note.Range.OMaths.Count 1 'footnote equations'
        Test-Equal $note.Range.ContentControls.Count 1 'footnote controls'
        Test-Equal $note.Range.ContentControls.Item(1).Range.OMaths.Count 1 'equations in footnote control'
    }
    C35 = {
        $table = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        $table.Cell(1, 1).Range.Text = 'x+1'
        $cell = $table.Cell(1, 1).Range
        $control = Add-Control 0 $doc.Range($cell.Start, $cell.End - 1)
        Test-Range $control.Range 1 4 'initial control'
        Test-Refusal { Invoke-Conversion $doc.Range(0, 5) } $displayInContentControl
    }
    C36 = {
        $table = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        $table.Cell(1, 1).Range.Text = $inline
        $null = Add-Control 0 (Find-Range '$x+1$')
        Test-NoMessages @(Invoke-Conversion (Get-Caret))
        Test-InlineInControl 9
    }
    C37 = { Test-Logo 1 -Covered }
    C38 = {
        $control = Add-ReferenceControl 1
        Test-Refusal { Invoke-Conversion (Get-CoveredRange $control) }
    }
    C39 = {
        $doc.Content.Text = 'see x+1 here'
        $control = Add-Control 1 (Find-Range 'x+1')
        Test-Refusal { Invoke-Paste (Get-CoveredRange $control) '$y$' }
        [void]$doc.Undo(1)
        Test-Equal $doc.ContentControls.Count 0 'controls after undo'
    }
    C40 = @(
        {
            $doc.Content.Text = $inline
            $control = Add-Control 4 (Find-Range '$x+1$')
            Test-Refusal { Invoke-Conversion $control.Range }
        }
        {
            $doc.Content.Text = $inline
            $control = Add-Control 4 (Find-Range '$x+1$')
            Test-Refusal { Invoke-Conversion (Get-CoveredRange $control) }
        }
    )
    C41 = {
        $doc.Content.Text = $inline
        $control = Add-Control 0 (Find-Range '$x+1$') -LockContents
        Test-Refusal { Invoke-Conversion (Get-CoveredRange $control) }
    }
    C42 = {
        $doc.Content.Text = 'see x+1 here'
        $control = Add-Control 0 (Find-Range 'x+1')
        Test-Range $control.Range 5 8 'initial control'
        $doc.TrackRevisions = $true
        Test-Refusal { Invoke-Paste $doc.Range(4, 9) '$y$' } $coveredControlTracked
        Test-Equal $doc.Revisions.Count 0 'revisions'
    }
    C43 = {
        Add-NumberedEquation '\begin{equation}a\end{equation}'
        $null = Add-Control 0 $doc.Paragraphs.Item(1).Range
        $doc.TrackRevisions = $true
        Test-Refusal {
            Invoke-Editor $doc.OMaths.Item(1).Range '\begin{equation}b\end{equation}' -Replacing -Refused
        } $coveredControlTracked
        Test-Equal $doc.Revisions.Count 0 'revisions'
    }
    C44 = {
        $doc.Content.Text = 'x+1'
        $null = Add-Control 0 (Find-Range 'x+1')
        $doc.TrackRevisions = $true
        Test-Refusal { Invoke-Conversion $doc.Paragraphs.Item(1).Range } $displayInContentControl
        Test-Equal $doc.Revisions.Count 0 'revisions'
    }
    C45 = {
        $doc.Content.Text = $inline
        $control = Add-Control 1 (Find-Range '$x+1$')
        $doc.TrackRevisions = $true
        Test-Refusal { Invoke-Conversion (Get-CoveredRange $control) }
        Test-Equal $doc.Revisions.Count 0 'revisions'
    }
    C46 = {
        Test-CoveredPaste
        $selection = $script:HarnessWord.Selection
        Test-Range $selection.Range 7 7 'caret'
        Test-Equal $selection.Range.ParentContentControl.ID $doc.ContentControls.Item(1).ID 'caret parent control'
        $selection.TypeText('z')
        Test-Equal $doc.Content.Text "see ${italicY}z here`r" 'text after typing'
        Test-Equation 1 -InControl
        Test-Range $doc.OMaths.Item(1).Range 5 7 'equation after typing'
        Test-Control 0 5 8
    }
    C47 = @(
        { Test-CoveredPaste -LockControl }
        { Test-CoveredPaste -LockControl -Editor }
    )
    C48 = {
        Test-CoveredPaste
        Test-Saved { Test-InlineInControl 7 }
    }
}

# powershell -File passes "-Case C1,C2" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) {
    if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" }
}

$failed = 0
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = $script:HarnessConvert.DeclaringType.Assembly
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($false))
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $coversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $insertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $labels = $addin.GetType('CorrectEqn.Numbering.EquationLabelView')
    $readRows = $labels.GetMethod('ReadRows', $flags)
    $renameLabel = $labels.GetMethod('RenameLabel', $flags)

    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        foreach ($variant in $cases[$name]) {
            $doc = $script:HarnessWord.Documents.Add()
            try {
                $doc.TrackRevisions = $false
                & $variant
            }
            catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
            finally { if ($null -ne $doc) { Close-HarnessDocument $doc } }
        }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        $failed += $script:failures.Count
    }
}
finally { Stop-ConversionHarness }

Write-Output "== $($Case.Count) cases, $failed failures"
if ($failed) { exit 1 }
