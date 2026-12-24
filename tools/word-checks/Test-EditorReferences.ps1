<#
.SYNOPSIS
Checks references replacing equations from the LaTeX editor (spec 20261223-reference-replaces-math, E1-E6)
in a hidden Word. Close Word first. The conversion harness answers the add-in's message boxes automatically.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorReferences.ps1 -Configuration Release -Case E1,E6
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [string]::Equals("$actual", "$expected")) { $script:failures += "${what}: [$actual], expected [$expected]" }
}

function Get-Snapshot($doc) {
    $parts = @("tracking $($doc.TrackRevisions)")
    foreach ($paragraph in $doc.Paragraphs) {
        $range = $paragraph.Range
        $parts += "paragraph [$(Format-StoryText $range.Text)] math $($range.OMaths.Count)"
        foreach ($field in $range.Fields) {
            $parts += "  field $($field.Type) [$($field.Code.Text)]=[$(Format-StoryText $field.Result.Text)]"
        }
    }
    foreach ($bookmark in $doc.Bookmarks) {
        $parts += "bookmark $($bookmark.Name) $($bookmark.Range.Start)-$($bookmark.Range.End)"
    }
    foreach ($revision in $doc.Revisions) {
        $parts += "revision $($revision.Type) [$(Format-StoryText $revision.Range.Text)]"
    }
    return $parts -join "`n"
}

function Set-UpDocument($doc, [string[]]$lines = @('see $b$ here'), [string]$source = '$b$') {
    $first = '\begin{equation}x\label{eq:a}\end{equation}'
    $doc.ActiveWindow.View.Type = 3 # print layout
    $doc.TrackRevisions = $false
    $doc.Content.Text = (@($first) + $lines) -join "`r"
    foreach ($text in @($first, $source)) {
        $range = $doc.Content.Duplicate
        if (-not $range.Find.Execute($text)) { throw "Not found: $text" }
        $messages = Invoke-Conversion $range
        if ($messages) { throw "Conversion of $text failed: $($messages -join ' | ')" }
    }
    Test-Equal $doc.OMaths.Count 2 'initial equations'
    Test-Equal $doc.Bookmarks.Exists('CEq_eq_ca') $true 'initial bookmark for eq:a'
}

function Invoke-EditorReplacement($equation, [string]$latex) {
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $constructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $coversWhole = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $read = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $equation.Range.Select()
    $covers = $coversWhole.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $conditions = $constructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
    $arguments = [object[]]@($equation, $conditions, $null, $false)
    $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
    $refusal = $read.Invoke($null, $arguments)
    if ($null -ne $refusal) { throw "ReadEquation refused: $refusal" }
    $equation.Range.Select()
    $result = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $latex, $true, $conditions))
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
    Test-Equal $result $true 'InsertFromEditor result'
    Test-Equal ($messages -join ' | ') '' 'replacement messages'
}

function Test-ReferenceField($range, [switch]$Page) {
    Test-Equal $range.Fields.Count 1 'reference field count'
    if ($range.Fields.Count -ne 1) { return }
    $field = $range.Fields.Item(1)
    if ($Page) {
        Test-Equal $field.Type 37 'field type'
        Test-Equal $field.Code.Text ' PAGEREF CEq_eq_ca \h \* CHARFORMAT ' 'field code'
    }
    else {
        Test-Equal $field.Type 3 'field type'
        Test-Equal $field.Code.Text ' REF CEq_eq_ca \h \* CHARFORMAT ' 'field code'
    }
    Test-Equal $field.Result.Text '1' 'field result'
    Test-Equal $field.Result.OMaths.Count 0 'math zones in the result'
}

function Test-Replacement($doc, [int]$index, [string]$latex, [string]$expected, [string]$typed, [scriptblock]$check) {
    $before = Get-Snapshot $doc
    Invoke-EditorReplacement $doc.Paragraphs.Item($index).Range.OMaths.Item(1) $latex
    $after = Get-Snapshot $doc
    $range = $doc.Paragraphs.Item($index).Range
    Test-ReferenceField $range -Page:($latex -ceq '\pageref{eq:a}')
    if ($expected) {
        Test-Equal $range.Text "$expected`r" "paragraph $index"
        Test-Equal $range.OMaths.Count 0 'remaining equations in the paragraph'
    }
    if ($check) { & $check $range }

    $script:HarnessWord.Selection.TypeText('Z')
    if ($typed) { Test-Equal $doc.Paragraphs.Item($index).Range.Text "$typed`r" 'after typing Z' }
    $null = $doc.Undo(1)
    Test-Equal (Get-Snapshot $doc) $after 'after undoing Z'
    $null = $doc.Undo(1)
    Test-Equal (Get-Snapshot $doc) $before 'after undoing the replacement'
}

$cases = [ordered]@{
    E1 = {
        Set-UpDocument $doc
        Test-Replacement $doc 2 '\ref{eq:a}' 'see 1 here' 'see 1Z here'
    }
    E2 = {
        Set-UpDocument $doc
        Test-Replacement $doc 2 '\eqref{eq:a}' 'see (1) here' 'see (1)Z here'
    }
    E3 = {
        Set-UpDocument $doc
        Test-Replacement $doc 2 '\pageref{eq:a}' 'see 1 here' 'see 1Z here'
    }
    E4 = {
        Set-UpDocument $doc @('before', '\[b\]', 'after') '\[b\]'
        Test-Replacement $doc 3 '\ref{eq:a}' '1' '1Z' {
            Test-Equal $doc.Paragraphs.Count 4 'paragraph count'
            Test-Equal $doc.Paragraphs.Item(2).Range.Text "before`r" 'paragraph 2'
            Test-Equal $doc.Paragraphs.Item(4).Range.Text "after`r" 'paragraph 4'
        }
    }
    E5 = {
        $second = '\begin{equation}y\label{eq:b}\end{equation}'
        Set-UpDocument $doc @($second, 'see') $second
        Test-Equal $doc.Bookmarks.Exists('CEq_eq_cb') $true 'initial bookmark for eq:b'
        Test-Replacement $doc 2 '\ref{eq:a}' '1' '1Z' {
            Test-Equal $doc.OMaths.Count 1 'remaining equations in the document'
            Test-Equal $doc.Bookmarks.Count 1 'remaining bookmarks'
            Test-Equal $doc.Bookmarks.Item(1).Name 'CEq_eq_ca' 'remaining bookmark name'
        }
    }
    E6 = {
        Set-UpDocument $doc
        $doc.TrackRevisions = $true
        Test-Equal $doc.Revisions.Count 0 'initial revisions'
        Test-Replacement $doc 2 '\ref{eq:a}' -check {
            param($range)
            Test-Equal $range.OMaths.Count 1 'deleted equation'
            # The field end mark occupies the character at Result.End.
            Test-Equal ($range.Fields.Item(1).Result.End -lt $range.OMaths.Item(1).Range.Start) $true 'field before deletion'
            $revisions = foreach ($revision in $range.Revisions) { "$($revision.Type) [$($revision.Range.Text)]" }
            $italicB = [char]::ConvertFromUtf32(0x1D44F)
            Test-Equal ($revisions -join ', ') "1 [1], 3 [1], 2 [$italicB]" 'insertion, formatting and deletion'
        }
        Test-Equal $doc.TrackRevisions $true 'tracking after undo'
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
        try { & $cases[$name] }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { $doc.Close([ref]0) }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
