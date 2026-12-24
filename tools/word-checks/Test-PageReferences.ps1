<#
.SYNOPSIS
Checks page references to labeled equations (spec 20261223-pageref, P1-P7) in a hidden Word.
Close Word first. The conversion harness answers the add-in's message boxes automatically.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-PageReferences.ps1 -Configuration Release -Case P1,P3
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$equationText = '\begin{equation}x\label{eq:a}\end{equation}'
$referenceText = '\pageref{eq:a}'
$bookmarkName = 'CEq_eq_ca'

function Test-Equal($actual, $expected, [string]$what) {
    if ("$actual" -cne "$expected") { $script:failures += "${what}: [$actual], expected [$expected]" }
}

function Get-Snapshot($doc) {
    $parts = @()
    foreach ($first in $doc.StoryRanges) {
        for ($story = $first; $null -ne $story; $story = $story.NextStoryRange) {
            $parts += "story $($story.StoryType) [$(Format-StoryText $story.Text)]"
            foreach ($revision in $story.Revisions) { $parts += "  revision $($revision.Type) [$(Format-StoryText $revision.Range.Text)]" }
            foreach ($field in $story.Fields) { $parts += "  field $($field.Type) [$($field.Code.Text)]=[$(Format-StoryText $field.Result.Text)]" }
        }
    }
    $bookmarks = foreach ($bookmark in $doc.Bookmarks) {
        "bookmark $($bookmark.Name) $($bookmark.Range.StoryType) $($bookmark.Range.Start)-$($bookmark.Range.End)"
    }
    return ($parts + @($bookmarks | Sort-Object)) -join "`n"
}

function Add-PageBreak($paragraph) {
    $at = $paragraph.Duplicate
    $at.SetRange($at.Start, $at.Start)
    $at.InsertBreak(7) # wdPageBreak
}

function Convert-Text($doc, [string]$text) {
    $range = $doc.Content.Duplicate
    if (-not $range.Find.Execute($text)) { throw "Not found: $text" }
    $messages = Invoke-Conversion $range
    if ($messages) { throw "Conversion of $text failed: $($messages -join ' | ')" }
}

# The page break can change the paragraph indices. Locate the equation by its source, then its bookmark.
function Set-UpDocument($doc, [string]$firstLine) {
    $doc.ActiveWindow.View.Type = 3 # print layout
    $doc.TrackRevisions = $false
    $doc.Content.Text = @($firstLine, $equationText, 'end') -join "`r"
    Add-PageBreak $doc.Paragraphs.Item(2).Range
    Convert-Text $doc $equationText
    if (-not $doc.Bookmarks.Exists($bookmarkName)) { throw "Missing bookmark $bookmarkName." }
    Test-Equal $doc.Bookmarks.Item($bookmarkName).Range.Information(3) 2 'initial equation page'
}

function Test-PageField($doc, [string]$page) {
    $fields = $doc.Paragraphs.Item(1).Range.Fields
    Test-Equal $fields.Count 1 'fields in paragraph 1'
    if ($fields.Count -ne 1) { return }
    $field = $fields.Item(1)
    Test-Equal $field.Type 37 'field type'
    Test-Equal $field.Code.Text ' PAGEREF CEq_eq_ca \h \* CHARFORMAT ' 'field code'
    Test-Equal $field.Result.Text $page 'field result'
    Test-Equal $field.Result.OMaths.Count 0 'math zones in the result'
}

function Convert-PageReference($doc, [switch]$Bold, [switch]$Track) {
    $target = $doc.Paragraphs.Item(1).Range
    if (-not $target.Find.Execute($referenceText)) { throw "Not found: $referenceText" }
    if ($Bold) {
        $doc.Range($target.Start, $target.Start + 1).Font.Bold = -1
    }
    else {
        $target.SetRange($target.Start + 2, $target.Start + 2)
    }
    $doc.TrackRevisions = [bool]$Track
    $messages = Invoke-Conversion $target
    Test-Equal ($messages -join ' | ') '' 'reference messages'
    Test-PageField $doc '2'
}

