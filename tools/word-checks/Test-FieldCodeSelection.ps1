<#
.SYNOPSIS
Checks that a selection inside a field's code, hidden or shown, is refused as not plain text, in hidden Word (C1-C11).

.DESCRIPTION
Close Word first and use a test automation build. The harness answers message boxes automatically.
Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-FieldCodeSelection.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-FieldCodeSelection.ps1 -Case C1,C2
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

function Assert-FieldCode([int]$start, [int]$end) {
    $code = $doc.Fields.Item(1).Code
    if ($code.Start -ne $start -or $code.End -ne $end) {
        throw "Setup: expected field code $start-$end, got $($code.Start)-$($code.End)"
    }
}

function New-PageField {
    $doc.Content.Text = 'see  here'
    $null = $doc.Fields.Add($doc.Range(4, 4), 33)
    Assert-FieldCode 5 27
}

function Test-Selection([string]$expected) {
    $selected = $script:HarnessWord.Selection
    Test-Equal "$($selected.Start)-$($selected.End)" $expected 'selection'
}

function Test-Document([string]$text = "see 1 here`r") {
    Test-Equal $doc.Fields.Count 1 'fields'
    Test-Equal $doc.OMaths.Count 0 'equations'
    Test-Equal $doc.Content.Text $text 'text'
}

function Test-Refusal($messages, [string]$selection, [string]$message = 'CorrectEqn: Select text only.') {
    Test-Selection $selection
    Test-Equal $messages.Count 1 'message count'
    Test-Equal ($messages -join ' | ') $message 'message'
}

function Test-Conversion([string]$selection, [string]$message = 'CorrectEqn: Select text only.') {
    $messages = @(Invoke-Conversion $script:HarnessWord.Selection.Range)
    Test-Refusal $messages $selection $message
}

function Test-Paste([string]$selection, [string]$message = 'CorrectEqn: Select text only.') {
    $messages = @(Invoke-Paste $script:HarnessWord.Selection.Range '$y$')
    Test-Equal $script:HarnessPasteResult $false 'paste result'
    Test-Refusal $messages $selection $message
}

function Get-Messages {
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    return [CorrectEqnHarness.DialogWatcher]::Take()
}

$cases = [ordered]@{
    C1 = {
        New-PageField
        $doc.Range(6, 9).Select()
        Test-Conversion '6-9'
        Test-Document
    }
    C2 = {
        New-PageField
        $doc.Fields.Item(1).Code.Select()
        Test-Conversion '5-27'
        Test-Document
    }
    C3 = {
        New-PageField
        $view.ShowFieldCodes = $true
        $doc.Range(6, 9).Select()
        $view.ShowFieldCodes = $false
        Test-Selection '6-9'
        Test-Conversion '6-9'
        Test-Document
    }
    C4 = {
        $doc.Content.Text = "Intro`rtext`r  \[x\]  `rb"
        $doc.Paragraphs.Item(1).Style = -2
        $end = $doc.Paragraphs.Item(2).Range.End - 1
        $doc.Range($end, $end).Select()
        $script:HarnessWord.Selection.InsertCrossReference(1, (-1), 1)
        Assert-FieldCode 11 30
        $before = $doc.Content.Text
        $doc.Range(13, 18).Select()
        Test-Conversion '13-18'
        Test-Document $before
    }
    C5 = {
        New-PageField
        $doc.Range(6, 9).Select()
        Test-Paste '6-9'
        Test-Document
    }
    C6 = {
        New-PageField
        $doc.Range(6, 9).Select()
        $constructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
        $conditions = $constructor.Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
        $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
        $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, '$y$', $false, $conditions)
        Test-Equal @(Get-Messages).Count 0 'messages before insertion'
        $result = $insert.Invoke($null, $arguments)
        Test-Equal $result $false 'InsertFromEditor result'
        Test-Refusal @(Get-Messages) '6-9'
        Test-Document
    }
    C7 = {
        New-PageField
        $doc.Range(6, 9).Select()
        $target = $addin.GetType('CorrectEqn.Conversion.ConversionTarget')
        foreach ($method in 'CheckEditorTarget', 'CheckPasteTarget') {
            $arguments = [object[]]@($script:HarnessWord.Selection.Range.Duplicate, $null)
            $result = $target.GetMethod($method, $flags).Invoke($null, $arguments)
            Test-Equal $result 'Select text only.' "$method refusal"
            Test-Equal $arguments[1] $null "$method equation"
            Test-Equal @(Get-Messages).Count 0 "$method message count"
        }
    }
    C8 = {
        New-PageField
        $view.ShowFieldCodes = $true
        $doc.Range(6, 9).Select()
        Test-Conversion '6-9'
        $view.ShowFieldCodes = $false
        Test-Document
    }
    C9 = {
        New-PageField
        $field = $doc.Fields.Item(1)
        $showCodes = $field.ShowCodes
        try {
            $field.ShowCodes = $true
            $doc.Range(6, 9).Select()
            Test-Conversion '6-9'
            $field.ShowCodes = $false
            Test-Document
        }
        finally { $field.ShowCodes = $showCodes }
    }
    C10 = {
        New-PageField
        $doc.Range(7, 7).Select()
        Test-Conversion '7-7' 'CorrectEqn: No equation to convert was found at the cursor.'
        Test-Document
    }
    C11 = {
        New-PageField
        $doc.Range(7, 7).Select()
        Test-Paste '7-7' 'CorrectEqn: Cannot paste inside an equation or a field.'
        Test-Document
    }
}

# powershell -File passes "-Case C1,C2" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = $script:HarnessConvert.DeclaringType.Assembly
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($false))
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $view = $script:HarnessWord.ActiveWindow.View
            $showFieldCodes = $view.ShowFieldCodes
            try {
                $view.ShowFieldCodes = $false
                & $cases[$name]
            }
            finally { $view.ShowFieldCodes = $showFieldCodes }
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
