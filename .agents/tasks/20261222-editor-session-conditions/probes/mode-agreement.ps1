# Probe: for an equation the editor opens on, does the equation's own type (display or inline, which
# LatexEditorCommand.ReadEquation writes with) agree with ConversionTarget.CoversWholeParagraphs on the selected
# equation (which decides the default mode when the editor replaces it)? Also replaces each equation unedited with its
# written LaTeX, as the editor does, and reports the result. Close Word first; build with -p:EnableTestAutomation=true.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }

function New-Document([string[]]$lines) {
    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = $lines -join "`r"
    return $doc
}
function Convert-Find($doc, [string]$text) {
    $range = $doc.Content
    if (-not $range.Find.Execute($text)) { throw "not found: $text" }
    $messages = Invoke-Conversion $range
    if ($messages) { throw "conversion messages: $($messages -join ' | ')" }
}
function Report([string]$name, $doc, $equation) {
    $type = $equation.Type
    $equation.Range.Select()
    $covers = $Covers.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $arguments = [object[]]@($equation, $null)
    $refusal = $ReadEquation.Invoke($null, $arguments)
    $text = $arguments[1]
    $line = "$name | type $type | covers $covers | refusal [$refusal] | written [$($text -replace "`n", '\n')]"
    if ($null -eq $refusal) {
        $equation.Range.Select()
        $null = [CorrectEqnHarness.DialogWatcher]::Take()
        $result = $InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $true))
        $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
        $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
        $types = @($doc.OMaths | ForEach-Object { $_.Type }) -join ','
        $line += " | replaced $result, messages [$($messages -join ' / ')], types after [$types], text [$(Format-StoryText $doc.Content.Text)]"
    }
    Note $line
}

$cases = [ordered]@{
    'inline in text' = { $d = New-Document @('see $a+b$ here', 'end'); Convert-Find $d '$a+b$'; ,@($d, $d.OMaths.Item(1)) }
    'display paragraph' = { $d = New-Document @('$$a+b$$', 'end'); Convert-Find $d '$$a+b$$'; ,@($d, $d.OMaths.Item(1)) }
    'inline alone' = { $d = New-Document @('$a+b$', 'end'); Convert-Find $d '$a+b$'; ,@($d, $d.OMaths.Item(1)) }
    'inline with spaces around' = { $d = New-Document @(' $a+b$ ', 'end'); Convert-Find $d '$a+b$'; ,@($d, $d.OMaths.Item(1)) }
    'inline after a tab' = { $d = New-Document @("`t`$a+b`$", 'end'); Convert-Find $d '$a+b$'; ,@($d, $d.OMaths.Item(1)) }
    'display with an anchor' = {
        $d = New-Document @('$$a+b$$', 'end'); Convert-Find $d '$$a+b$$'
        $null = $d.Shapes.AddTextbox(1, 100, 100, 50, 30, $d.Paragraphs.Item(1).Range)
        ,@($d, $d.OMaths.Item(1)) }
    'inline in a table cell alone' = {
        $d = New-Document @('x', 'end'); $t = $d.Tables.Add($d.Paragraphs.Item(1).Range, 1, 2)
        $t.Cell(1, 1).Range.Text = '$a+b$'; $r = $t.Cell(1, 1).Range; $r.SetRange($r.Start, $r.End - 1)
        $messages = Invoke-Conversion $r; if ($messages) { throw "conversion messages: $($messages -join ' | ')" }
        ,@($d, $d.OMaths.Item(1)) }
}

Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $Covers = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    foreach ($name in $cases.Keys) {
        $doc = $null
        try { $pair = & $cases[$name]; $doc = $pair[0]; Report $name $doc $pair[1] }
        catch { Note "$name | ERROR $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { if ($null -ne $doc) { $doc.Close([ref]0) } }
    }
}
finally { Stop-ConversionHarness }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-mode-agreement.txt')
