<#
.SYNOPSIS
Checks the LaTeX editor's opening and insertion conditions in hidden Word (W1-W11).

.DESCRIPTION
Creates every equation through InsertFromEditor with explicit conditions, independent of the user's macro file.
Close Word first. Message boxes are answered automatically. Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorConditions.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-EditorConditions.ps1 -Case W4a,W4b,W4c
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$vecMacros = '\renewcommand{\vec}[1]{\mathbf{#1}}'
$inlineLimit = '$\lim_{n\to\infty}a_n$'
$displayLimit = '$$\lim_{n\to\infty}a_n$$'

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) { $script:failures += "$($what): [$actual], expected [$expected]" }
}

function New-Conditions([bool]$covers, [string]$definitions) {
    $macros = [CorrectEqn.Core.Latex.LatexMacros]::Parse($definitions)
    return $script:conditionsConstructor.Invoke(@($covers, $macros))
}

function Get-Coverage {
    return $script:CoversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
}

function Invoke-EditorInsertion([string]$text, [bool]$replacing, $conditions) {
    $stray = @([CorrectEqnHarness.DialogWatcher]::Take())
    if ($stray) { $script:failures += "messages before insertion: $($stray -join ' | ')" }
    $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $replacing, $conditions)
    $result = $script:InsertFromEditor.Invoke($null, $arguments)
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    return @{ Result = $result; Messages = @([CorrectEqnHarness.DialogWatcher]::Take()) }
}

function Insert-Text($doc, [int]$position, [string]$text, [bool]$covers, [string]$definitions = '') {
    $doc.Range($position, $position).Select()
    $insertion = Invoke-EditorInsertion $text $false (New-Conditions $covers $definitions)
    if ($insertion.Result -ne $true -or $insertion.Messages) {
        throw "Setup: inserting [$text] returned $($insertion.Result), messages [$($insertion.Messages -join ' | ')]"
    }
    if ($doc.OMaths.Count -ne 1) { throw "Setup: expected one equation, found $($doc.OMaths.Count)" }
    return $doc.OMaths.Item(1)
}

function Read-Equation($equation, [string]$definitions) {
    $equation.Range.Select()
    $covers = Get-Coverage
    $conditions = New-Conditions $covers $definitions
    $arguments = [object[]]@($equation, $conditions, $null, $false)
    $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
    $refusal = $script:ReadEquation.Invoke($null, $arguments)
    return @{ Refusal = $refusal; Text = $arguments[2]; Conditions = $conditions; Covers = $covers }
}

function Get-Math($equation) {
    $math = @([Xml.Linq.XElement]::Parse($equation.Range.WordOpenXML).Descendants($m + 'oMath'))[0]
    if ($null -eq $math) { throw 'Missing m:oMath' }
    return $math
}

function Get-InsertedMath([string]$text) {
    $reference = $script:HarnessWord.Documents.Add()
    try {
        $reference.Content.Text = "`rend"
        return Get-Math (Insert-Text $reference 0 $text $true)
    }
    finally { $reference.Close([ref]0) }
}

function Test-Layout($doc, [int]$type, [string]$stage) {
    Test-Equal ([int]$doc.OMaths.Count) 1 "$stage equation count"
    Test-Equal ([int]$doc.OMaths.Item(1).Type) $type "$stage OMath.Type"
    $paragraph = [Xml.Linq.XElement]::Parse($doc.Paragraphs.Item(1).Range.WordOpenXML)
    Test-Equal (@($paragraph.Descendants($m + 'oMathPara')).Count -gt 0) ($type -eq 0) "$stage m:oMathPara"
}

function Test-Replacement($doc, [int]$position, [string]$source, [int]$type, [bool]$covers, [string]$expected) {
    $equation = Insert-Text $doc $position $source ($type -eq 0)
    Test-Layout $doc $type 'before'
    $text = $doc.Content.Text
    $math = Get-Math $equation
    $opening = Read-Equation $equation ''
    Test-Equal $opening.Covers $covers 'paragraph coverage'
    Test-Equal $opening.Refusal $null 'ReadEquation refusal'
    Test-Equal $opening.Text $expected 'initial text'
    if ($null -ne $opening.Refusal -or $null -eq $opening.Text) { return }
    $equation.Range.Select()
    $replacement = Invoke-EditorInsertion $opening.Text $true $opening.Conditions
    Test-Equal $replacement.Result $true 'InsertFromEditor result'
    if ($replacement.Messages) { $script:failures += "replacement messages: $($replacement.Messages -join ' | ')" }
    Test-Layout $doc $type 'after'
    Test-Equal $doc.Content.Text $text 'document text'
    Test-Equal ([Xml.Linq.XNode]::DeepEquals($math, (Get-Math $doc.OMaths.Item(1)))) $true 'unchanged m:oMath'
}

function Test-InsertedMath($equation, [string]$same, [string]$different) {
    $math = Get-Math $equation
    Test-Equal ([Xml.Linq.XNode]::DeepEquals($math, (Get-InsertedMath $same))) $true "math matches [$same]"
    Test-Equal ([Xml.Linq.XNode]::DeepEquals($math, (Get-InsertedMath $different))) $false "math matches [$different]"
}

function Test-Refusal($doc, [string]$text, [string]$definitions, [string]$expected) {
    $doc.Range(4, 4).Select()
    $insertion = Invoke-EditorInsertion $text $false (New-Conditions $false $definitions)
    Test-Equal $insertion.Result $false 'InsertFromEditor result'
    $firstLine = ($insertion.Messages[0] -split ' / ', 2)[0] -creplace '^CorrectEqn: ', ''
    Test-Equal $firstLine $expected 'first message'
    Test-Equal ([int]$doc.OMaths.Count) 0 'equation count'
}

