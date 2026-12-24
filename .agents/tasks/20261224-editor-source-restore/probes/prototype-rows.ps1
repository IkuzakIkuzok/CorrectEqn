<#
Runs rows E1-E20 of spec 20261224-editor-source-restore against the prototype (prototype.diff) in a hidden Word,
and the preconditions behind them (Paste LaTeX gives the same m:oMath as the editor; the E17 message). Prints what each
step observed. Needs an EnableTestAutomation build of the prototype; close Word first.
Run: powershell -ExecutionPolicy Bypass -File prototype-rows.ps1 [-Case E1,E6] [-Log path]
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @(),
    [string]$Log = (Join-Path ([IO.Path]::GetTempPath()) 'prototype-rows-progress.log')
)

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$S = "x_i  +`n  \frac12"
$vect = '\newcommand{\vect}[1]{\mathbf{#1}}'

function Out([string]$text) { Write-Output "  $text" }

function New-Conditions([bool]$covers, $macros = [CorrectEqn.Core.Latex.LatexMacros]::Empty) {
    $script:conditionsConstructor.Invoke(@($covers, $macros))
}

function Insert([string]$text, [bool]$covers = $false, [bool]$replacing = $false, $macros = [CorrectEqn.Core.Latex.LatexMacros]::Empty) {
    $null = [CorrectEqnHarness.DialogWatcher]::Take()
    $result = $script:InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $replacing, (New-Conditions $covers $macros)))
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
    Out "insert [$(Format-StoryText ($text -replace "`n", '\n'))] -> $result$(if ($messages) { '; messages: ' + ($messages -join ' | ') } else { '; no message' })"
}

function Paste($range, [string]$text) {
    $messages = @(Invoke-Paste $range $text | Where-Object { $_ })
    Out "paste [$(Format-StoryText ($text -replace "`n", '\n'))] -> $script:HarnessPasteResult$(if ($messages) { '; messages: ' + ($messages -join ' | ') })"
}

function Omml($range) {
    @([Xml.Linq.XElement]::Parse($range.WordOpenXML).Descendants($m + 'oMath'))[0].ToString([Xml.Linq.SaveOptions]::DisableFormatting)
}

