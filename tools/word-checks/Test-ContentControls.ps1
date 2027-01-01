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
$italicQ = [char]::ConvertFromUtf32(0x1D45E)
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

function Test-ControlCaret([int]$position, $id) {
    $selection = $script:HarnessWord.Selection
    Test-Range $selection $position $position 'caret'
    Test-Equal $selection.Range.ParentContentControl.ID $id 'caret parent control'
}

function Test-InlineState([string]$text, [int]$start, [int]$end, [int]$controlEnd, [int]$revisions, [int]$controlStart = 5) {
    Test-Equal $doc.Content.Text "$text`r" 'text'
    Test-Equation 1 -InControl
    Test-Range $doc.OMaths.Item(1).Range $start $end 'equation'
    Test-Control 0 $controlStart $controlEnd
    Test-Equal $doc.Revisions.Count $revisions 'revisions'
}

function Test-Restored([string]$text, $id, [int]$end, [int]$start = 5) {
    Test-Equal $doc.Content.Text "$text`r" 'restored text'
    Test-Control 0 $start $end
    Test-Equal $doc.ContentControls.Item(1).ID $id 'restored control ID'
    Test-Equal $doc.OMaths.Count 0 'restored equations'
    Test-Equal $doc.Revisions.Count 0 'restored revisions'
}

function Test-Insertion([int]$start, [int]$end) {
    Test-Equal $doc.Revisions.Count 1 'revisions'
    $revision = $doc.Revisions.Item(1)
    Test-Equal ([int]$revision.Type) 1 'insertion type'
    Test-Range $revision.Range $start $end 'insertion'
}

function Test-Replacement([int]$start, [int]$middle, [int]$end, [string]$deleted = '$x+1$') {
    Test-Equal $doc.Revisions.Count 2 'revisions'
    $insertion = $doc.Revisions.Item(1)
    $deletion = $doc.Revisions.Item(2)
    Test-Equal ([int]$insertion.Type) 1 'insertion type'
    Test-Range $insertion.Range $start $middle 'insertion'
    Test-Equal ([int]$deletion.Type) 2 'deletion type'
    Test-Range $deletion.Range $middle $end 'deletion'
    Test-Equal $deletion.Range.Text $deleted 'deleted text'
}

function Test-TrackedConversion([string]$action, [string]$inside = '$x+1$', [int]$start = 5, [int]$controlEnd = 10,
        [switch]$Caret, [switch]$Covered, [switch]$LockControl) {
    $original = "see $inside here"
    $doc.Content.Text = $original
    $control = Add-Control 0 (Find-Range $inside) -LockControl:$LockControl
    $id = $control.ID
    Test-Control 0 5 $controlEnd
    $doc.TrackRevisions = $true
    $target = if ($Caret) { Get-Caret }
    elseif ($Covered) { Get-CoveredRange $control }
    elseif ($inside -eq '$x+1$') { $control.Range }
    else { Find-Range '$x+1$' }
    Test-NoMessages @(Invoke-Conversion $target)
    if ($LockControl) { Test-Equal $doc.ContentControls.Item(1).LockContentControl $true 'LockContentControl' }
    Test-TrackedResult $action $original $id $start $controlEnd
    if ($LockControl) { Test-Equal $doc.ContentControls.Item(1).LockContentControl $true 'restored LockContentControl' }
}

function Test-TrackedResult([string]$action, [string]$original, $id, [int]$start, [int]$controlEnd, [int]$controlStart = 5) {
    # The four Word positions of the equation precede the five positions of the deletion.
    $end = $start + 4
    $tracked = $original.Replace('$x+1$', ($italicX + '+1$x+1$'))
    Test-InlineState $tracked $start $end ($controlEnd + 4) 2 $controlStart
    Test-Replacement $start $end ($end + 5)
    Test-ControlCaret $end $id

    if ($action -eq 'Reopen') {
        Test-Saved {
            Test-InlineState $tracked $start $end ($controlEnd + 4) 2 $controlStart
            Test-Replacement $start $end ($end + 5)
            $doc.Revisions.RejectAll()
            Test-Restored $original $id $controlEnd $controlStart
        }
        return
    }
    if ($action -eq 'Accept') {
        $doc.Revisions.AcceptAll()
        Test-InlineState ($original.Replace('$x+1$', "$italicX+1")) $start $end ($controlEnd - 1) 0 $controlStart
        return
    }
    if ($action -eq 'Undo') { [void]$doc.Undo(1) }
    else { $doc.Revisions.RejectAll() }
    Test-Restored $original $id $controlEnd $controlStart
}

