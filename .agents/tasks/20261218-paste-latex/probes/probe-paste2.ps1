# Probe 2: paste at a caret (prototype with the real InsertionState) compared with converting the same LaTeX
# typed in place and selected (the existing path). Hidden Word; Word must be closed.
param([string]$Log = (Join-Path $env:TEMP 'probe-paste2.log'), [string[]]$Only = @())
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\ConversionHarness.ps1')
Start-ConversionHarness -Configuration Release
$word = $script:HarnessWord
$addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' }
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$stateType = $addin.GetType('CorrectEqn.InsertionState')
$covers = $addin.GetType('CorrectEqn.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
$finalParagraphs = $addin.GetType('CorrectEqn.TrackedText').GetMethod('FinalParagraphs', $flags)
$update = $addin.GetType('CorrectEqn.EquationFields').GetMethod('UpdateEquationNumbers', $flags)
$app = $word.psobject.BaseObject
Remove-Item $Log -ErrorAction SilentlyContinue
function Write-Log($line) { $s = "$(Get-Date -Format HH:mm:ss.fff) $line"; Add-Content -Path $Log -Value $s -Encoding UTF8; Write-Output $s }

function Story($doc, [int]$type) { Format-StoryText $doc.StoryRanges.Item($type).Text }
function Maths($doc, [int]$type) { (@($doc.StoryRanges.Item($type).OMaths | ForEach-Object { "t$($_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ' ') }
function Revs($doc) { (@($doc.Revisions | ForEach-Object { "$($_.Type):'$(Format-StoryText $_.Range.Text)'" }) -join ',') }
function State($doc, [int]$type) {
    $s = $word.Selection
    "text='$(Story $doc $type)' maths=[$(Maths $doc $type)] paras=$($doc.StoryRanges.Item($type).Paragraphs.Count) caret=$($s.Start)-$($s.End)/story$($s.StoryType) revs=[$(Revs $doc)]"
}
function Edit-After($doc, [int]$type) {
    $s = $word.Selection; $r = @()
    $s.TypeText('Z'); $r += "Z:'$(Story $doc $type)'"
    foreach ($i in 1..3) { $word.Selection.TypeBackspace(); $r += "BS$($i):'$(Story $doc $type)'@$($word.Selection.Start)-$($word.Selection.End)" }
    return ($r -join ' ')
}

# The paste prototype: a caret in a whitespace-only paragraph is widened to the paragraph's content (Expand option).
function Invoke-Paste($caret, [string]$latex, [bool]$widen) {
    $caret.Select()
    $range = $word.Selection.Range.Duplicate
    $whole = [bool]$covers.Invoke($null, @($range.psobject.BaseObject))
    $latexInput = [CorrectEqn.Core.LatexInputReader]::Read($latex.Replace("`r`n", "`n"), $whole)
    if ($whole -and $widen -and $range.Start -eq $range.End) {
        $p = $finalParagraphs.Invoke($null, @($range.psobject.BaseObject)); $range.SetRange($p.Start, $p.End - 1)
    }
    $paragraph = [CorrectEqn.Core.OmmlConverter]::Convert($latexInput)
    $display = $latexInput.Mode -eq [CorrectEqn.Core.MathMode]::Display
    $package = [CorrectEqn.Core.FlatOpcPackage]::Create($paragraph, $range.Paragraphs.Item(1).Range.WordOpenXML)
    $state = [Activator]::CreateInstance($stateType, $flags, $null, @($range.psobject.BaseObject), $null)
    try {
        $stateType.GetMethod('Insert', $flags).Invoke($state, @($app, $range.psobject.BaseObject, $package, $display))
        $update.Invoke($null, @($stateType.GetProperty('Document', $flags).GetValue($state), $paragraph))
        $stateType.GetMethod('PlaceCaretAfterEquation', $flags).Invoke($state, @($app, $display))
    } finally { $stateType.GetMethod('EndRecord', $flags).Invoke($state, @($app)) }
    return "whole=$whole mode=$($latexInput.Mode)"
}

# A case: Setup builds the document and returns @{ Caret = <collapsed range>; Type = <story type> }.
# Compare builds the same document with the LaTeX typed in place and returns the range to select and convert.
function Run-Case($name, $setup, $latex, $compare, [bool]$track = $false, [bool]$widen = $true) {
    if ($Only -and $name -notin $Only) { return }
    $t0 = Get-Date
    try {
        $doc = $word.Documents.Add(); $c = & $setup $doc; $type = $c.Type
        $before = Story $doc $type
        $doc.TrackRevisions = $track
        $info = Invoke-Paste $c.Caret $latex $widen
        Write-Log "$name PASTE $info | before='$before' | $(State $doc $type)"
        $doc.Undo(1) | Out-Null
        $undone = Story $doc $type
        Write-Log "$name UNDO equal=$($undone -eq $before) text='$undone' revs=[$(Revs $doc)]"
        $doc.Redo(1) | Out-Null
        Write-Log "$name REDO $(State $doc $type)"
        $path = "$env:TEMP\probe2-$name.docx"
        $doc.SaveAs2([ref]$path, [ref]16); $doc.Close([ref]0)
        $doc = $word.Documents.Open($path)
        Write-Log "$name REOPEN text='$(Story $doc $type)' maths=[$(Maths $doc $type)] paras=$($doc.StoryRanges.Item($type).Paragraphs.Count)"
        $doc.Close([ref]0)
        # Editing right after the paste, compared with the same editing after the existing conversion.
        $doc = $word.Documents.Add(); $c = & $setup $doc; $doc.TrackRevisions = $track
        Invoke-Paste $c.Caret $latex $widen | Out-Null
        $pasteEdit = Edit-After $doc $type; $doc.Close([ref]0)
        if ($compare) {
            $doc = $word.Documents.Add(); $target = & $compare $doc
            $messages = Invoke-Conversion $target
            Write-Log "$name CONVERT messages=[$($messages -join ';')] | $(State $doc $type)"
            $convertEdit = Edit-After $doc $type; $doc.Close([ref]0)
            Write-Log "$name EDIT same=$($pasteEdit -eq $convertEdit) paste: $pasteEdit"
            if ($pasteEdit -ne $convertEdit) { Write-Log "$name EDIT convert: $convertEdit" }
        } else { Write-Log "$name EDIT paste: $pasteEdit" }
    } catch {
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        Write-Log "$name ERROR $($e.GetType().Name): $($e.Message)"
        foreach ($d in @($word.Documents)) { try { $d.Close([ref]0) } catch {} }
    }
    Write-Log "$name duration $([int]((Get-Date) - $t0).TotalMilliseconds) ms"
}

$main = 1; $foot = 2; $header = 7

try {
    Run-Case 'InlineMiddle' { param($d) $d.Content.Text = 'ab cd'; @{ Caret = $d.Range(3, 3); Type = 1 } } '$x^2$' { param($d) $d.Content.Text = 'ab $x^2$cd'; $d.Range(3, 8) }
    Run-Case 'InlineEnd' { param($d) $d.Content.Text = "ab`rnext"; @{ Caret = $d.Range(2, 2); Type = 1 } } '$y$' { param($d) $d.Content.Text = "ab`$y`$`rnext"; $d.Range(2, 5) }
    Run-Case 'InlineStart' { param($d) $d.Content.Text = 'cd'; @{ Caret = $d.Range(0, 0); Type = 1 } } '$y$' { param($d) $d.Content.Text = '$y$cd'; $d.Range(0, 3) }
    Run-Case 'DisplayMiddle' { param($d) $d.Content.Text = "p1`r`rp3"; @{ Caret = $d.Range(3, 3); Type = 1 } } '$$a+b$$' { param($d) $d.Content.Text = "p1`r`$`$a+b`$`$`rp3"; $d.Range(3, 10) }
    Run-Case 'DisplayLast' { param($d) $d.Content.Text = "p1`r"; @{ Caret = $d.Range(3, 3); Type = 1 } } '$$a$$' { param($d) $d.Content.Text = "p1`r`$`$a`$`$"; $d.Range(3, 8) }
    Run-Case 'DisplayOnlyParagraph' { param($d) @{ Caret = $d.Range(0, 0); Type = 1 } } '\frac{a}{b}' { param($d) $d.Content.Text = '\frac{a}{b}'; $d.Range(0, 11) }
    Run-Case 'DisplayWhitespace' { param($d) $d.Content.Text = "p1`r  `rp3"; @{ Caret = $d.Range(4, 4); Type = 1 } } '\frac{a}{b}' { param($d) $d.Content.Text = "p1`r  \frac{a}{b}  `rp3"; $d.Range(3, 18) }
    Run-Case 'DisplayNumbered' { param($d) $d.Content.Text = "p1`r`rp3"; @{ Caret = $d.Range(3, 3); Type = 1 } } "\begin{equation}`r`na=1\label{eq:a}`r`n\end{equation}" { param($d) $d.Content.Text = "p1`r\begin{equation} a=1\label{eq:a} \end{equation}`rp3"; $d.Range(3, 47) }
    Run-Case 'CellDisplay' { param($d) $t = $d.Tables.Add($d.Range(0, 0), 1, 2); $r = $t.Cell(1, 1).Range; @{ Caret = $d.Range($r.Start, $r.Start); Type = 1 } } '$$a$$' { param($d) $t = $d.Tables.Add($d.Range(0, 0), 1, 2); $t.Cell(1, 1).Range.Text = '$$a$$'; $r = $t.Cell(1, 1).Range; $d.Range($r.Start, $r.End - 1) }
    Run-Case 'CellInline' { param($d) $t = $d.Tables.Add($d.Range(0, 0), 1, 2); $t.Cell(1, 1).Range.Text = 'ab'; $r = $t.Cell(1, 1).Range; @{ Caret = $d.Range($r.Start + 2, $r.Start + 2); Type = 1 } } '$y$' { param($d) $t = $d.Tables.Add($d.Range(0, 0), 1, 2); $t.Cell(1, 1).Range.Text = 'ab$y$'; $r = $t.Cell(1, 1).Range; $d.Range($r.Start + 2, $r.Start + 5) }
    Run-Case 'TrackInline' { param($d) $d.Content.Text = 'ab cd'; @{ Caret = $d.Range(3, 3); Type = 1 } } '$x^2$' $null $true
    Run-Case 'TrackDisplayMiddle' { param($d) $d.Content.Text = "p1`r`rp3"; @{ Caret = $d.Range(3, 3); Type = 1 } } '$$a$$' $null $true
    Run-Case 'TrackDisplayWhitespace' { param($d) $d.Content.Text = "p1`r  `rp3"; @{ Caret = $d.Range(4, 4); Type = 1 } } '$$a$$' $null $true
    Run-Case 'TrackDisplayLast' { param($d) $d.Content.Text = "p1`r"; @{ Caret = $d.Range(3, 3); Type = 1 } } '$$a$$' $null $true
    Run-Case 'FootnoteInlineEnd' { param($d) $d.Content.Text = 'body'; $f = $d.Footnotes.Add($d.Range(4, 4)); $f.Range.Text = 'note'; $r = $f.Range.Duplicate; $r.SetRange($r.End, $r.End); @{ Caret = $r; Type = 2 } } '$y$' $null
    Run-Case 'FootnoteDisplayLast' { param($d) $d.Content.Text = 'body'; $f = $d.Footnotes.Add($d.Range(4, 4)); $f.Range.Text = "note`r"; $r = $f.Range.Paragraphs.Last.Range.Duplicate; $r.SetRange($r.Start, $r.Start); @{ Caret = $r; Type = 2 } } '$$y$$' $null
    Run-Case 'HeaderInline' { param($d) $d.Content.Text = 'body'; $h = $d.Sections.Item(1).Headers.Item(1).Range; $h.Text = 'hd'; $r = $h.Duplicate; $r.SetRange($r.Start + 1, $r.Start + 1); @{ Caret = $r; Type = 7 } } '$y$' $null
    # Right after and right before an equation converted earlier.
    Run-Case 'AfterEquation' { param($d) $d.Content.Text = 'see $x$ end'; Invoke-Conversion $d.Range(4, 7) | Out-Null; $m = $d.OMaths.Item(1).Range; @{ Caret = $d.Range($m.End, $m.End); Type = 1 } } '$y$' $null
    Run-Case 'BeforeEquation' { param($d) $d.Content.Text = 'see $x$ end'; Invoke-Conversion $d.Range(4, 7) | Out-Null; $m = $d.OMaths.Item(1).Range; @{ Caret = $d.Range($m.Start, $m.Start); Type = 1 } } '$y$' $null
    Run-Case 'AfterConversionCaret' { param($d) $d.Content.Text = 'see $x$ end'; Invoke-Conversion $d.Range(4, 7) | Out-Null; @{ Caret = $word.Selection.Range.Duplicate; Type = 1 } } '$y$' $null
} finally { Stop-ConversionHarness }
