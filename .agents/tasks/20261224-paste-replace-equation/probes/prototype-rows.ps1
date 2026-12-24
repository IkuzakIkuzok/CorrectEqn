<#
Probe for 20261224-paste-replace-equation: Paste LaTeX over a selected equation with the prototype
(probes/prototype.diff) on an EnableTestAutomation build, in a hidden Word through tools/harness/ConversionHarness.ps1.
Prints per case the selection, the messages and result, the text and equations after, one Undo, and more.
Close Word first.
#>
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string[]]$Case = @(),
    [string]$SaveFolder = [IO.Path]::GetTempPath())

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'

function Out([string]$text) { Write-Output "  $text" }
function Text($range) { Format-StoryText $range.Text }
function Linear([string]$t) { ((Format-StoryText $t) -replace '[\uD835][\uDC00-\uDFFF]', '') + '{' + (([regex]::Matches($t, '\uD835[\uDC00-\uDFFF]') | ForEach-Object { [char]::ConvertToUtf32($_.Value, 0).ToString('X') }) -join ',') + '}' }
function Maths($range) { (@($range.OMaths) | ForEach-Object { "$($_.Range.Start)-$($_.Range.End)/t$($_.Type)[$(Linear $_.Range.Text)]" }) -join ' ' }
function State([string]$label, $story) { Out "$label text [$(Text $story)] maths $(Maths $story) paras $($story.Paragraphs.Count) revs $($script:doc.Revisions.Count)" }

function Make($range, [string]$latex) {
    $messages = @(Invoke-Paste $range $latex)
    if ($messages -or -not $script:HarnessPasteResult) { throw "Setup paste [$latex]: $($messages -join ' | ')" }
}

# Pastes $latex over $select (a range to select) and reports.
function Replace($select, [string]$latex, $story) {
    if ($null -eq $story) { $story = $script:doc.Content }
    State 'before' $story
    $select.Select()
    $s = $script:HarnessWord.Selection
    Out "selection $($s.Start)-$($s.End) [$(Format-StoryText $s.Text)]"
    $messages = @(Invoke-Paste $s.Range $latex)
    Out "paste [$latex] -> $($script:HarnessPasteResult) $(if ($messages) { 'messages: ' + ($messages -join ' | ') } else { 'no message' })"
    State 'after ' $story
    $c = $script:HarnessWord.Selection
    Out "caret $($c.Start)-$($c.End) font [$($c.Font.Name)]"
}

function Undo1($story) {
    if ($null -eq $story) { $story = $script:doc.Content }
    $null = $script:doc.Undo(1)
    State 'undo  ' $story
}

function Alone([string]$latex) {
    $doc.Content.Text = "before`r`rafter"
    $p = $doc.Paragraphs.Item(2).Range.Start
    Make $doc.Range($p, $p) $latex
}