$cases = [ordered]@{
    W1 = {
        $doc.Content.Text = "see  here`rend"
        $equation = Insert-Text $doc 4 '$\vec{a}+b$' $false
        $opening = Read-Equation $equation $vecMacros
        Test-Equal $opening.Refusal 'This equation cannot be edited: with the macros redefined in macros.tex, its LaTeX does not give back the original equation. Check the definitions in macros.tex.' 'ReadEquation'
    }
    W2 = {
        $doc.Content.Text = "see  here`rend"
        $equation = Insert-Text $doc 4 '$\vec{a}+b$' $false
        $opening = Read-Equation $equation ''
        Test-Equal $opening.Refusal $null 'ReadEquation refusal'
        Test-Equal $opening.Text '\vec{a}+b' 'initial text'
    }
    W3 = {
        $doc.Content.Text = "see  here`rend"
        $equation = Insert-Text $doc 4 '$\vec{a}+b$' $false
        $b = $equation.Range.Duplicate
        if (-not $b.Find.Execute([char]::ConvertFromUtf32(0x1D44F))) { throw 'Setup: math italic b not found' }
        $null = $doc.Bookmarks.Add('probe', $b)
        $opening = Read-Equation $equation $vecMacros
        Test-Equal $opening.Refusal 'This equation cannot be written as LaTeX (w:bookmarkStart).' 'ReadEquation'
    }
    W4a = {
        $doc.Content.Text = "see  here`rend"
        Test-Replacement $doc 4 $inlineLimit 1 $false '\lim_{n\to\infty}a_{n}'
    }
    W4b = {
        $doc.Content.Text = "`rend"
        Test-Replacement $doc 0 $displayLimit 0 $true '\lim_{n\to\infty}a_{n}'
    }
    W4c = {
        $doc.Content.Text = "  `rend"
        Test-Replacement $doc 1 $inlineLimit 1 $true '\lim\nolimits_{n\to\infty}a_{n}'
    }
    W5 = {
        $doc.Content.Text = "`rend"
        $equation = Insert-Text $doc 0 '\vec{a}' $true $vecMacros
        Test-InsertedMath $equation '\mathbf{a}' '\vec{a}'
    }
    W6 = {
        $doc.Content.Text = "`rend"
        $doc.Range(0, 0).Select()
        Test-Equal (Get-Coverage) $true 'actual caret coverage'
        $equation = Insert-Text $doc 0 '\lim_{n\to\infty}a_n' $false
        Test-InsertedMath $equation $inlineLimit $displayLimit
    }
    W7 = {
        $doc.Content.Text = "`rend"
        $equation = Insert-Text $doc 0 $inlineLimit $true
        Test-InsertedMath $equation $inlineLimit $displayLimit
    }
    W8 = {
        $doc.Content.Text = "see  here`rend"
        Test-Refusal $doc '$$a$$' '' 'To insert a display equation, place the cursor in an empty paragraph or select the whole paragraph before opening the editor.'
    }
    W9 = {
        $doc.Content.Text = "see  here`rend"
        Test-Refusal $doc '\frac{a}{b}' '\renewcommand{\frac}[3]{#1#2#3}' 'Missing argument: \frac'
    }
    W10 = {
        $doc.Content.Text = "a`r  x  `rb"
        $doc.Range(4, 5).Select()
        $insertion = Invoke-EditorInsertion '\[y\]' $false (New-Conditions $true '')
        Test-Equal $insertion.Result $true 'InsertFromEditor result'
        Test-Equal $insertion.Messages.Count 0 'message count'
        $y = [char]::ConvertFromUtf32(0x1D466)
        Test-Equal $doc.Content.Text "a`r$y`rb`r" 'document text'
        Test-Equal $doc.OMaths.Count 1 'equation count'
        $math = $doc.OMaths.Item(1)
        Test-Equal ([int]$math.Type) 0 'equation type'
        Test-Equal "$($math.Range.Start)-$($math.Range.End)" '2-4' 'equation range'
        $selection = $script:HarnessWord.Selection
        Test-Equal "$($selection.Start)-$($selection.End)" '5-5' 'selection'
    }
    W11 = {
        $doc.Content.Text = "a`r  x  `rb"
        $null = $doc.Bookmarks.Add('lead', $doc.Range(2, 4))
        $doc.Range(4, 5).Select()
        $insertion = Invoke-EditorInsertion '\[y\]' $false (New-Conditions $true '')
        Test-Equal $insertion.Result $false 'InsertFromEditor result'
        Test-Equal $insertion.Messages.Count 1 'message count'
        Test-Equal $insertion.Messages[0] 'CorrectEqn: To insert a display equation, place the cursor in an empty paragraph or select the whole paragraph before opening the editor.' 'message'
        Test-Equal $doc.Content.Text "a`r  x  `rb`r" 'document text'
        Test-Equal $doc.OMaths.Count 0 'equation count'
        $selection = $script:HarnessWord.Selection
        Test-Equal "$($selection.Start)-$($selection.End)" '4-5' 'selection'
        $lead = $doc.Bookmarks.Item('lead').Range
        Test-Equal "$($lead.Start)-$($lead.End)" '2-4' 'lead bookmark'
    }
}

# powershell -File passes "-Case W1,W2" as one string.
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