function Test-MiddlePaste([string]$action) {
    $doc.Content.Text = 'see y z here'
    $id = (Add-Control 0 (Find-Range 'y z')).ID
    $tracked = $action -ne 'Untracked'
    $doc.TrackRevisions = $tracked
    $position = (Find-Range 'z').Start
    Test-NoMessages @(Invoke-Paste $doc.Range($position, $position) '$y$')
    Test-InlineState "see y $($italicY)z here" 7 9 10 ([int]$tracked)
    Test-ControlCaret 9 $id
    if (!$tracked) { return }
    Test-Insertion 7 9
    if ($action -eq 'Undo') { [void]$doc.Undo(1) }
    else { $doc.Revisions.RejectAll() }
    Test-Restored 'see y z here' $id 8
}

function Test-EquationReplacement([switch]$Editor, [switch]$Accept) {
    $doc.Content.Text = $inline
    $control = Add-Control 0 (Find-Range '$x+1$')
    $id = $control.ID
    Test-NoMessages @(Invoke-Conversion $control.Range)
    Test-InlineState "see $italicX+1 here" 5 9 9 0
    $doc.TrackRevisions = $true
    if ($Editor) { Test-NoMessages @(Invoke-Editor $doc.OMaths.Item(1).Range '$y$' -Replacing) }
    else { Test-NoMessages @(Invoke-Paste $doc.OMaths.Item(1).Range '$y$') }
    Test-InlineState "see $italicY$italicX+1 here" 5 11 11 2
    Test-Replacement 5 7 11 "$italicX+1"
    Test-ControlCaret 11 $id
    if ($Accept) {
        $doc.Revisions.AcceptAll()
        Test-InlineState "see $italicY here" 5 7 7 0
    }
    else {
        $doc.Revisions.RejectAll()
        Test-InlineState "see $italicX+1 here" 5 9 9 0
    }
}

function Test-ExistingDeletion([switch]$Undo) {
    $doc.Content.Text = 'see y $x+1$ z here'
    $id = (Add-Control 0 (Find-Range 'y $x+1$ z')).ID
    $doc.TrackRevisions = $true
    (Find-Range '+').Text = ''
    Test-NoMessages @(Invoke-Conversion (Find-Range '$x+1$'))
    Test-InlineState ('see y ' + $italicX + '1$x+1$ z here') 7 10 17 2
    Test-Replacement 7 10 15
    if ($Undo) {
        [void]$doc.Undo(1)
        Test-Equal $doc.Content.Text ('see y $x+1$ z here' + "`r") 'text after undo'
        Test-Control 0 5 14
        Test-Equal $doc.ContentControls.Item(1).ID $id 'control ID after undo'
        Test-Equal $doc.OMaths.Count 0 'equations after undo'
        Test-Equal $doc.Revisions.Count 1 'revisions after undo'
        $deletion = $doc.Revisions.Item(1)
        Test-Equal ([int]$deletion.Type) 2 'original deletion type'
        Test-Range $deletion.Range 9 10 'original deletion'
        Test-Equal $deletion.Range.Text '+' 'original deletion text'
    }
    else {
        $doc.Revisions.RejectAll()
        Test-Restored 'see y $x+1$ z here' $id 14
    }
}

function Test-NestedControls([int]$outerType, [int]$outerStart, [int]$outerEnd, [int]$innerEnd) {
    Test-Equal $doc.ContentControls.Count 2 'controls'
    $outer = $doc.ContentControls.Item(1)
    $inner = $doc.ContentControls.Item(2)
    Test-Equal ([int]$outer.Type) $outerType 'outer control type'
    Test-Range $outer.Range $outerStart $outerEnd 'outer control'
    Test-Equal ([int]$inner.Type) 0 'inner control type'
    Test-Range $inner.Range 6 $innerEnd 'inner control'
}

function Test-NestedEquation([int]$end, $id) {
    Test-Equation 1
    $range = $doc.OMaths.Item(1).Range
    Test-Range $range 6 $end 'equation'
    Test-Equal $range.ParentContentControl.ID $id 'equation parent control'
}

