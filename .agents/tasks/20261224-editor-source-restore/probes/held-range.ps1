<#
Probe for 20261224-editor-source-restore: after the add-in inserts an equation from the editor (InsertFromEditor through
the harness), hold the inserted equation's Range and check, after various edits, whether it still identifies that
equation (Range.IsEqual with the equation the editor would open), whether the equation's OMML is unchanged, and what
the editor's default mode would be. Needs an EnableTestAutomation build; close Word first.
Run: powershell -ExecutionPolicy Bypass -File held-range.ps1 [-Configuration Release] [-Case P1,P2] [-Log path]
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @(),
    [string]$Log = (Join-Path ([IO.Path]::GetTempPath()) 'held-range-progress.log')
)

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')

function Write-Progress-Line([string]$text) {
    $line = "$(Get-Date -Format 'HH:mm:ss') $text"
    Add-Content -Encoding utf8 -LiteralPath $Log -Value $line
}

function Out([string]$text) { Write-Output "  $text" }

function New-Conditions([bool]$covers) { $script:conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty)) }

function Insert-FromEditor([string]$text, [bool]$covers, [bool]$replacing = $false) {
    $null = [CorrectEqnHarness.DialogWatcher]::Take()
    $result = $script:InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $replacing, (New-Conditions $covers)))
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
    Out "insert [$text] covers=$covers replacing=$replacing -> $result $(if ($messages) { 'messages: ' + ($messages -join ' | ') })"
}

# The equation the add-in just inserted: the last equation before the caret in the caret's story, as
# PlaceCaretAfterEquation leaves the caret after it (inline) or in the next paragraph (display).
function Get-InsertedEquation() {
    $caret = $script:HarnessWord.Selection.Range
    $story = $caret.Duplicate
    $null = $story.Expand(6) # wdStory
    $best = $null
    foreach ($math in $story.OMaths) { if ($math.Range.End -le $caret.Start) { $best = $math } }
    return $best
}

function Get-Omml($range) {
    $math = @([Xml.Linq.XElement]::Parse($range.WordOpenXML).Descendants($m + 'oMath'))[0]
    return $math.ToString([Xml.Linq.SaveOptions]::DisableFormatting)
}

# What the editor would open at this equation: CheckEditorTarget on a caret inside it.
function Get-EditorTarget($range) {
    $inside = $range.Duplicate
    $inside.SetRange($range.Start + 1, $range.Start + 1)
    $inside.Select()
    $equation = $null
    $arguments = [object[]]@($script:HarnessWord.Selection.Range, $null)
    $refusal = $script:CheckEditorTarget.Invoke($null, $arguments)
    $equation = $arguments[1]
    return @{ Refusal = $refusal; Equation = $equation }
}

function Describe-Held($held, $heldOmml, [bool]$heldCovers, $target) {
    try { $where = "held $($held.StoryType) $($held.Start)-$($held.End) [$(Format-StoryText $held.Text)]" }
    catch { Out "held range unusable: $($_.Exception.Message)"; return }
    Out $where
    if ($null -eq $target) { Out 'no target'; return }
    $t = Get-EditorTarget $target
    if ($t.Refusal) { Out "editor refuses: $($t.Refusal)"; return }
    $equationRange = $t.Equation.Range
    $equal = $held.IsEqual($equationRange)
    $omml = Get-Omml $equationRange
    $covers = $script:CoversWholeParagraphs.Invoke($null, [object[]]@($script:HarnessWord.Selection.Range))
    $coversEq = $script:CoversWholeParagraphs.Invoke($null, [object[]]@($equationRange))
    Out "target $($equationRange.StoryType) $($equationRange.Start)-$($equationRange.End) IsEqual=$equal OMML same=$($omml -ceq $heldOmml) covers(caret)=$covers covers(equation)=$coversEq (at insertion $heldCovers)"
    if ($omml -cne $heldOmml) { Out "  OMML now:  $omml"; Out "  OMML held: $heldOmml" }
}

