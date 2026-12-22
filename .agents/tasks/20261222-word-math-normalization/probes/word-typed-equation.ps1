# Probe (prototype of 20261222-word-math-normalization applied and built with test automation; close Word first):
# what LatexEditorCommand.ReadEquation returns for an equation made in Word itself from a-b*c' (spec M1): by
# OMaths.Add + BuildUp of the linear text, and by Selection.TypeText into an empty math zone (Word's math
# AutoCorrect, as typing does). Also replaces each unedited and reports whether its m:oMath is kept.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Show([string]$s) { ($s.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or $_ -in '-', '*', "'") { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join ' ' }
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $ctor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $covers = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $read = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    foreach ($how in 'build-up', 'typed') {
        $doc = $script:HarnessWord.Documents.Add()
        $doc.Content.Text = "`rend"
        if ($how -eq 'build-up') {
            $r = $doc.Range(0, 0); $r.InsertAfter("a-b*c'"); $r = $doc.Range(0, 6)
            $null = $doc.OMaths.Add($r); $doc.OMaths.Item(1).BuildUp()
        } else {
            $null = $doc.OMaths.Add($doc.Range(0, 0))
            $doc.OMaths.Item(1).Range.Select()
            $script:HarnessWord.Selection.TypeText("a-b*c'")
            $doc.OMaths.Item(1).BuildUp()
        }
        $equation = $doc.OMaths.Item(1)
        $before = @([Xml.Linq.XElement]::Parse($equation.Range.WordOpenXML).Descendants($m + 'oMath'))[0]
        $texts = (@($before.Descendants($m + 't')) | ForEach-Object { '[' + (Show $_.Value) + ']' }) -join ' '
        $equation.Range.Select()
        $conditions = $ctor.Invoke(@([bool]$covers.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate)), [CorrectEqn.Core.Latex.LatexMacros]::Empty))
        $arguments = [object[]]@($equation, $conditions, $null)
        $refusal = $read.Invoke($null, $arguments)
        $line = "$how | type $($equation.Type) | m:t $texts | refusal [$refusal] | text [$($arguments[2])]"
        if ($null -eq $refusal) {
            $equation.Range.Select(); $null = [CorrectEqnHarness.DialogWatcher]::Take()
            $result = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $arguments[2], $true, $conditions))
            $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
            $after = @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0]
            $line += " | replaced $result, messages [$(@([CorrectEqnHarness.DialogWatcher]::Take()) -join ' / ')], m:oMath kept $([Xml.Linq.XNode]::DeepEquals($before, $after))"
        }
        Note $line
        $doc.Close([ref]0)
    }
}
finally { Stop-ConversionHarness }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-word-typed-equation.txt')
