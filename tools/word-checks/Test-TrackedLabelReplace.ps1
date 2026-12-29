<#
.SYNOPSIS
Checks replacements of labelled equations with Track Changes on in hidden Word (issue #58, L1-L14).

.DESCRIPTION
Close Word first. The conversion harness answers the add-in's message boxes automatically.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-TrackedLabelReplace.ps1 -Configuration Release -Case L1,L2
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [string]::Equals("$actual", "$expected")) { $script:failures += "${what}: [$actual], expected [$expected]" }
}

function Set-UpDocument($doc, [string[]]$lines, [string[]]$convert, [switch]$Off) {
    $doc.ActiveWindow.View.Type = 3 # print layout
    $doc.TrackRevisions = $false
    $doc.Content.Text = $lines -join "`r"
    foreach ($text in $convert) {
        $range = $doc.Content.Duplicate
        if (-not $range.Find.Execute($text)) { throw "Not found: $text" }
        $messages = @(Invoke-Conversion $range)
        if ($messages.Count) { throw "Conversion of $text failed: $($messages -join ' | ')" }
    }
    if (-not $Off) { $doc.TrackRevisions = $true }
    Test-Equal $doc.TrackRevisions (!$Off) 'initial tracking'
}

function Get-Bookmarks($doc) {
    $bookmarks = foreach ($bookmark in $doc.Bookmarks) {
        "$($bookmark.Name) $($bookmark.Range.Start)-$($bookmark.Range.End)"
    }
    return ($bookmarks | Sort-Object) -join ', '
}

# Keep the original Unicode text, including the math italic letters. Selection is intentionally excluded.
function Get-Snapshot($doc) {
    $parts = @("tracking $($doc.TrackRevisions)", "text [$($doc.Content.Text)]",
        "equations $($doc.OMaths.Count)", "paragraphs $($doc.Paragraphs.Count)", "bookmarks $(Get-Bookmarks $doc)")
    foreach ($field in $doc.Fields) {
        $parts += "field $($field.Type) [$($field.Code.Text)]=[$($field.Result.Text)]"
    }
    foreach ($revision in $doc.Revisions) {
        $range = $revision.Range
        $parts += "revision $($revision.Type) $($range.Start)-$($range.End) [$($range.Text)]"
    }
    return $parts -join "`n"
}

function Invoke-EditorReplacement($equation, [string]$latex) {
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
    return [pscustomobject]@{ Result = $result; Messages = @([CorrectEqnHarness.DialogWatcher]::Take()) }
}

function Test-Replacement($doc, [string]$latex, [string]$keptLabel, [string]$refusal, [int]$index = 1, [switch]$Paste) {
    if ($keptLabel) {
        $refusal = "CorrectEqn: Cannot replace while changes are being tracked: the replacement keeps the label $keptLabel."
    }
    $equation = $doc.OMaths.Item($index)
    if ($refusal) { $before = Get-Snapshot $doc }
    if ($Paste) {
        $messages = @(Invoke-Paste $equation.Range $latex)
        Test-Equal $script:HarnessPasteResult (!$refusal) 'Paste result'
    }
    else {
        $replacement = Invoke-EditorReplacement $equation $latex
        $messages = $replacement.Messages
        Test-Equal $replacement.Result (!$refusal) 'InsertFromEditor result'
    }
    if ($refusal) {
        Test-Equal ($messages -join ' | ') $refusal 'refusal message'
        Test-Equal (Get-Snapshot $doc) $before 'document after refusal'
        Test-Equal $doc.TrackRevisions $true 'tracking after refusal'
    }
    else { Test-Equal $messages.Count 0 "unexpected messages [$($messages -join ' | ')]" }
}

function Test-UndoAfterRefusal($doc) {
    $null = $doc.Undo(1)
    Test-Equal ($doc.Content.Text.EndsWith("see \ref{eq:a}.`r", [StringComparison]::Ordinal)) $true 'reference conversion undone'
    Test-Equal $doc.Fields.Count 1 'remaining fields'
    Test-Equal $doc.Fields.Item(1).Type 12 'remaining SEQ field'
    Test-Equal (Get-Bookmarks $doc) 'CEq_eq_ca 5-33' 'bookmark after undo'
    Test-Equal $doc.TrackRevisions $true 'tracking after undo'
}

function Test-TrackedReplacement($doc, [string]$latex, [string]$during, [string]$after, [switch]$Reject) {
    Set-UpDocument $doc @($eqA, 'end') @($eqA)
    Test-Replacement $doc $latex
    Test-Equal (Get-Bookmarks $doc) $during 'bookmarks during tracking'
    Test-Equal $doc.OMaths.Count 2 'inserted and deleted equations'

    $doc.TrackRevisions = $false
    if ($Reject) { $doc.Revisions.RejectAll() }
    else { $doc.Revisions.AcceptAll() }
    $null = $doc.Fields.Update()
    Test-Equal (Get-Bookmarks $doc) $after 'final bookmarks'
    Test-Equal $doc.OMaths.Count 1 'final equations'
    Test-Equal $doc.Revisions.Count 0 'remaining revisions'
}

