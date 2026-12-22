<#
.SYNOPSIS
Checks spacing after inline equations ending with a prime in hidden Word (P1-P16).

.DESCRIPTION
Checks the full story text after conversion or editor insertion and after one Undo.
Close Word first. The check requires smart cut and paste and never changes that option.
Message boxes are answered automatically. Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-PrimeSpacing.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-PrimeSpacing.ps1 -Case P1,P2
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'

function Test-StoryText([string]$actual, [string]$expected, [string]$when) {
    if (-not [object]::Equals($actual, $expected)) {
        $script:failures += "$($when): [$(Format-StoryText $actual)], expected [$(Format-StoryText $expected)]"
    }
}

function Invoke-EditorInsertion([string]$latex) {
    $stray = @([CorrectEqnHarness.DialogWatcher]::Take())
    if ($stray) { $script:failures += "messages before insertion: $($stray -join ' | ')" }
    $conditions = $script:conditionsConstructor.Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
    $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $latex, $false, $conditions)
    $result = $script:InsertFromEditor.Invoke($null, $arguments)
    if ($result -ne $true) { $script:failures += "InsertFromEditor returned [$result], expected True" }
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    return [CorrectEqnHarness.DialogWatcher]::Take()
}

function Test-Spacing($doc, [string]$source, [string]$math, [int]$gap = 1, [switch]$Editor, [switch]$Tracked,
                      [switch]$Footnote, [switch]$Cell) {
    $latex = '$' + $source + '$'
    $selected = if ($Editor) { '' } else { $latex }
    $suffix = (' ' * $gap) + 'here'
    $text = "see $selected$suffix"
    $expected = "see $math"
    if ($Tracked) { $expected += $latex }
    $expected += $suffix

    # Read the range afresh after insertion and Undo because Word moves its boundaries.
    if ($Footnote) {
        $doc.Content.Text = "body`rend"
        $note = $doc.Footnotes.Add($doc.Range(4, 4))
        $note.Range.Text = $text
        $story = { $doc.Footnotes.Item(1).Range }
    }
    elseif ($Cell) {
        $doc.Content.Text = 'end'
        $table = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        $table.Cell(1, 1).Range.Text = $text
        $story = { $doc.Tables.Item(1).Cell(1, 1).Range }
        $expected += "`r`a" # Paragraph mark and end-of-cell marker.
    }
    else {
        $doc.Content.Text = "$text`rend"
        $story = { $doc.Content }
        $expected += "`rend`r"
    }
    if ($Tracked) { $doc.TrackRevisions = $true }
    $range = & $story
    $before = $range.Text
    $target = $range.Duplicate
    $start = $range.Start + 4
    $target.SetRange($start, $start + $selected.Length)
    if ($Editor) {
        $target.Select()
        $messages = @(Invoke-EditorInsertion $latex)
    }
    else {
        $messages = @(Invoke-Conversion $target)
    }
    if ($messages) { $script:failures += "messages: $($messages -join ' | ')" }
    Test-StoryText (& $story).Text $expected 'after insertion'
    if ($Tracked -and $doc.Revisions.Count -ne 2) {
        $script:failures += "revisions: $($doc.Revisions.Count), expected 2"
    }
    $doc.TrackRevisions = $false
    $null = $doc.Undo(1)
    Test-StoryText (& $story).Text $before 'after one Undo'
}

# Use code points so Windows PowerShell can read the script without a BOM.
$f = [char]::ConvertFromUtf32(0x1D453)
$b = [char]::ConvertFromUtf32(0x1D44F)
$x = [char]::ConvertFromUtf32(0x1D465)
$prime = $f + [char]0x2032
$doublePrime = $f + [char]0x2033
$cases = [ordered]@{
    P1 = { Test-Spacing $doc "f'" $prime }
    P2 = { Test-Spacing $doc "f''" $doublePrime }
    P3 = { Test-Spacing $doc "x^{-1}+f'" "`r$x`r$([char]0x2212)1`r+$prime" }
    P4 = { Test-Spacing $doc "f'" $prime -Tracked }
    P5 = { Test-Spacing $doc "f'" $prime -Editor }
    P6 = { Test-Spacing $doc "f''" $doublePrime -Editor }
    P7 = { Test-Spacing $doc "f'" $prime -Footnote }
    P8 = { Test-Spacing $doc "f'" $prime -Cell }
    P9 = { Test-Spacing $doc 'f' $f }
    P10 = { Test-Spacing $doc "f'b" "$prime$b" -Footnote }
    P11 = { Test-Spacing $doc "f'" $prime -Gap 0 }
    P12 = { Test-Spacing $doc "f'" $prime -Gap 2 }
    P13 = { Test-Spacing $doc "f'" $prime -Editor -Gap 0 }
    P14 = { Test-Spacing $doc "f'" $prime -Editor -Gap 2 }
    P15 = { Test-Spacing $doc "f'" $prime -Footnote -Editor }
    P16 = { Test-Spacing $doc 'f' $f -Footnote -Editor }
}

# powershell -File passes "-Case P1,P2" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    if ($script:HarnessWord.Options.SmartCutPaste -ne $true) {
        Write-Output 'PRECONDITION: Options.SmartCutPaste is False; turn on "Use smart cut and paste" in Word''s options and rerun'
        exit 1
    }
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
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
