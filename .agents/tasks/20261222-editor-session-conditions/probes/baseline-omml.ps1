# Probe (current build): baselines for the acceptance checks that compare equations' m:oMath elements.
# 1. Pasting \lim_{n\to\infty}a_n into an empty paragraph without delimiters, with $...$, and with $$...$$: which
#    pairs give the same m:oMath?
# 2. An inline \lim equation between spaces (` $\lim_{n\to\infty}a_n$ `): ReadEquation's text, and whether replacing
#    it unedited with that text keeps its m:oMath.
# Close Word first; build with -p:EnableTestAutomation=true.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Get-Math($equation) { @([Xml.Linq.XElement]::Parse($equation.Range.WordOpenXML).Descendants($m + 'oMath'))[0] }
function Paste-Into([string]$text) {
    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = "`rend"
    $r = $doc.Paragraphs.Item(1).Range; $r.Collapse(1)
    $messages = Invoke-Paste $r $text
    $math = if ($doc.OMaths.Count) { Get-Math $doc.OMaths.Item(1) } else { $null }
    Note "paste [$text] into an empty paragraph: messages [$($messages -join ' / ')], type $(if ($doc.OMaths.Count) { $doc.OMaths.Item(1).Type })"
    $doc.Close([ref]0)
    return $math
}
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $plain = Paste-Into '\lim_{n\to\infty}a_n'
    $inline = Paste-Into '$\lim_{n\to\infty}a_n$'
    $display = Paste-Into '$$\lim_{n\to\infty}a_n$$'
    Note "plain = inline: $([Xml.Linq.XNode]::DeepEquals($plain, $inline)); plain = display: $([Xml.Linq.XNode]::DeepEquals($plain, $display)); inline = display: $([Xml.Linq.XNode]::DeepEquals($inline, $display))"

    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = " `$\lim_{n\to\infty}a_n`$ `rend"
    $range = $doc.Content; $null = $range.Find.Execute('$\lim_{n\to\infty}a_n$')
    $messages = Invoke-Conversion $range
    $equation = $doc.OMaths.Item(1)
    $before = Get-Math $equation
    $arguments = [object[]]@($equation, $null)
    $refusal = $ReadEquation.Invoke($null, $arguments)
    $equation.Range.Select()
    $null = [CorrectEqnHarness.DialogWatcher]::Take()
    $result = $InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $arguments[1], $true))
    $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
    $after = Get-Math $doc.OMaths.Item(1)
    Note "spaces around: conversion messages [$($messages -join ' / ')], type $($equation.Type), refusal [$refusal], written [$($arguments[1])], replaced $result, messages [$(@([CorrectEqnHarness.DialogWatcher]::Take()) -join ' / ')], m:oMath kept: $([Xml.Linq.XNode]::DeepEquals($before, $after)), equals the inline paste: $([Xml.Linq.XNode]::DeepEquals($after, $inline)), equals the display paste: $([Xml.Linq.XNode]::DeepEquals($after, $display))"
    $doc.Close([ref]0)
}
finally { Stop-ConversionHarness }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-baseline-omml.txt')