function Find-StoryRange($story, [string]$text) {
    $range = $story.Duplicate
    if (!$range.Find.Execute($text)) { throw "Setup: could not find $text in story" }
    return $range
}

function Test-FootnoteConversion([switch]$Accept) {
    $doc.Content.Text = 'body'
    $note = $doc.Footnotes.Add($doc.Range(4, 4))
    $note.Range.Text = 'see $x+1$'
    $control = Add-Control 0 (Find-StoryRange $note.Range '$x+1$')
    $doc.TrackRevisions = $true
    Test-NoMessages @(Invoke-Conversion $control.Range)
    Test-Equal $note.Range.Text ('see ' + $italicX + '+1$x+1$') 'footnote text'
    Test-Equal $note.Range.Paragraphs.Count 1 'footnote paragraphs'
    Test-Equal $note.Range.OMaths.Count 1 'footnote equations'
    Test-Equal $control.Range.Text ($italicX + '+1$x+1$') 'control text'
    Test-Equal $note.Range.Revisions.Count 2 'footnote revisions'
    if ($Accept) {
        $note.Range.Revisions.AcceptAll()
        Test-Equal $note.Range.Text "see $italicX+1" 'accepted footnote'
        Test-Equal $control.Range.Text "$italicX+1" 'accepted control'
        Test-Equal $note.Range.OMaths.Count 1 'accepted equations'
    }
    else {
        $note.Range.Revisions.RejectAll()
        Test-Equal $note.Range.Text 'see $x+1$' 'restored footnote'
        Test-Equal $control.Range.Text '$x+1$' 'restored control'
        Test-Equal $note.Range.OMaths.Count 0 'restored equations'
    }
    Test-Equal $note.Range.Revisions.Count 0 'remaining footnote revisions'
}

function Test-GroupedConversion([switch]$Caret, [switch]$Tracked) {
    $doc.Content.Text = $inline
    $null = Add-Control 0 (Find-Range '$x+1$')
    $null = Add-Control 7 $doc.Paragraphs.Item(1).Range
    $inner = $doc.ContentControls.Item(2)
    $id = $inner.ID
    $doc.TrackRevisions = [bool]$Tracked
    $target = if ($Caret) { Get-Caret } else { $inner.Range }
    Test-NoMessages @(Invoke-Conversion $target)
    Test-NestedEquation 10 $id
    if ($Tracked) {
        Test-NestedControls 7 1 21 15
        Test-Replacement 6 10 15
        $doc.Revisions.RejectAll()
        Test-Equal $doc.Content.Text "$inline`r" 'restored text'
        Test-NestedControls 7 1 17 11
        Test-Equal $doc.OMaths.Count 0 'restored equations'
    }
    else {
        Test-Equal $doc.Content.Text "see $italicX+1 here`r" 'text'
        Test-NestedControls 7 1 16 10
    }
    Test-Equal $doc.Revisions.Count 0 'remaining revisions'
}

function Test-MathFormatting([switch]$InControl, [switch]$Arial) {
    $latex = '$\text{if } \mathrm{d}x \mathbf{v} \textcolor{red}{z} \sqrt{a_{n}}$'
    $doc.Content.Text = "see $latex here"
    $range = Find-Range $latex
    if ($InControl) { $range = (Add-Control 0 $range).Range }
    if ($Arial) {
        $normal = $doc.Styles.Item(-1)
        $normal.Font.Size = 14
        $normal.Font.Name = 'Arial'
    }
    Test-NoMessages @(Invoke-Conversion $range)
    Test-Equation 1 -InControl:$InControl
    $math = $doc.OMaths.Item(1).Range
    if ($Arial) { Test-Equal ([single]$math.Font.Size) ([single]14) 'equation font size' }
    $xml = [xml]$math.WordOpenXML
    $ns = [Xml.XmlNamespaceManager]::new($xml.NameTable)
    $ns.AddNamespace('m', 'http://schemas.openxmlformats.org/officeDocument/2006/math')
    $node = $xml.SelectSingleNode('//m:oMath', $ns)
    if (!$node) { throw 'Missing m:oMath in equation XML' }
    $omml = $node.OuterXml -replace ' xmlns:\w+="[^"]*"', '' -replace ' w:rsid\w*="[^"]*"', ''
    # Each comparison starts with a separate document without a control.
    if ($InControl) { Test-Equal $omml $script:outsideMath 'equation XML' }
    else { $script:outsideMath = $omml }
}