# Opens the equation as LatexEditorCommand.Show does: selects it, coverage of the selection, the given macros.
function Open($math, [string]$label, $macros = [CorrectEqn.Core.Latex.LatexMacros]::Empty) {
    $math.Range.Select()
    $covers = $script:CoversWholeParagraphs.Invoke($null, [object[]]@($script:HarnessWord.Selection.Range))
    $conditions = New-Conditions $covers $macros
    $arguments = [object[]]@($math, $conditions, $null, $false)
    $refusal = $script:ReadEquation.Invoke($null, $arguments)
    $text = $arguments[2]; $restored = $arguments[3]
    $verdict = if ($refusal) { "refused: $refusal" }
        elseif ($restored -and $text -ceq $script:lastText) { 'Restored' }
        elseif ($restored) { "restored with other text [$text]" }
        else { "Written back [$(Format-StoryText ($text -replace "`n", '\n'))]" }
    Out "open $label (covers $covers): $verdict"
}

function Held() { Out "held: $($script:IsHolding.GetValue($null))" }

function Caret($story, [int]$offset) { $r = $story.Duplicate; $r.SetRange($story.Start + $offset, $story.Start + $offset); return , $r }

function Same($a, $b, [string]$label) {
    Out "$label same start/end: $($a.Range.Start)-$($a.Range.End) vs $($b.Range.Start)-$($b.Range.End) -> $($a.Range.Start -eq $b.Range.Start -and $a.Range.End -eq $b.Range.End); same m:oMath: $((Omml $a.Range) -ceq (Omml $b.Range))"
}

$cases = [ordered]@{
    E1 = { $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S; Open $doc.OMaths.Item(1) 'equation' }
    E2 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        $doc.Range(0, 0).InsertBefore('zz'); $doc.Range(0, 0).Select(); $script:HarnessWord.Selection.TypeText('qq'); $doc.Range(0, 2).Text = ''
        Out "text [$(Format-StoryText $doc.Content.Text)]"; Open $doc.OMaths.Item(1) 'equation'
    }
    E3 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        $r = $doc.OMaths.Item(1).Range; $doc.Range($r.Start + 1, $r.Start + 1).Select(); $script:HarnessWord.Selection.TypeText('k')
        Open $doc.OMaths.Item(1) 'equation'
    }
    E4 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        $null = $doc.Undo(1); Out "after Undo [$(Format-StoryText $doc.Content.Text)]"; $null = $doc.Redo(1)
        Open $doc.OMaths.Item(1) 'equation'
    }
    E5 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        $doc.OMaths.Item(1).Range.Select(); $script:HarnessWord.Selection.Cut()
        $end = $doc.Content.End - 1; $doc.Range($end, $end).Select(); $script:HarnessWord.Selection.Paste()
        Out "text [$(Format-StoryText $doc.Content.Text)]"; Open $doc.OMaths.Item(1) 'equation'
    }
    E6 = {
        $doc.Content.Text = 'anchor'
        $a = $doc.Shapes.AddTextbox(1, 100, 100, 150, 40, $doc.Paragraphs.Item(1).Range)
        $b = $doc.Shapes.AddTextbox(1, 300, 100, 150, 40, $doc.Paragraphs.Item(1).Range)
        $a.TextFrame.TextRange.Text = 'ab cd'; $b.TextFrame.TextRange.Text = 'ab cd'
        Paste (Caret $b.TextFrame.TextRange 2) $S
        (Caret $a.TextFrame.TextRange 2).Select(); $script:lastText = $S; Insert $S
        $ma = $a.TextFrame.TextRange.OMaths.Item(1); $mb = $b.TextFrame.TextRange.OMaths.Item(1)
        Out "story types $($ma.Range.StoryType) $($mb.Range.StoryType)"; Same $ma $mb 'A/B'
        Open $mb 'B'; Open $ma 'A'
    }
    E7 = {
        $doc.Content.Text = 'one two'
        $f1 = $doc.Footnotes.Add($doc.Range(3, 3)); $f1.Range.Text = 'ab cd'
        $f2 = $doc.Footnotes.Add($doc.Range($doc.Content.End - 1, $doc.Content.End - 1)); $f2.Range.Text = 'ab cd'
        Paste (Caret $doc.Footnotes.Item(2).Range 2) $S
        (Caret $doc.Footnotes.Item(1).Range 2).Select(); $script:lastText = $S; Insert $S
        $m1 = $doc.Footnotes.Item(1).Range.OMaths.Item(1); $m2 = $doc.Footnotes.Item(2).Range.OMaths.Item(1)
        Same $m1 $m2 'footnote 1/2'; Open $m2 'footnote 2'; Open $m1 'footnote 1'
    }
    E8 = {
        $doc.Content.Text = 'ab cd'; $doc.Sections.Item(1).Headers.Item(1).Range.Text = 'ab cd'
        Paste $doc.Range(2, 2) $S
        (Caret $doc.Sections.Item(1).Headers.Item(1).Range 2).Select(); $script:lastText = $S; Insert $S
        $mm = $doc.OMaths.Item(1); $mh = $doc.Sections.Item(1).Headers.Item(1).Range.OMaths.Item(1)
        Same $mm $mh 'main/header'; Open $mm 'main'; Open $mh 'header'
    }
    E9 = {
        $doc.Content.Text = 'ab cd'
        $other = $script:HarnessWord.Documents.Add(); $other.Content.Text = 'ab cd'
        Paste $other.Range(2, 2) $S
        $doc.Activate(); $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        Same $doc.OMaths.Item(1) $other.OMaths.Item(1) 'A/B'
        $other.Activate(); Open $other.OMaths.Item(1) 'B'; $doc.Activate(); Open $doc.OMaths.Item(1) 'A'
    }
    E10 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        Open $doc.OMaths.Item(1) 'with \vect macros' ([CorrectEqn.Core.Latex.LatexMacros]::Parse($vect))
    }
    E11 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = '\vect x  +y'
        Insert '\vect x  +y' $false $false ([CorrectEqn.Core.Latex.LatexMacros]::Parse($vect))
        Open $doc.OMaths.Item(1) 'with equivalent macros' ([CorrectEqn.Core.Latex.LatexMacros]::Parse("% c`n$vect"))
    }
    E12 = {
        $script:FailNextRemember.SetValue($null, $true)
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        Out "equations $($doc.OMaths.Count)"; Held; Open $doc.OMaths.Item(1) 'equation'
        $null = $doc.Undo(1); Out "after one Undo [$(Format-StoryText $doc.Content.Text)]"
    }
    E13 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = 'x'; Insert 'x'
        $r = $doc.OMaths.Item(1).Range; $doc.Range($r.End, $doc.Content.End - 1).Text = ''; $doc.Range(0, $doc.OMaths.Item(1).Range.Start).Text = ''
        Out "text [$(Format-StoryText $doc.Content.Text)]"; Open $doc.OMaths.Item(1) 'equation'
    }
    E14 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = '$x  $'; Insert '$x  $'
        $r = $doc.OMaths.Item(1).Range; $doc.Range($r.End, $doc.Content.End - 1).Text = ''; $doc.Range(0, $doc.OMaths.Item(1).Range.Start).Text = ''
        Out "text [$(Format-StoryText $doc.Content.Text)]"; Open $doc.OMaths.Item(1) 'equation'
    }
    E15 = {
        $doc.Content.Text = "before`r`rafter"
        $p = $doc.Paragraphs.Item(2).Range.Start; $doc.Range($p, $p).Select()
        $script:lastText = '\begin{equation}x \label{eq:b}\end{equation}'; Insert $script:lastText $true
        Open $doc.OMaths.Item(1) 'eq:b'
        $doc.Range(0, 0).InsertParagraphBefore()
        Paste $doc.Range(0, 0) '\begin{equation}a\label{eq:a}\end{equation}'
        Out "text [$(Format-StoryText $doc.Content.Text)]"
        Open $doc.OMaths.Item(2) 'eq:b after renumbering'
    }
    E16 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        Open $doc.OMaths.Item(1) 'equation'
        $doc.OMaths.Item(1).Range.Select(); $script:lastText = 'y_j '; Insert 'y_j ' $false $true
        Open $doc.OMaths.Item(1) 'replacement'
    }
    E17 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        $end = $doc.Content.End - 1; $doc.Range($end, $end).Select(); Insert '\ref{eq:none}'
        Open $doc.OMaths.Item(1) 'equation'
    }
    E18 = {
        $doc.Content.Text = "`rab cd"
        Paste $doc.Range(0, 0) '\begin{equation}a\label{eq:a}\end{equation}'
        $p = $doc.Paragraphs.Last.Range.Start
        $doc.Range($p + 2, $p + 2).Select(); $script:lastText = $S; Insert $S
        $end = $doc.Content.End - 1; $doc.Range($end, $end).Select(); Insert '\eqref{eq:a}'
        Out "text [$(Format-StoryText $doc.Content.Text)]"
        Open $doc.OMaths.Item(2) 'S equation'
    }
    E19 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        $doc.Close([ref]0)
        $script:doc = $script:HarnessWord.Documents.Add(); $doc = $script:doc
        $doc.Content.Text = 'ab cd'; Paste $doc.Range(2, 2) $S
        Open $doc.OMaths.Item(1) 'new document equation'; Held
    }
    E20 = {
        $doc.Content.Text = 'ab cd'; $doc.Range(2, 2).Select(); $script:lastText = $S; Insert $S
        $other = $script:HarnessWord.Documents.Add()
        $script:DocumentClosing.Invoke($null, [object[]]@($other)); Held
        $script:DocumentClosing.Invoke($null, [object[]]@($doc)); Held
    }
}

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $CoversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $ReadEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethods($flags) | Where-Object { $_.Name -eq 'ReadEquation' -and $_.GetParameters().Count -eq 4 }
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $last = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion')
    $Forget = $last.GetMethod('Forget', $flags)
    $DocumentClosing = $last.GetMethod('DocumentClosing', $flags)
    $FailNextRemember = $last.GetProperty('FailNextRemember', $flags)
    $IsHolding = $last.GetProperty('IsHolding', $flags)
    foreach ($name in $Case) {
        Write-Output "== $name"
        $started = Get-Date
        $null = $Forget.Invoke($null, @())
        $script:doc = $script:HarnessWord.Documents.Add(); $doc = $script:doc
        try { & $cases[$name] }
        catch { Write-Output "  ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { foreach ($open in @($script:HarnessWord.Documents)) { Close-HarnessDocument $open } }
        Add-Content -Encoding utf8 -LiteralPath $Log -Value "$(Get-Date -Format 'HH:mm:ss') $name done in $([int]((Get-Date) - $started).TotalSeconds) s"
    }
}
finally { Stop-ConversionHarness }
