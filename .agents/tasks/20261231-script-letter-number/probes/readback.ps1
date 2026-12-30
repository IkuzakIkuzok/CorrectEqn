<#
.SYNOPSIS
Probe for issue #60 (task 20261231-script-letter-number), copied from tools/word-checks/Test-EditorReadBack.ps1 with
its own cases: math alphabet letters next to other characters, read and replaced unedited in hidden Word.

.DESCRIPTION
Creates every equation through InsertFromEditor with empty macros. Compares the equation and document
before and after replacing the text returned by ReadEquation. Close Word first. Message boxes are answered
automatically. Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorReadBack.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorReadBack.ps1 -Case R1,R10
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) { $script:failures += "$($what): [$actual], expected [$expected]" }
}

function New-Conditions([bool]$covers) {
    return $script:conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
}

function Invoke-EditorInsertion([string]$text, [bool]$replacing, $conditions) {
    $stray = @([CorrectEqnHarness.DialogWatcher]::Take())
    if ($stray) { $script:failures += "messages before insertion: $($stray -join ' | ')" }
    $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $replacing, $conditions)
    $result = $script:InsertFromEditor.Invoke($null, $arguments)
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    return @{ Result = $result; Messages = @([CorrectEqnHarness.DialogWatcher]::Take()) }
}

function Get-EquationState($doc) {
    if ($doc.OMaths.Count -ne 1) { throw "Expected one equation, found $($doc.OMaths.Count)" }
    $equation = $doc.OMaths.Item(1)
    $math = @([Xml.Linq.XElement]::Parse($equation.Range.WordOpenXML).Descendants($m + 'oMath'))[0]
    if ($null -eq $math) { throw 'Missing m:oMath' }
    $paragraph = [Xml.Linq.XElement]::Parse($doc.Paragraphs.Item(1).Range.WordOpenXML)
    return @{
        Type = [int]$equation.Type
        MathPara = @($paragraph.Descendants($m + 'oMathPara')).Count -gt 0
        Text = $doc.Content.Text
        Math = $math
    }
}

function Test-ReadBack($doc, [string]$source, [string]$expected = $source, [switch]$Display) {
    if ($Display) {
        $doc.Content.Text = "`rend"
        $doc.Range(0, 0).Select()
        $delimiter = if ($source.StartsWith('\begin')) { '' } else { '$$' }
    }
    else {
        $doc.Content.Text = "see  here`rend"
        $doc.Range(4, 4).Select()
        $delimiter = '$'
    }
    $insertion = Invoke-EditorInsertion ($delimiter + $source + $delimiter) $false (New-Conditions $Display.IsPresent)
    if ($insertion.Result -ne $true -or $insertion.Messages) {
        throw "Setup: inserting [$source] returned $($insertion.Result), messages [$($insertion.Messages -join ' | ')]"
    }

    $before = Get-EquationState $doc
    $equation = $doc.OMaths.Item(1)
    $equation.Range.Select()
    $covers = $script:CoversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $conditions = New-Conditions $covers
    $arguments = [object[]]@($equation, $conditions, $null, $false)
    $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
    $refusal = $script:ReadEquation.Invoke($null, $arguments)
    Test-Equal $refusal $null 'ReadEquation refusal'
    Test-Equal $arguments[2] $expected 'initial text'
    if ($null -ne $refusal -or $null -eq $arguments[2]) { return }

    $equation.Range.Select()
    $replacement = Invoke-EditorInsertion $arguments[2] $true $conditions
    Test-Equal $replacement.Result $true 'InsertFromEditor result'
    if ($replacement.Messages) { $script:failures += "replacement messages: $($replacement.Messages -join ' | ')" }
    $after = Get-EquationState $doc
    Test-Equal $after.Type $before.Type 'OMath.Type'
    Test-Equal $after.MathPara $before.MathPara 'm:oMathPara'
    Test-Equal $after.Text $before.Text 'document text'
    Test-Equal ([Xml.Linq.XNode]::DeepEquals($before.Math, $after.Math)) $true 'unchanged m:oMath'
}

$cases = [ordered]@{
    B1 = { Test-ReadBack $doc 'x\in\mathbb{R}\tag{1}' -Display }
    B2 = { Test-ReadBack $doc '\mathcal{L}\tag*{(A)}' -Display }
    B3 = { Test-ReadBack $doc '\mathfrak{g}\tag{B}' -Display }
    B4 = { Test-ReadBack $doc 'x\in\mathbb{R},\tag{1}' -Display }
    B5 = { Test-ReadBack $doc 'x\in\mathtt{R}\tag{1}' -Display }
    B6 = { Test-ReadBack $doc 'x\in\mathbb{1}\tag{1}' -Display }
    B7 = { Test-ReadBack $doc 'x\in\mathbb{R}\tag{$\mathbb{A}$}' -Display }
    B8 = { Test-ReadBack $doc 'x\in\mathbb{R}\tag*{}' -Display }
    B9 = { Test-ReadBack $doc '\begin{equation}x\in\mathbb{R}\label{e:1}\end{equation}' "\begin{equation}`n  x\in\mathbb{R}\label{e:1}`n\end{equation}" -Display }
    B10 = { Test-ReadBack $doc '\begin{align}x&\in\mathbb{R}\\y&=1\end{align}' "\begin{align}`n  x &\in \mathbb{R}\\`n  y &= 1`n\end{align}" -Display }
    B11 = { Test-ReadBack $doc '\mathbb{A+B}\tag{1}' '\mathbb{A}+\mathbb{B}\tag{1}' -Display }
    B12 = { Test-ReadBack $doc '\mathcal{L}(x)\tag{1}' -Display }
    B13 = { Test-ReadBack $doc 'x\in\mathbb{R}' }
    B14 = { Test-ReadBack $doc '\mathcal{L}(x)' }
    B15 = { Test-ReadBack $doc 'a,\mathbb{R},b' }
    B16 = { Test-ReadBack $doc '\mathbb{R}^{n}\to\mathbb{R}' }
    B17 = { Test-ReadBack $doc '\mathbb{\in}x' '\in x' }
    B18 = { Test-ReadBack $doc '\mathcal{L}2\tag{1}' -Display }
    B19 = { Test-ReadBack $doc '\mathbb{R}\alpha\tag{1}' -Display }
    B20 = { Test-ReadBack $doc '\mathbb{R}x\tag{1}' -Display }
    B21 = { Test-ReadBack $doc '\mathcal{L}2' }
    B22 = { Test-ReadBack $doc '\mathfrak{g}\beta' }
    B23 = { Test-ReadBack $doc '2\mathbb{R}' }
    B24 = { Test-ReadBack $doc '\alpha\mathbb{R}' }
    B25 = { Test-ReadBack $doc 'x\in\mathbb{R}' -Display }
    B26 = { Test-ReadBack $doc '\mathbb{1.5}' }
    B27 = { Test-ReadBack $doc '\mathtt{3.14}\tag{1}' -Display }
    B28 = { Test-ReadBack $doc '\mathbb{1}.\tag{1}' -Display }
    B29 = { Test-ReadBack $doc '\mathbb{1}.x' }
    B30 = { Test-ReadBack $doc '\mathbb{.5}' '.\mathbb{5}' }
}

# powershell -File passes "-Case R1,R2" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $CoversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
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