function Test-EndPaste([switch]$Multiple, [switch]$Undo) {
    if ($Multiple) {
        $original = "before`rsee here`rafter"
        $doc.Content.Text = $original
        $control = Add-Control 0 $doc.Range(0, $doc.Paragraphs.Item(3).Range.End - 1)
        Test-Control 0 1 22
        $position = $doc.Paragraphs.Item(2).Range.End - 1
    }
    else {
        $original = 'see y z'
        $doc.Content.Text = $original
        $control = Add-Control 0 (Find-Range 'y z')
        Test-Control 0 5 8
        $position = $control.Range.End
    }
    $id = $control.ID
    $doc.TrackRevisions = $true
    Test-NoMessages @(Invoke-Paste $doc.Range($position, $position) '$y$')
    if ($Multiple) {
        Test-InlineState "before`rsee here$italicY`rafter" 16 18 24 1 1
        Test-Insertion 16 18
        Test-ControlCaret 18 $id
    }
    else {
        Test-InlineState "see y z$italicY" 8 10 10 1
        Test-Insertion 8 10
        Test-ControlCaret 10 $id
    }
    if ($Undo) { [void]$doc.Undo(1) }
    else { $doc.Revisions.RejectAll() }
    if ($Multiple) { Test-Restored $original $id 22 1 }
    else { Test-Restored $original $id 8 }
}

function Get-TemplateFiles {
    return ([IO.Directory]::GetFiles([IO.Path]::GetTempPath(), 'CorrectEqn-*.dotx') | Sort-Object) -join "`n"
}

function Test-EditorInsertion([switch]$Tracked, [switch]$CheckFiles) {
    $doc.Content.Text = 'see y z here'
    $control = Add-Control 0 (Find-Range 'y z')
    $id = $control.ID
    $doc.TrackRevisions = [bool]$Tracked
    $position = $control.Range.Start + 2
    $documents = $script:HarnessWord.Documents.Count
    if ($CheckFiles) { $files = Get-TemplateFiles }
    Test-NoMessages @(Invoke-Editor $doc.Range($position, $position) '$q$')
    Test-Equal $script:HarnessWord.Documents.Count $documents 'open documents'
    Test-InlineState "see y $($italicQ)z here" 7 9 10 ([int][bool]$Tracked)
    Test-Equal $control.Range.Text "y $($italicQ)z" 'control text'
    Test-ControlCaret 9 $id
    if ($CheckFiles) {
        Test-Equal (Get-TemplateFiles) $files 'temporary templates'
        return
    }
    $script:HarnessWord.Selection.TypeText('w')
    Test-Equal $doc.Content.Text "see y $($italicQ)wz here`r" 'text after typing'
    Test-Equal $control.Range.Text "y $($italicQ)wz" 'control text after typing'
    if ($Tracked) {
        $doc.Revisions.RejectAll()
        Test-Restored 'see y z here' $id 8
        Test-Equal $control.Range.Text 'y z' 'restored control text'
    }
}

function Test-ParagraphConversion([string]$action, [switch]$Multiple) {
    if ($Multiple) {
        $original = "before`r$inline`rafter"
        $doc.Content.Text = $original
        $control = Add-Control 0 $doc.Range(0, $doc.Paragraphs.Item(3).Range.End - 1)
        $controlEnd = 28
        $start = 12
    }
    else {
        $original = $inline
        $doc.Content.Text = $original
        $control = Add-Control 0 $doc.Paragraphs.Item(1).Range
        $controlEnd = 15
        $start = 5
    }
    Test-Control 0 1 $controlEnd
    $id = $control.ID
    $doc.TrackRevisions = $true
    Test-NoMessages @(Invoke-Conversion (Find-Range '$x+1$'))
    Test-TrackedResult $action $original $id $start $controlEnd -ControlStart 1
}