function Test-PageMove($doc, [string]$source, [string]$expected) {
    Convert-PageReference $doc
    Add-PageBreak $doc.OMaths.Item(1).Range.Paragraphs.Item(1).Range
    $doc.Paragraphs.Last.Range.InsertBefore($source + "`r")
    Test-Equal $doc.Bookmarks.Item($bookmarkName).Range.Information(3) 3 'equation page before conversion'
    Test-PageField $doc '2'
    Convert-Text $doc $source
    Test-Equal $doc.OMaths.Count 2 'converted equations'
    Test-Equal $doc.Bookmarks.Item($bookmarkName).Range.Information(3) 3 'equation page after conversion'
    Test-PageField $doc $expected
}

$cases = [ordered]@{
    # Caret conversion, exact placement and a single undo.
    P1 = {
        $before = Get-Snapshot $doc
        Convert-PageReference $doc
        $paragraph = $doc.Paragraphs.Item(1).Range
        Test-Equal $paragraph.Text "see 2 here`r" 'paragraph 1'
        $selection = $script:HarnessWord.Selection
        Test-Equal $selection.StoryType 1 'caret story'
        Test-Equal $selection.Start ($paragraph.End - 6) 'caret before " here"'
        Test-Equal $selection.End $selection.Start 'collapsed caret'
        $null = $doc.Undo(1)
        Test-Equal (Get-Snapshot $doc) $before 'after one undo'
    }
    # A selection with only its first character bold.
    P2 = {
        Convert-PageReference $doc -Bold
        Test-Equal $doc.Paragraphs.Item(1).Range.Fields.Item(1).Result.Font.Bold -1 'bold result'
    }
    # Only a new automatic number triggers the update.
    P3 = { Test-PageMove $doc '\begin{equation}y\end{equation}' '3' }
    P4 = { Test-PageMove $doc '\[ y \]' '2' }
    P5 = {
        $long = ('a' * 35) + ':'
        $refusals = [ordered]@{
            'eq:none' = 'Label not found: eq:none'
            $long = "Label is too long (maximum 36 encoded characters): $long"
        }
        foreach ($label in $refusals.Keys) {
            $text = '\pageref{' + $label + '}'
            $first = $doc.Paragraphs.Item(1).Range
            $first.SetRange($first.Start, $first.End - 1)
            $first.Text = $text
            $target = $doc.Paragraphs.Item(1).Range
            $target.SetRange($target.Start, $target.End - 1)
            $before = Get-Snapshot $doc
            $messages = Invoke-Conversion $target
            Test-Equal ($messages -join ' | ') ("CorrectEqn: " + $refusals[$label]) "refusal of $text"
            Test-Equal (Get-Snapshot $doc) $before "unchanged after $text"
        }
    }
    P6 = {
        $before = Get-Snapshot $doc
        $count = $doc.Revisions.Count
        Convert-PageReference $doc -Track
        Test-Equal $doc.Revisions.Count ($count + 2) 'revision count'
        $added = @(foreach ($revision in $doc.Revisions) { "$($revision.Type) [$($revision.Range.Text)]" }) | Select-Object -Skip $count
        Test-Equal ($added -join ', ') '1 [2], 2 [\pageref{eq:a}]' 'added revisions (insertion, deletion)'
        $null = $doc.Undo(1)
        Test-Equal (Get-Snapshot $doc) $before 'after one undo with tracking'
    }
    # Use the same editor entry points and conditions as Test-EditorComments.ps1.
    P7 = {
        Convert-PageReference $doc
        $before = Get-Snapshot $doc
        $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
        $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
        $constructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
        $coversWhole = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
        $read = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
        $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
        $equation = $doc.OMaths.Item(1)
        $equation.Range.Select()
        $covers = $coversWhole.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
        $conditions = $constructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
        $arguments = [object[]]@($equation, $conditions, $null, $false)
        $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
        Test-Equal ($read.Invoke($null, $arguments)) $null 'ReadEquation refusal'
        $equation.Range.Select()
        $latex = '\begin{equation}x\end{equation}'
        $result = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $latex, $true, $conditions))
        if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
        $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
        Test-Equal $result $false 'InsertFromEditor result'
        Test-Equal ($messages -join ' | ') 'CorrectEqn: Cannot replace: the label eq:a is referenced in the document.' 'replacement refusal'
        Test-Equal (Get-Snapshot $doc) $before 'unchanged after refused replacement'
    }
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
        $doc = $script:HarnessWord.Documents.Add()
        try {
            Set-UpDocument $doc "see $referenceText here"
            & $cases[$name]
        }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { $doc.Close([ref]0) }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