function Test-UntrackedReplacement($doc, [switch]$Paste) {
    Set-UpDocument $doc @($eqA, $refA) @($eqA, '\ref{eq:a}') -Off
    $italicA = [char]::ConvertFromUtf32(0x1D44E)
    $italicC = [char]::ConvertFromUtf32(0x1D450)
    Test-Equal ($doc.Content.Text.Contains($italicA)) $true 'initial italic a'
    $before = Get-Snapshot $doc
    Test-Replacement $doc $eqC -Paste:$Paste
    Test-Equal (Get-Snapshot $doc) $before.Replace($italicA, $italicC) 'only the equation letter changed'
    Test-Equal $doc.Fields.Count 2 'field count'
    Test-Equal $doc.Fields.Item(1).Type 12 'SEQ field'
    Test-Equal $doc.Fields.Item(1).Result.Text '1' 'SEQ result'
    Test-Equal $doc.Fields.Item(2).Type 3 'REF field'
    Test-Equal $doc.Fields.Item(2).Result.Text '1' 'REF result'
    Test-Equal $doc.Paragraphs.Item(2).Range.Text "see 1.`r" 'reference paragraph'
    Test-Equal (Get-Bookmarks $doc) 'CEq_eq_ca 5-33' 'kept bookmark'
    Test-Equal $doc.Revisions.Count 0 'revisions'
    if (-not $Paste) {
        $null = $doc.Undo(1)
        Test-Equal (Get-Snapshot $doc) $before 'after undoing the replacement'
    }
}

$eqA = '\begin{equation}a\label{eq:a}\end{equation}'
$eqC = '\begin{equation}c\label{eq:a}\end{equation}'
$refA = 'see \ref{eq:a}.'
$align = '\begin{align}a\label{eq:a}\\b\label{eq:b}\end{align}'
$keepB = '\begin{align}c\\d\label{eq:b}\end{align}'
$newLabel = '\begin{equation}c\label{eq:b}\end{equation}'

$cases = [ordered]@{
    L1 = {
        Set-UpDocument $doc @($eqA, $refA) @($eqA, '\ref{eq:a}')
        Test-Replacement $doc $eqC -KeptLabel 'eq:a'
        Test-UndoAfterRefusal $doc
    }
    L2 = {
        Set-UpDocument $doc @($eqA, $refA) @($eqA, '\ref{eq:a}')
        Test-Replacement $doc $eqC -KeptLabel 'eq:a' -Paste
        Test-UndoAfterRefusal $doc
    }
    L3 = {
        Set-UpDocument $doc @($eqA, 'end') @($eqA)
        Test-Replacement $doc $eqC -KeptLabel 'eq:a'
    }
    L4 = {
        Set-UpDocument $doc @($eqA, 'end') @($eqA)
        Test-Replacement $doc $eqC -KeptLabel 'eq:a' -Paste
    }
    L5 = {
        $tagged = '\begin{equation}a\tag{A}\label{eq:t}\end{equation}'
        Set-UpDocument $doc @($tagged, 'see \ref{eq:t}.') @($tagged, '\ref{eq:t}')
        Test-Replacement $doc '\begin{equation}c\tag{C}\label{eq:t}\end{equation}' -KeptLabel 'eq:t'
    }
    L6 = {
        Set-UpDocument $doc @($align, 'end') @($align)
        Test-Replacement $doc '\begin{align}c\label{eq:b}\\d\label{eq:a}\end{align}' -KeptLabel 'eq:a'
    }
    L7 = {
        Set-UpDocument $doc @($align, 'end') @($align)
        Test-Replacement $doc $keepB -KeptLabel 'eq:b'
    }
    L8 = {
        Set-UpDocument $doc @($align, $refA) @($align, '\ref{eq:a}')
        Test-Replacement $doc $keepB -Refusal 'CorrectEqn: Cannot replace: the label eq:a is referenced in the document.'
    }
    L9 = {
        $first = '\begin{equation}x\end{equation}'
        Set-UpDocument $doc @($first, $eqA, $refA) @($first, $eqA, '\ref{eq:a}')
        Test-Replacement $doc $eqC -Index 2 -KeptLabel 'eq:a'
    }
    L10 = {
        Test-TrackedReplacement $doc $newLabel 'CEq_eq_ca 41-69, CEq_eq_cb 5-33' 'CEq_eq_ca 5-33' -Reject
    }
    L11 = {
        Test-TrackedReplacement $doc $newLabel 'CEq_eq_ca 41-69, CEq_eq_cb 5-33' 'CEq_eq_cb 5-33'
    }
    L12 = {
        Test-TrackedReplacement $doc '\begin{equation}c\end{equation}' 'CEq_eq_ca 41-69' ''
    }
    L13 = { Test-UntrackedReplacement $doc }
    L14 = { Test-UntrackedReplacement $doc -Paste }
}

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = $script:HarnessConvert.DeclaringType.Assembly
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    # The harness sets English in Word. The editor entry points run in PowerShell.
    $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($false))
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