function Test-EmptyControl([switch]$Accept) {
    $doc.Content.Text = 'see  here'
    $control = Add-Control 0 $doc.Range(4, 4)
    $id = $control.ID
    $doc.TrackRevisions = $true
    Test-NoMessages @(Invoke-Paste $doc.Range($control.Range.Start, $control.Range.Start) '$y$')
    Test-InlineState "see $italicY here" 5 7 7 1
    Test-Insertion 5 7
    Test-ControlCaret 7 $id
    if ($Accept) {
        $doc.Revisions.AcceptAll()
        Test-InlineState "see $italicY here" 5 7 7 0
    }
    else {
        $doc.Revisions.RejectAll()
        Test-Equal $doc.OMaths.Count 0 'equations after reject'
        Test-Equal $doc.ContentControls.Count 1 'controls after reject'
        $restored = $doc.ContentControls.Item(1)
        Test-Equal $restored.ID $id 'control ID after reject'
        Test-Equal $restored.ShowingPlaceholderText $true 'placeholder after reject'
        Test-Insertion $restored.Range.Start $restored.Range.End
    }
}

function Test-StoryConversion([string]$kind, [string]$action) {
    $doc.Content.Text = 'body'
    if ($kind -eq 'Header') {
        $header = $doc.Sections.Item(1).Headers.Item(1)
        $getStory = { $header.Range }
    }
    else {
        $shape = $doc.Shapes.AddTextbox(1, 100, 100, 300, 60)
        $getStory = { $shape.TextFrame.TextRange }
    }
    $tracked = $action -ne 'Untracked'
    $story = & $getStory
    $story.Text = if ($tracked) { $inline } else { 'see y $x+1$ z here' }
    $inside = if ($tracked) { '$x+1$' } else { 'y $x+1$ z' }
    $control = Add-Control 0 (Find-StoryRange (& $getStory) $inside)
    $id = $control.ID
    $doc.TrackRevisions = $tracked
    $target = if ($tracked) { $control.Range } else { Find-StoryRange (& $getStory) '$x+1$' }
    Test-NoMessages @(Invoke-Conversion $target)
    $story = & $getStory
    Test-Equal $story.OMaths.Count 1 'story equations'
    Test-Equal $story.OMaths.Item(1).Range.ParentContentControl.ID $id 'story equation parent control'
    Test-Equal $story.ContentControls.Count 1 'story controls'
    if (!$tracked) {
        Test-Equal $story.Text "see y $italicX+1 z here`r" 'story text'
        Test-Range $control.Range 5 13 'story control'
        Test-ControlCaret 11 $id
        return
    }
    Test-Equal $story.Text ("see $italicX" + '+1$x+1$ here' + "`r") 'tracked story text'
    Test-Range $control.Range 5 14 'tracked story control'
    Test-Equal $story.Revisions.Count 2 'story revisions'
    Test-ControlCaret 9 $id
    switch ($action) {
        'Reject' { $story.Revisions.RejectAll() }
        'Accept' { $story.Revisions.AcceptAll() }
        'Undo' { [void]$doc.Undo(1) }
    }
    $story = & $getStory
    Test-Equal $story.Revisions.Count 0 'remaining story revisions'
    Test-Equal $story.ContentControls.Count 1 'remaining story controls'
    $remaining = $story.ContentControls.Item(1)
    Test-Equal $remaining.ID $id 'remaining story control ID'
    if ($action -eq 'Accept') {
        Test-Range $remaining.Range 5 9 'accepted control'
        Test-Equal $remaining.Range.Text "$italicX+1" 'accepted control text'
    }
    else {
        Test-Equal $story.Text "$inline`r" 'restored story text'
        Test-Range $remaining.Range 5 10 'restored control'
        Test-Equal $story.OMaths.Count 0 'restored equations'
    }
}