function Hold([bool]$covers) {
    $equation = Get-InsertedEquation
    if ($null -eq $equation) { throw 'No inserted equation found.' }
    $script:held = $equation.Range
    $script:heldOmml = Get-Omml $script:held
    $script:heldCovers = $covers
    Out "inserted equation $($script:held.StoryType) $($script:held.Start)-$($script:held.End) type $($equation.Type)"
}

function Check($target, [string]$label) {
    Out "-- $label"
    Describe-Held $script:held $script:heldOmml $script:heldCovers $target
}

function Main-Equation([int]$index = 1) { return $doc.OMaths.Item($index).Range }

$cases = [ordered]@{
    # Inline in the main text, then edits before, after and inside it.
    P1 = {
        $doc.Content.Text = 'ab cd'
        $doc.Range(2, 2).Select()
        Insert-FromEditor 'x_i' $false
        Hold $false
        Check (Main-Equation) 'right after insertion'
        $doc.Range(0, 0).InsertBefore('zz')
        Check (Main-Equation) 'typed zz before (InsertBefore at 0)'
        $doc.Range(0, 0).Select(); $script:HarnessWord.Selection.TypeText('qq')
        Check (Main-Equation) 'typed qq at 0 through Selection'
        $doc.Range(0, 2).Delete()
        Check (Main-Equation) 'deleted 2 characters before'
        $end = (Main-Equation).End
        $doc.Range($end, $end).Select(); $script:HarnessWord.Selection.TypeText('yy')
        Check (Main-Equation) 'typed yy right after the equation'
        $r = Main-Equation
        $doc.Range($r.Start + 1, $r.Start + 1).Select(); $script:HarnessWord.Selection.TypeText('k')
        Check (Main-Equation) 'typed k inside the equation'
    }
    # Undo and redo of the insertion; undo count after the OMML read.
    P2 = {
        $doc.Content.Text = 'ab cd'
        $doc.Range(2, 2).Select()
        Insert-FromEditor 'x_i' $false
        Hold $false
        Check (Main-Equation) 'right after insertion (OMML read after the record)'
        $null = $doc.Undo(1)
        Out "after one Undo: text [$(Format-StoryText $doc.Content.Text)], equations $($doc.OMaths.Count)"
        try { Out "held after undo: $($script:held.Start)-$($script:held.End) [$(Format-StoryText $script:held.Text)]" } catch { Out "held after undo unusable: $($_.Exception.Message)" }
        $null = $doc.Redo(1)
        Out "after Redo: text [$(Format-StoryText $doc.Content.Text)], equations $($doc.OMaths.Count)"
        if ($doc.OMaths.Count) { Check (Main-Equation) 'after undo and redo' }
    }
    # Cut and paste the equation elsewhere; paste it back at the same place.
    P3 = {
        $doc.Content.Text = 'ab cd'
        $doc.Range(2, 2).Select()
        Insert-FromEditor 'x_i' $false
        Hold $false
        $r = Main-Equation
        $r.Select(); $script:HarnessWord.Selection.Cut()
        Out "after cut: text [$(Format-StoryText $doc.Content.Text)]"
        try { Out "held after cut: $($script:held.Start)-$($script:held.End) [$(Format-StoryText $script:held.Text)]" } catch { Out "held unusable: $($_.Exception.Message)" }
        $end = $doc.Content.End - 1
        $doc.Range($end, $end).Select(); $script:HarnessWord.Selection.Paste()
        Check (Main-Equation) 'pasted at the end'
        $null = $doc.Undo(1)
        $start = $script:held.Start
        $doc.Range($start, $start).Select(); $script:HarnessWord.Selection.Paste()
        Check (Main-Equation) 'pasted back at the held position'
    }
    # Same text and position in two text boxes; in two footnotes; main text vs header.
    P4 = {
        $doc.Content.Text = 'anchor'
        $a = $doc.Shapes.AddTextbox(1, 100, 100, 150, 40, $doc.Paragraphs.Item(1).Range)
        $b = $doc.Shapes.AddTextbox(1, 300, 100, 150, 40, $doc.Paragraphs.Item(1).Range)
        $a.TextFrame.TextRange.Text = 'ab cd'
        $b.TextFrame.TextRange.Text = 'ab cd'
        $ra = $a.TextFrame.TextRange
        $doc.Range(0, 0).Select()
        $script:HarnessWord.Selection.SetRange($ra.Start + 2, $ra.Start + 2)
        $inA = $ra.Duplicate; $inA.SetRange($ra.Start + 2, $ra.Start + 2); $inA.Select()
        Insert-FromEditor 'x_i' $false
        Hold $false
        $rb = $b.TextFrame.TextRange
        $inB = $rb.Duplicate; $inB.SetRange($rb.Start + 2, $rb.Start + 2); $inB.Select()
        Insert-FromEditor 'x_i' $false
        Out "text box A equation: $($a.TextFrame.TextRange.OMaths.Item(1).Range.Start)-$($a.TextFrame.TextRange.OMaths.Item(1).Range.End); B: $($b.TextFrame.TextRange.OMaths.Item(1).Range.Start)-$($b.TextFrame.TextRange.OMaths.Item(1).Range.End)"
        Check $a.TextFrame.TextRange.OMaths.Item(1).Range 'text box A (the inserted one)'
        Check $b.TextFrame.TextRange.OMaths.Item(1).Range 'text box B (same text, same offsets)'
    }
    P5 = {
        $doc.Content.Text = 'one two'
        $f1 = $doc.Footnotes.Add($doc.Range(3, 3)); $f1.Range.Text = 'ab cd'
        $f2 = $doc.Footnotes.Add($doc.Range($doc.Content.End - 1, $doc.Content.End - 1)); $f2.Range.Text = 'ab cd'
        $r1 = $doc.Footnotes.Item(1).Range
        $in1 = $r1.Duplicate; $in1.SetRange($r1.Start + 2, $r1.Start + 2); $in1.Select()
        Insert-FromEditor 'x_i' $false
        Hold $false
        $r2 = $doc.Footnotes.Item(2).Range
        $in2 = $r2.Duplicate; $in2.SetRange($r2.Start + 2, $r2.Start + 2); $in2.Select()
        Insert-FromEditor 'x_i' $false
        Check $doc.Footnotes.Item(1).Range.OMaths.Item(1).Range 'footnote 1 (the inserted one)'
        Check $doc.Footnotes.Item(2).Range.OMaths.Item(1).Range 'footnote 2 (same text)'
    }
    P6 = {
        $doc.Content.Text = 'ab cd'
        $header = $doc.Sections.Item(1).Headers.Item(1).Range
        $header.Text = 'ab cd'
        $header = $doc.Sections.Item(1).Headers.Item(1).Range
        $in = $header.Duplicate; $in.SetRange($header.Start + 2, $header.Start + 2); $in.Select()
        Insert-FromEditor 'x_i' $false
        Hold $false
        $doc.Range(2, 2).Select()
        Insert-FromEditor 'x_i' $false
        Check $doc.Sections.Item(1).Headers.Item(1).Range.OMaths.Item(1).Range 'header (the inserted one)'
        Check (Main-Equation) 'main text (same text, same offsets)'
    }
    # Default mode: inline equation whose paragraph becomes only the equation.
    P7 = {
        $doc.Content.Text = 'ab cd'
        $doc.Range(2, 2).Select()
        Insert-FromEditor 'x' $false
        Hold $false
        Check (Main-Equation) 'inline in text'
        $r = Main-Equation
        $doc.Range($r.End, $doc.Content.End - 1).Delete()
        $r = Main-Equation
        $doc.Range(0, $r.Start).Delete()
        Out "text now [$(Format-StoryText $doc.Content.Text)]"
        Check (Main-Equation) 'surrounding text deleted'
    }
    # Display, unnumbered and numbered; renumbering by a later numbered equation above.
    P8 = {
        $doc.Content.Text = "before`r`rafter"
        $doc.Paragraphs.Item(2).Range.Select(); $doc.Range($doc.Paragraphs.Item(2).Range.Start, $doc.Paragraphs.Item(2).Range.Start).Select()
        Insert-FromEditor 'x_i' $true
        Hold $true
        Check (Get-InsertedEquationAny) 'display, unnumbered'
        $doc.Range(0, 0).InsertBefore("new`r")
        Check (Get-InsertedEquationAny) 'paragraph inserted before'
    }
    P9 = {
        $doc.Content.Text = "before`r`rafter"
        $doc.Range($doc.Paragraphs.Item(2).Range.Start, $doc.Paragraphs.Item(2).Range.Start).Select()
        Insert-FromEditor '\begin{equation}x\label{eq:b}\end{equation}' $true
        Hold $true
        Out "held text [$(Format-StoryText $script:held.Text)], fields in held $($script:held.Fields.Count)"
        Check (Get-InsertedEquationAny) 'numbered'
        $doc.Range(0, 0).Select()
        $doc.Range(0, 0).InsertParagraphBefore()
        $doc.Range(0, 0).Select()
        Insert-FromEditor '\begin{equation}a\label{eq:a}\end{equation}' $true
        Out "text now [$(Format-StoryText $doc.Content.Text)]"
        Check $doc.OMaths.Item(2).Range 'after a numbered equation was inserted above (renumbered)'
    }
    # Replacing an equation from the editor: the new equation is held.
    P10 = {
        $doc.Content.Text = 'ab cd'
        $doc.Range(2, 2).Select()
        Insert-FromEditor 'x_i' $false
        (Main-Equation).Select()
        Insert-FromEditor 'y_{j}' $false $true
        Hold $false
        Check (Main-Equation) 'after replacing'
    }
    # Another document with the same text and offsets; the held document closed.
    P11 = {
        $doc.Content.Text = 'ab cd'
        $doc.Range(2, 2).Select()
        Insert-FromEditor 'x_i' $false
        Hold $false
        $other = $script:HarnessWord.Documents.Add()
        $other.Content.Text = 'ab cd'
        $other.Range(2, 2).Select()
        Insert-FromEditor 'x_i' $false
        Check $other.OMaths.Item(1).Range 'other document, same text and offsets'
        $other.Close([ref]0)
        $doc.Activate()
        $saved = $doc.Saved
        $doc.Close([ref]0)
        try { Out "held after its document closed: $($script:held.Start)" } catch { Out "held after close throws: $($_.Exception.GetType().Name) $($_.Exception.Message)" }
        try { Out "IsEqual after close: $($script:held.IsEqual($script:HarnessWord.Documents.Add().Content))" } catch { Out "IsEqual after close throws: $($_.Exception.Message)" }
        $script:docClosed = $true
    }
    # OMML stability: typing elsewhere, saving.
    P12 = {
        $doc.Content.Text = "ab cd`rnext"
        $doc.Range(2, 2).Select()
        Insert-FromEditor 'x_i^2+\frac12' $false
        Hold $false
        $end = $doc.Content.End - 1
        $doc.Range($end, $end).Select(); $script:HarnessWord.Selection.TypeText(' more')
        Check (Main-Equation) 'typed in another paragraph'
        $path = Join-Path ([IO.Path]::GetTempPath()) ('held-range-' + [guid]::NewGuid().ToString('N') + '.docx')
        $doc.SaveAs2([string]$path, 16)
        Check (Main-Equation) 'after SaveAs2 (document stays open)'
        $script:savedPath = $path
    }
}

function Get-InsertedEquationAny() { return $doc.OMaths.Item(1).Range }

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $CoversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $CheckEditorTarget = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CheckEditorTarget', $flags)
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    foreach ($name in $Case) {
        Write-Output "== $name"
        $started = Get-Date
        $script:docClosed = $false
        $script:savedPath = $null
        $doc = $script:HarnessWord.Documents.Add()
        try { & $cases[$name] }
        catch { Write-Output "  ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally {
            foreach ($open in @($script:HarnessWord.Documents)) { Close-HarnessDocument $open }
            if ($script:savedPath -and (Test-Path -LiteralPath $script:savedPath)) { Remove-Item -LiteralPath $script:savedPath }
        }
        Write-Progress-Line "$name done in $([int]((Get-Date) - $started).TotalSeconds) s"
    }
}
finally { Stop-ConversionHarness }
