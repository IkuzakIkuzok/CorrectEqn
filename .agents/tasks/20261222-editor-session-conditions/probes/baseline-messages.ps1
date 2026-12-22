# Probe (current build): messages and refusals the acceptance checks expect.
# 1. ReadEquation on an equation `\vec{a}+b` holding a bookmark on `b` (expected: not writable, w:bookmarkStart).
# 2. InsertFromEditor at a caret inside "see  here" (not a whole paragraph) with `$$a$$`: the message.
# 3. The editor's message (LatexErrorText.Describe, Editor origin) for `\frac{a}{b}` read with
#    \renewcommand{\frac}[3]{#1#2#3}.
# Close Word first; build with -p:EnableTestAutomation=true.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $core = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn.Core' } | Select-Object -First 1
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)

    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = "see `$\vec{a}+b`$ here`rend"
    $range = $doc.Content; $null = $range.Find.Execute('$\vec{a}+b$')
    $messages = Invoke-Conversion $range
    $equation = $doc.OMaths.Item(1)
    $b = $equation.Range.Duplicate; $null = $b.Find.Execute([string][char]::ConvertFromUtf32(0x1D44F))
    $null = $doc.Bookmarks.Add('probe', $b)
    $arguments = [object[]]@($equation, $null)
    Note "bookmark on b: conversion messages [$($messages -join ' / ')], bookmark $($b.Start)-$($b.End) in equation $($equation.Range.Start)-$($equation.Range.End), refusal [$($ReadEquation.Invoke($null, $arguments))]"
    $doc.Close([ref]0)

    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = "see  here`rend"
    $doc.Range(4, 4).Select()
    $null = [CorrectEqnHarness.DialogWatcher]::Take()
    $result = $InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, '$$a$$', $false))
    $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
    Note "`$`$a`$`$ at a caret in text: result $result, messages [$(@([CorrectEqnHarness.DialogWatcher]::Take()) -join ' / ')], equations $($doc.OMaths.Count)"
    $doc.Close([ref]0)

    $macros = $core.GetType('CorrectEqn.Core.Latex.LatexMacros').GetMethod('Parse').Invoke($null, @('\renewcommand{\frac}[3]{#1#2#3}'))
    $reading = $core.GetType('CorrectEqn.Core.EquationSource').GetMethod('Read').Invoke($null, @('\frac{a}{b}', [Func[bool]]{ $false }, $macros))
    $editor = [Enum]::Parse($addin.GetType('CorrectEqn.Conversion.LatexOrigin'), 'Editor')
    $describe = $addin.GetType('CorrectEqn.Conversion.LatexErrorText').GetMethod('Describe', $flags)
    Note "\frac with the 3-argument \frac: kind $($reading.Error.Kind), message [$($describe.Invoke($null, @($reading.Error, '\frac{a}{b}', $editor)))]"
}
finally { Stop-ConversionHarness }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-baseline-messages.txt')