function Test-Editing([switch]$Tracked, [switch]$Backspace) {
    $doc.Content.Text = 'see y $x+1$ z here'
    $id = (Add-Control 0 (Find-Range 'y $x+1$ z')).ID
    $doc.TrackRevisions = [bool]$Tracked
    Test-NoMessages @(Invoke-Conversion (Find-Range '$x+1$'))
    $controlEnd = if ($Tracked) { 18 } else { 13 }
    Test-Control 0 5 $controlEnd
    Test-Equation 1 -InControl
    Test-ControlCaret 11 $id
    $selection = $script:HarnessWord.Selection
    if ($Backspace) {
        $selection.TypeBackspace()
        Test-InlineState "see y $italicX+ z here" 7 10 12 0
        Test-ControlCaret 10 $id
        $selection.TypeBackspace()
        Test-InlineState "see y $italicX z here" 7 9 11 0
        Test-ControlCaret 9 $id
        return
    }
    foreach ($position in 11, 10, 9, 7, 7, 6) {
        [void]$selection.MoveLeft(1, 1)
        Test-ControlCaret $position $id
        Test-Control 0 5 $controlEnd
    }
    foreach ($position in 7, 7, 9, 10, 11, 11) {
        [void]$selection.MoveRight(1, 1)
        Test-ControlCaret $position $id
        Test-Control 0 5 $controlEnd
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
    C49 = @(
        { Test-TrackedConversion Reject }
        { Test-TrackedConversion Accept }
        { Test-TrackedConversion Undo }
    )
    C50 = @(
        { Test-TrackedConversion Reject -Caret }
        { Test-TrackedConversion Reject -Covered }
    )
    C51 = @(
        { Test-TrackedConversion Reject 'y $x+1$ z' 7 14 }
        { Test-TrackedConversion Accept 'y $x+1$ z' 7 14 }
        { Test-TrackedConversion Undo 'y $x+1$ z' 7 14 }
    )
    C52 = @(
        { Test-TrackedConversion Reject '$x+1$ y' 5 12 }
        { Test-TrackedConversion Reject 'y $x+1$' 7 12 }
    )
    C53 = @(
        {
            $doc.Content.Text = 'see $x+1$ y here'
            $null = Add-Control 0 (Find-Range '$x+1$ y')
            Test-NoMessages @(Invoke-Conversion (Find-Range '$x+1$'))
            Test-InlineState "see $italicX+1 y here" 5 9 11 0
        }
        {
            $doc.Content.Text = 'see y $x+1$ z here'
            $id = (Add-Control 0 (Find-Range 'y $x+1$ z')).ID
            Test-NoMessages @(Invoke-Conversion (Find-Range '$x+1$'))
            Test-InlineState "see y $italicX+1 z here" 7 11 13 0
            Test-ControlCaret 11 $id
            $script:HarnessWord.Selection.TypeText('Q')
            Test-InlineState "see y $italicX+1Q z here" 7 11 14 0
        }
    )
    C54 = @(
        {
            $doc.Content.Text = 'see x+1 here'
            $control = Add-Control 0 (Find-Range 'x+1')
            $id = $control.ID
            $doc.TrackRevisions = $true
            Test-NoMessages @(Invoke-Paste $control.Range '$y$')
            Test-InlineState "see $($italicY)x+1 here" 5 7 10 2
            Test-Replacement 5 7 10 'x+1'
            Test-ControlCaret 7 $id
            $doc.Revisions.RejectAll()
            Test-Restored 'see x+1 here' $id 8
        }
        { Test-MiddlePaste Untracked }
        { Test-MiddlePaste Reject }
        { Test-MiddlePaste Undo }
    )
    C55 = @(
        { Test-EquationReplacement -Editor }
        { Test-EquationReplacement -Editor -Accept }
        { Test-EquationReplacement }
        { Test-EquationReplacement -Accept }
    )
    C56 = @(
        { Test-ExistingDeletion }
        { Test-ExistingDeletion -Undo }
    )
    C57 = {
        $table = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        $table.Cell(1, 1).Range.Text = $inline
        $control = Add-Control 0 (Find-Range '$x+1$')
        $doc.TrackRevisions = $true
        Test-NoMessages @(Invoke-Conversion $control.Range)
        Test-Control 0 5 14
        Test-Equal $control.Range.Text ($italicX + '+1$x+1$') 'cell control text'
        Test-Equation 1 -InControl
        Test-Range $doc.OMaths.Item(1).Range 5 9 'cell equation'
        Test-Replacement 5 9 14
        $doc.Revisions.RejectAll()
        Test-Control 0 5 10
        Test-Equal $control.Range.Text '$x+1$' 'restored cell control text'
        Test-Equal $doc.OMaths.Count 0 'restored equations'
        Test-Equal $doc.Revisions.Count 0 'restored revisions'
    }
    C58 = {
        $doc.Content.Text = $inline
        $outer = Add-Control 0 (Find-Range '$x+1$')
        $inner = Add-Control 0 $outer.Range
        $id = $inner.ID
        $doc.TrackRevisions = $true
        Test-NoMessages @(Invoke-Conversion $inner.Range)
        Test-NestedControls 0 5 16 15
        Test-Equal $inner.Range.Text ($italicX + '+1$x+1$') 'inner control text'
        Test-NestedEquation 10 $id
        Test-Replacement 6 10 15
        $doc.Revisions.RejectAll()
        Test-NestedControls 0 5 12 11
        Test-Equal $doc.Content.Text "$inline`r" 'restored text'
        Test-Equal $doc.OMaths.Count 0 'restored equations'
        Test-Equal $doc.Revisions.Count 0 'restored revisions'
    }
    C59 = @(
        { Test-FootnoteConversion }
        { Test-FootnoteConversion -Accept }
    )
    C60 = { Test-TrackedConversion Reopen 'y $x+1$ z' 7 14 }
    C61 = @(
        { Test-GroupedConversion }
        { Test-GroupedConversion -Caret }
        { Test-GroupedConversion -Tracked }
    )
    C62 = { Test-TrackedConversion Reject -LockControl }
    C63 = @(
        { Test-MathFormatting }
        { Test-MathFormatting -InControl }
        { Test-MathFormatting -Arial }
        { Test-MathFormatting -Arial -InControl }
    )
    C64 = {
        $doc.Content.Text = $inline
        $control = Add-Control 1 (Find-Range '$x+1$')
        $doc.TrackRevisions = $true
        Test-Refusal { Invoke-Conversion $control.Range }
        Test-Equal $doc.Revisions.Count 0 'revisions'
    }
    C65 = @(
        { Test-EndPaste -Multiple }
        { Test-EndPaste -Multiple -Undo }
        { Test-EndPaste }
        { Test-EndPaste -Undo }
    )
    C66 = @(
        { Test-EditorInsertion }
        { Test-EditorInsertion -Tracked }
    )
    C67 = { Test-EditorInsertion -CheckFiles }
    C68 = {
        $doc.Content.Text = 'see y z here'
        $control = Add-Control 0 (Find-Range 'y z')
        $id = $control.ID
        $position = $control.Range.Start + 2
        $target = $doc.Range($position, $position)
        $documents = $script:HarnessWord.Documents.Count
        $missing = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-missing-' + [guid]::NewGuid().ToString('N'))
        $originalTmp = $env:TMP
        $originalTemp = $env:TEMP
        try {
            $env:TMP = $missing
            $env:TEMP = $missing
            $messages = @(Invoke-Editor $target '$q$' -Refused)
        }
        finally {
            $env:TMP = $originalTmp
            $env:TEMP = $originalTemp
        }
        Test-Equal $messages.Count 1 'message count'
        $prefix = 'CorrectEqn: An unexpected error occurred during conversion. / '
        Test-Equal (($messages -join ' | ').StartsWith($prefix)) $true "unexpected error message ($messages)"
        Test-Restored 'see y z here' $id 8
        Test-Equal $control.Range.Text 'y z' 'unchanged control text'
        Test-Equal $script:HarnessWord.Documents.Count $documents 'open documents'
        Test-Equal (Test-Path -LiteralPath $missing) $false 'missing folder created'
    }
    C69 = @(
        { Test-ParagraphConversion Reject -Multiple }
        { Test-ParagraphConversion Accept -Multiple }
        { Test-ParagraphConversion Undo -Multiple }
        { Test-ParagraphConversion Reject }
        { Test-ParagraphConversion Accept }
    )
    C70 = @(
        { Test-EmptyControl -Accept }
        { Test-EmptyControl }
    )
    C71 = @(
        { Test-StoryConversion Header Reject }
        { Test-StoryConversion Header Accept }
        { Test-StoryConversion Header Undo }
        { Test-StoryConversion Header Untracked }
        { Test-StoryConversion TextBox Reject }
        { Test-StoryConversion TextBox Accept }
        { Test-StoryConversion TextBox Undo }
        { Test-StoryConversion TextBox Untracked }
    )
    C72 = @(
        { Test-Editing -Backspace }
        { Test-Editing }
        { Test-Editing -Tracked }
    )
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