$cases = [ordered]@{
    P1 = { $doc.Content.Text = 'p  q'; Make $doc.Range(2, 2) '$a+b$'; Replace $doc.OMaths.Item(1).Range '$c^2$'; Undo1 }
    P2 = { $doc.Content.Text = 'p '; Make $doc.Range(2, 2) '$a+b$'; Replace $doc.OMaths.Item(1).Range '\[c\]'; Undo1 }
    P3 = { Alone '\[a+b\]'; Replace $doc.Paragraphs.Item(2).Range '\[c\]'; Undo1 }
    P4 = { Alone '\[a+b\]'; Replace $doc.OMaths.Item(1).Range '$c$'; Undo1 }
    P5 = { Alone '$a+b$'; Replace $doc.Paragraphs.Item(2).Range '$c$'; Undo1 }
    P6 = { Alone '\begin{equation}a\label{eq:a}\end{equation}'; Replace $doc.Paragraphs.Item(2).Range '\begin{equation}c\label{eq:a}\end{equation}'; Out "bookmarks $((@($doc.Bookmarks) | ForEach-Object { $_.Name + ' ' + $_.Range.Start + '-' + $_.Range.End }) -join ', ')"; Undo1 }
    P7 = {
        Alone '\begin{equation}a\label{eq:a}\end{equation}'
        $end = $doc.Content.End - 1; Make $doc.Range($end, $end) '\eqref{eq:a}'
        Replace $doc.Paragraphs.Item(2).Range '\[c\]'
    }
    P8 = {
        $t = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        $cell = $t.Cell(1, 1).Range; Make $doc.Range($cell.Start, $cell.Start) '$a+b$'
        $e = $doc.OMaths.Item(1).Range; $cp = $t.Cell(1, 1).Range.Paragraphs.Item(1).Range
        Out "cell paragraphs $($t.Cell(1,1).Range.Paragraphs.Count) first $($cp.Start)-$($cp.End) cell $($t.Cell(1,1).Range.Start)-$($t.Cell(1,1).Range.End) eq $($e.Start)-$($e.End)"
        Replace $cp '$c$'; Undo1
        Replace $t.Cell(1, 1).Range '$c$'; Undo1
        $t.Cell(1, 1).Select(); Out "Cell.Select: selection $($script:HarnessWord.Selection.Start)-$($script:HarnessWord.Selection.End) range $($script:HarnessWord.Selection.Range.Start)-$($script:HarnessWord.Selection.Range.End)"
        Replace $script:HarnessWord.Selection.Range '$c$'
    }
    P8b = {
        $t = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        $cell = $t.Cell(1, 1).Range; Make $doc.Range($cell.Start, $cell.Start) '\[a+b\]'
        $c = $t.Cell(1, 1).Range
        Out "cell paragraphs $($c.Paragraphs.Count): $((@($c.Paragraphs) | ForEach-Object { "$($_.Range.Start)-$($_.Range.End)" }) -join ' ') cell $($c.Start)-$($c.End)"
        $t.Cell(1, 1).Select(); Out "Cell.Select: selection $($script:HarnessWord.Selection.Start)-$($script:HarnessWord.Selection.End) paragraphs $($script:HarnessWord.Selection.Range.Paragraphs.Count)"
        $d = $script:HarnessWord.Selection.Range.Duplicate; $p1 = $d.Paragraphs.Item(1).Range
        Out "duplicate $($d.Start)-$($d.End) Paragraphs[1] $($p1.Start)-$($p1.End) OMaths in it: $((@($p1.OMaths) | ForEach-Object { "$($_.Range.Start)-$($_.Range.End)" }) -join ' ')"
        $check = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CheckPasteTarget', $flags)
        $a2 = [object[]]@($d, $null); $r = $check.Invoke($null, $a2)
        Out "CheckPasteTarget: refusal [$r] equation $(if ($a2[1]) { "$($a2[1].Range.Start)-$($a2[1].Range.End)" } else { 'none' }); range now $($d.Start)-$($d.End)"
        Replace $script:HarnessWord.Selection.Range '\[c\]'
    }
    P9 = {
        $doc.Content.Text = 'anchor'
        $box = $doc.Shapes.AddTextbox(1, 100, 100, 200, 60, $doc.Paragraphs.Item(1).Range)
        $tr = $box.TextFrame.TextRange
        $tr.Text = "x`r`ry"
        $p = $tr.Paragraphs.Item(2).Range
        $at = $p.Duplicate; $at.SetRange($p.Start, $p.Start)
        Make $at '\[a\]'
        Replace $tr.Paragraphs.Item(2).Range '\[c\]' $box.TextFrame.TextRange
        Undo1 $box.TextFrame.TextRange
    }
    P10 = { $doc.Content.Text = 'p  q'; Make $doc.Range(2, 2) '$a+b$'; Replace $doc.Range(1, 8) '$c$' }
    P11 = { $doc.Content.Text = 'p  q'; Make $doc.Range(2, 2) '$a+b$'; Replace $doc.Range(3, 3) '$c$' }
    P12 = { $doc.Content.Text = 'p  q'; Make $doc.Range(2, 2) '$a+b$'; Replace $doc.Range(2, 4) '$c$' }
    P13 = { $doc.Content.Text = 'p  q'; $doc.TrackRevisions = $true; Make $doc.Range(2, 2) '$a+b$'; Replace $doc.OMaths.Item(1).Range '$c$' }
    P14 = { $doc.Content.Text = 'p  q'; Make $doc.Range(2, 2) '$a+b$'; $doc.TrackRevisions = $true; Replace $doc.OMaths.Item(1).Range '$c$'; Out "revisions: $((@($doc.Revisions) | ForEach-Object { "$($_.Type)[$(Format-StoryText $_.Range.Text)]" }) -join ' ')"; $doc.TrackRevisions = $false; Undo1 }
    P15 = { $doc.Content.Text = 'see p  q'; Make $doc.Range(6, 6) '$a+b$'; $e = $doc.OMaths.Item(1).Range; $null = $doc.Comments.Add($doc.Range($e.Start, $e.End), 'c'); Replace $doc.OMaths.Item(1).Range '$c$' }
    P16 = { $doc.Content.Text = 'see p  q'; Make $doc.Range(6, 6) '$a+b$'; $null = $doc.Comments.Add($doc.Range(0, 3), 'c'); Replace $doc.OMaths.Item(1).Range '$c$' }
    P17 = {
        Alone '\begin{equation}a\label{eq:a}\end{equation}'
        $doc.Content.InsertAfter("`rp  q"); $p = $doc.Paragraphs.Last.Range.Start + 2; Make $doc.Range($p, $p) '$x$'
        Replace $doc.OMaths.Item(2).Range '\eqref{eq:a}'; Out "fields $((@($doc.Fields) | ForEach-Object { $_.Code.Text }) -join ' | ')"
    }
    P18 = {
        Alone '\[a+b\]'
        Replace $doc.Paragraphs.Item(2).Range '\[c\]'
        $script:HarnessWord.Selection.TypeText('z')
        State 'typed ' $doc.Content
        $path = [string](Join-Path $SaveFolder 'paste-replace-p18.docx')
        Out 'saving'; $doc.SaveAs2($path, 16); Out 'saved'; Close-HarnessDocument $doc; Out 'closed'
        $script:doc = $script:HarnessWord.Documents.Open($path); State 'reopen' $script:doc.Content
        Close-HarnessDocument $script:doc; Remove-Item $path
        $script:doc = $script:HarnessWord.Documents.Add()
    }
    P19 = {
        $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
        $conditions = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0].Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select()
        $null = [CorrectEqnHarness.DialogWatcher]::Take()
        Out "editor insert -> $($insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, 'x  +y', $false, $conditions)))"
        Replace $doc.OMaths.Item(1).Range 'x  +y'
        $read = @($addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethods($flags) | Where-Object { $_.Name -eq 'ReadEquation' -and $_.GetParameters().Count -eq 4 })[0]
        $args4 = [object[]]@($doc.OMaths.Item(1), $conditions, $null, $false)
        $refusal = $read.Invoke($null, $args4)
        Out "editor opens: refusal [$refusal] restored $($args4[3]) text [$($args4[2])]"
        $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
    }
    P20 = {
        # An equation the writer cannot write back: a bare ^ in m:t (no BuildUp).
        $doc.Content.Text = 'p ^ q'
        $null = $doc.OMaths.Add($doc.Range(2, 3))
        $math = [Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML)
        Out "m:t texts: $((@($math.Descendants($m + 't')) | ForEach-Object { $_.Value }) -join ',')"
        $conditions = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0].Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
        $read = @($addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethods($flags) | Where-Object { $_.Name -eq 'ReadEquation' -and $_.GetParameters().Count -eq 4 })[0]
        $args4 = [object[]]@($doc.OMaths.Item(1), $conditions, $null, $false)
        Out "editor opens: refusal [$($read.Invoke($null, $args4))]"
        Replace $doc.OMaths.Item(1).Range '$c$'
        Undo1
    }
}

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:doc = $script:HarnessWord.Documents.Add(); $doc = $script:doc
        try { & $cases[$name] }
        catch { Out "ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { foreach ($open in @($script:HarnessWord.Documents)) { $open.TrackRevisions = $false; Close-HarnessDocument $open } }
    }
}
finally { Stop-ConversionHarness }
