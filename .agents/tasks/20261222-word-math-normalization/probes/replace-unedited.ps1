# Probe (prototype of 20261222-word-math-normalization applied and built with test automation; close Word first):
# the spec's Word check cases R1-R12 plus Word-made equations. For each: make the equation, ReadEquation, replace
# it unedited through InsertFromEditor, and compare type, m:oMathPara, Content.Text and m:oMath before and after.
# On a difference, prints the first differing element of each side.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function MathOf($doc) { @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0] }
function FirstDifference($a, $b) {
    $x = @($a.DescendantsAndSelf()); $y = @($b.DescendantsAndSelf())
    for ($i = 0; $i -lt [Math]::Max($x.Count, $y.Count); $i++) {
        $p = if ($i -lt $x.Count) { $x[$i] } else { $null }; $q = if ($i -lt $y.Count) { $y[$i] } else { $null }
        $ps = if ($p) { $p.Name.LocalName + (($p.Attributes() | ForEach-Object { " $($_.Name.LocalName)=$($_.Value)" }) -join '') + $(if (-not $p.HasElements) { " '$($p.Value)'" }) } else { '-' }
        $qs = if ($q) { $q.Name.LocalName + (($q.Attributes() | ForEach-Object { " $($_.Name.LocalName)=$($_.Value)" }) -join '') + $(if (-not $q.HasElements) { " '$($q.Value)'" }) } else { '-' }
        if ($ps -ne $qs) { return "#$i before [$ps] after [$qs]" }
    }
    'element lists equal'
}
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $ctor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $covers = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $read = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $word = $script:HarnessWord.psobject.BaseObject
    $cases = @(
        @('R1', 'Inline', 'a-b'), @('R2', 'Inline', 'x^{-1}'), @('R3', 'Inline', 'a*b'), @('R4', 'Inline', "f'"),
        @('R5', 'Inline', "f'''"), @('R6', 'Inline', '\mathrm{a-b}'), @('R7', 'Inline', '\text{e-mail}'),
        @('R8', 'Inline', '\operatorname{a-b}x'), @('R9', 'Inline', 'a\xrightarrow{f}b'),
        @('R10', 'Display', '\underline{\underline{x}_2}_2'), @('R11', 'Display', '\sum_{i}(-1)^i a_i'),
        @('R12', 'Display', "x^{-1}+a*b+f'"), @('W-build-up', 'Word', "a-b*c'"), @('W-build-up-2', 'Word', "x^-1+a*b+f'"))
    foreach ($case in $cases) {
        $id, $mode, $source = $case
        $started = Get-Date
        $doc = $script:HarnessWord.Documents.Add()
        try {
            if ($mode -eq 'Inline') {
                $doc.Content.Text = "see  here`rend"; $doc.Range(4, 4).Select()
                $made = $insert.Invoke($null, [object[]]@($word, "`$$source`$", $false, $ctor.Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))))
            } elseif ($mode -eq 'Display') {
                $doc.Content.Text = "`rend"; $doc.Range(0, 0).Select()
                $made = $insert.Invoke($null, [object[]]@($word, "`$`$$source`$`$", $false, $ctor.Invoke(@($true, [CorrectEqn.Core.Latex.LatexMacros]::Empty))))
            } else {
                $doc.Content.Text = "`rend"; $r = $doc.Range(0, 0); $r.InsertAfter($source)
                $null = $doc.OMaths.Add($doc.Range(0, $source.Length)); $doc.OMaths.Item(1).BuildUp(); $made = $true
            }
            $setup = @([CorrectEqnHarness.DialogWatcher]::Take())
            if (-not $made -or $setup.Count) { Note "$id | SETUP FAILED made $made messages [$($setup -join ' / ')]"; continue }
            $equation = $doc.OMaths.Item(1)
            $type = $equation.Type; $para = $doc.Paragraphs.Item(1).Range.WordOpenXML -match 'm:oMathPara'; $text = $doc.Content.Text; $before = MathOf $doc
            $equation.Range.Select()
            $conditions = $ctor.Invoke(@([bool]$covers.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate)), [CorrectEqn.Core.Latex.LatexMacros]::Empty))
            $arguments = [object[]]@($equation, $conditions, $null)
            $refusal = $read.Invoke($null, $arguments)
            if ($null -ne $refusal) { Note "$id | $mode [$source] | REFUSED [$refusal]"; continue }
            $equation.Range.Select()
            $result = $insert.Invoke($null, [object[]]@($word, $arguments[2], $true, $conditions))
            $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(3000)
            $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
            $after = MathOf $doc
            $kept = [Xml.Linq.XNode]::DeepEquals($before, $after)
            $line = "$id | $mode [$source] | text [$($arguments[2])] | replaced $result messages [$($messages -join ' / ')] | type $type->$($doc.OMaths.Item(1).Type) | oMathPara $para->$($doc.Paragraphs.Item(1).Range.WordOpenXML -match 'm:oMathPara') | Content.Text same $($text -eq $doc.Content.Text) | m:oMath kept $kept"
            if (-not $kept) { $line += " | " + (FirstDifference $before $after) }
            Note ($line + " | $([int]((Get-Date) - $started).TotalSeconds) s")
        }
        finally { $doc.Close([ref]0) }
    }
}
finally { Stop-ConversionHarness }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-replace-unedited-prototype.txt')
