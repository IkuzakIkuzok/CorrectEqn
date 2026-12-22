# Probe (current build): does an unedited replacement through the editor's path keep the equation's type
# (OMath.Type), the paragraph's m:oMathPara, the story text and the m:oMath? Three \lim equations: inline in text,
# a display paragraph, inline between spaces. Each is made twice: by conversion, and by the editor's insertion at a
# caret (as the new Word check sets them up without the harness's conversion). Close Word first; build with -p:EnableTestAutomation=true.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Get-State($doc) {
    $equation = $doc.OMaths.Item(1)
    $math = @([Xml.Linq.XElement]::Parse($equation.Range.WordOpenXML).Descendants($m + 'oMath'))[0]
    $para = @([Xml.Linq.XElement]::Parse($doc.Paragraphs.Item(1).Range.WordOpenXML).Descendants($m + 'oMathPara')).Count
    return @{ Type = $equation.Type; Para = $para; Text = (Format-StoryText $doc.Content.Text); Math = $math }
}
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $cases = [ordered]@{
        'inline in text' = @("see `$\lim_{n\to\infty}a_n`$ here`rend", '$\lim_{n\to\infty}a_n$', 4)
        'display paragraph' = @("`$`$\lim_{n\to\infty}a_n`$`$`rend", '$$\lim_{n\to\infty}a_n$$', 0)
        'inline between spaces' = @(" `$\lim_{n\to\infty}a_n`$ `rend", '$\lim_{n\to\infty}a_n$', 1)
    }
    foreach ($name in $cases.Keys) {
      foreach ($setup in 'conversion', 'insertion') {
        $doc = $script:HarnessWord.Documents.Add()
        if ($setup -eq 'conversion') {
            $doc.Content.Text = $cases[$name][0]
            $range = $doc.Content; $null = $range.Find.Execute($cases[$name][1])
            $messages = Invoke-Conversion $range
        } else {
            $doc.Content.Text = $cases[$name][0].Replace($cases[$name][1], '')
            $doc.Range($cases[$name][2], $cases[$name][2]).Select()
            $null = [CorrectEqnHarness.DialogWatcher]::Take()
            $null = $InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $cases[$name][1], $false))
            $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
            $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
        }
        $before = Get-State $doc
        $arguments = [object[]]@($doc.OMaths.Item(1), $null)
        $refusal = $ReadEquation.Invoke($null, $arguments)
        $doc.OMaths.Item(1).Range.Select()
        $null = [CorrectEqnHarness.DialogWatcher]::Take()
        $result = $InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $arguments[1], $true))
        $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
        $after = Get-State $doc
        Note "$name by $setup | setup messages [$($messages -join ' / ')] | before: type $($before.Type), oMathPara $($before.Para), text [$($before.Text)] | written [$($arguments[1])], replaced $result, messages [$(@([CorrectEqnHarness.DialogWatcher]::Take()) -join ' / ')] | after: type $($after.Type), oMathPara $($after.Para), text [$($after.Text)], m:oMath kept $([Xml.Linq.XNode]::DeepEquals($before.Math, $after.Math))"
        $doc.Close([ref]0)
      }
    }
}
finally { Stop-ConversionHarness }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-replace-types.txt')
