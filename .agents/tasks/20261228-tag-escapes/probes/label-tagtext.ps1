# Probe for 20261228-tag-escapes, spec G3 and the Labels-window table: on a build of probes/prototype.diff (Core and
# EquationLabelView.ReadRow) with -p:EnableTestAutomation=true. Part 1: each source of the table converted by the
# add-in, then EquationLabelView.ReadRows (number, label). Part 2: main's OMML (one math run x#(...), from
# result-legacy.txt's inputs) inserted with InsertXML, then ReadRows. Part 3: for three sources, AddLabel eq:a,
# the bookmark text, an \eqref{eq:a} converted in the next paragraph (the paragraph's text) and the read-back
# (LatexEditorCommand.ReadEquation's initial text). Results in result-label-tagtext.txt; progress-label-tagtext.log
# has one line per step. Close Word first.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\FlatOpc.ps1')
$progress = Join-Path $PSScriptRoot 'progress-label-tagtext.log'
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1}' -f (Get-Date), $what) }
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Show-Chars([string]$text) {
    if ($null -eq $text) { return '<null>' }
    ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or [int]$_ -lt 32) { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join ''
}
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
function Get-RowValue($row, [string]$name) { $row.GetType().GetProperty($name, $script:flags).GetValue($row) }
function Show-Rows($range) {
    $listed = $script:ReadRows.Invoke($null, [object[]]@($range))
    if (@($listed).Count -eq 0) { Note '  ReadRows: none' }
    foreach ($row in $listed) {
        $label = Get-RowValue $row 'Label'
        Note "  ReadRows: number [$(Show-Chars ([string](Get-RowValue $row 'Number')))] label $(if ($null -eq $label) { '-' } else { $label })"
    }
    return $listed
}
function Convert-Paragraph($paragraph) {
    $range = $paragraph.Duplicate
    $range.SetRange($paragraph.Start, $paragraph.End - 1)
    $messages = Invoke-Conversion $range
    if ($messages) { Note "  messages: $($messages -join ' | ')" }
}

$sources = @(
    'x\tag{A}', 'x\tag{1}', 'x\tag{1.2}', 'x\tag{AB}\label{e}', 'x\tag*{B}', 'x\tag*{(F)}', 'x\tag{a$\alpha$b}',
    'x\tag{$A$}', 'x\tag{a\&b}', 'x\tag{\#1}', 'x\tag{a#b}', 'x\tag{\&}', '\begin{equation}x\label{f}\end{equation}',
    '\begin{align}a&=b\tag{x\&y}\\c&=d\end{align}', 'x\#y\tag{1}'
)
$M = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
function Main-Math([string]$text) {
    $escaped = [Security.SecurityElement]::Escape($text)
    "<w:p><m:oMathPara xmlns:m=`"$M`"><m:oMath><m:eqArr><m:eqArrPr><m:maxDist m:val=`"1`"/></m:eqArrPr><m:e><m:r><m:t xml:space=`"preserve`">$escaped</m:t></m:r></m:e></m:eqArr></m:oMath></m:oMathPara></w:p>"
}
$legacy = @('x#(A)', 'x#(a\&b)', 'x#(\#1)', 'x#y#(1)')

Step 'start'
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $view = $addin.GetType('CorrectEqn.Numbering.EquationLabelView')
    $ReadRows = $view.GetMethod('ReadRows', $flags)
    $AddLabel = $view.GetMethod('AddLabel', $flags)
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $CoversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
    $Forget = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags)

    Note '# Part 1: converted sources'
    foreach ($source in $sources) {
        $begin = Get-Date
        Note "== $source"
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $doc.Content.Text = '\[' + $source + '\]'
            Convert-Paragraph $doc.Paragraphs.Item(1).Range
            $null = Show-Rows $doc.Content
        }
        catch { Note "  ERROR: $($_.Exception.Message)" }
        finally { $doc.Close([ref]0); Step ('{0} {1:N1} s' -f $source, ((Get-Date) - $begin).TotalSeconds) }
    }

    Note '# Part 2: main''s OMML (one math run)'
    foreach ($text in $legacy) {
        $begin = Get-Date
        Note "== [$text]"
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $doc.Content.InsertXML((New-FlatOpcPackage (Main-Math $text)))
            $parts = @(); foreach ($part in $doc.OMaths.Item(1).Functions.Item(1).EqArray.E.Item(1).Functions) { $parts += "$($part.Type) [$(Show-Chars $part.Range.Text)]" }
            Note "  functions: $($parts -join ', ')"
            $null = Show-Rows $doc.Content
        }
        catch { Note "  ERROR: $($_.Exception.Message)" }
        finally { $doc.Close([ref]0); Step ('legacy {0} {1:N1} s' -f $text, ((Get-Date) - $begin).TotalSeconds) }
    }

    Note '# Part 3: AddLabel, reference, read-back'
    foreach ($source in 'x\tag{A}', 'x\tag{a$\alpha$b}', 'x\tag*{(F)}') {
        $begin = Get-Date
        Note "== $source"
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $doc.Content.Text = "\[$source\]`rsee \eqref{eq:a} here`rend"
            Convert-Paragraph $doc.Paragraphs.Item(1).Range
            $listed = Show-Rows $doc.Paragraphs.Item(1).Range
            if (@($listed).Count -ne 1) { continue }
            $result = $AddLabel.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, @($listed)[0], 'eq:a'))
            Note "  AddLabel: $(if ($null -eq $result) { 'null' } else { $result })"
            if ($doc.Bookmarks.Exists('CEq_eq_ca')) { Note "  bookmark text [$(Show-Chars $doc.Bookmarks.Item('CEq_eq_ca').Range.Text)]" } else { Note '  bookmark missing' }
            $line = $doc.Paragraphs.Item(2).Range
            $found = $line.Duplicate
            if ($found.Find.Execute('\eqref{eq:a}')) { $messages = Invoke-Conversion $found; if ($messages) { Note "  reference messages: $($messages -join ' | ')" } }
            Note "  reference paragraph [$(Show-Chars $doc.Paragraphs.Item(2).Range.Text)]"
            $equation = $doc.OMaths.Item(1)
            $equation.Range.Select()
            $covers = $CoversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
            $conditions = $conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
            $arguments = [object[]]@($equation, $conditions, $null, $false)
            $null = $Forget.Invoke($null, @())
            $refusal = $ReadEquation.Invoke($null, $arguments)
            Note "  ReadEquation refusal: $(if ($null -eq $refusal) { 'null' } else { $refusal }); text [$(Show-Chars ([string]$arguments[2]))]"
        }
        catch { Note "  ERROR: $($_.Exception.Message)" }
        finally { $doc.Close([ref]0); Step ('part 3 {0} {1:N1} s' -f $source, ((Get-Date) - $begin).TotalSeconds) }
    }
}
finally { Stop-ConversionHarness; Step 'end' }
$out | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'result-label-tagtext.txt') -Encoding utf8
