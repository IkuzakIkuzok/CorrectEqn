# Probe: insert converted LaTeX at a collapsed caret with the add-in's real InsertionState (hidden Word).
param([string]$Log = (Join-Path $env:TEMP 'probe-paste.log'))
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\ConversionHarness.ps1')
Start-ConversionHarness -Configuration Release
$word = $script:HarnessWord
$addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' }
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$stateType = $addin.GetType('CorrectEqn.InsertionState')
$target = $addin.GetType('CorrectEqn.ConversionTarget')
$fields = $addin.GetType('CorrectEqn.EquationFields')
$covers = $target.GetMethod('CoversWholeParagraphs', $flags)
$update = $fields.GetMethod('UpdateEquationNumbers', $flags)
$app = $word.psobject.BaseObject
Remove-Item $Log -ErrorAction SilentlyContinue
function Write-Log($line) { $s = "$(Get-Date -Format HH:mm:ss.fff) $line"; Add-Content -Path $Log -Value $s -Encoding UTF8; Write-Output $s }

function Get-Story($doc) { Format-StoryText $doc.Content.Text }
function Describe-Maths($range) {
    $parts = @()
    foreach ($m in $range.OMaths) { $parts += "[type=$($m.Type) $($m.Range.Start)-$($m.Range.End) '$(Format-StoryText $m.Range.Text)']" }
    return ($parts -join ' ')
}

# Inserts $latex at $caret (a collapsed range) as the paste would.
function Invoke-Paste($caret, [string]$latex) {
    $caret.Select()
    $range = $word.Selection.Range.Duplicate
    $whole = [bool]$covers.Invoke($null, @($range.psobject.BaseObject))
    $latexInput = [CorrectEqn.Core.LatexInputReader]::Read($latex, $whole)
    $paragraph = [CorrectEqn.Core.OmmlConverter]::Convert($latexInput)
    $display = $null -ne $paragraph.Element([System.Xml.Linq.XName]::Get('oMathPara', 'http://schemas.openxmlformats.org/officeDocument/2006/math'))
    $package = [CorrectEqn.Core.FlatOpcPackage]::Create($paragraph, $range.Paragraphs.Item(1).Range.WordOpenXML)
    $state = [Activator]::CreateInstance($stateType, $flags, $null, @($range.psobject.BaseObject), $null)
    try {
        $stateType.GetMethod('Insert', $flags).Invoke($state, @($app, $range.psobject.BaseObject, $package, $display))
        $update.Invoke($null, @($stateType.GetProperty('Document', $flags).GetValue($state), $paragraph))
        $stateType.GetMethod('PlaceCaretAfterEquation', $flags).Invoke($state, @($app, $display))
    } finally { $stateType.GetMethod('EndRecord', $flags).Invoke($state, @($app)) }
    return "whole=$whole mode=$($latexInput.Mode)"
}

function Run-Case([string]$name, [scriptblock]$setup, [string]$latex, [bool]$track = $false, [bool]$roundTrip = $false) {
    $t0 = Get-Date
    try {
        $doc = $word.Documents.Add()
        $caret = & $setup $doc
        $before = Get-Story $doc
        $doc.TrackRevisions = $track
        $info = Invoke-Paste $caret $latex
        $after = Get-Story $doc
        $sel = $word.Selection
        $paras = $doc.Paragraphs.Count
        $revs = @($doc.Revisions | ForEach-Object { "$($_.Type)" }) -join ','
        $maths = Describe-Maths $doc.Content
        $caretInfo = "caret=$($sel.Start)-$($sel.End) story=$($sel.StoryType) inMath=$($sel.OMaths.Count)"
        # Editing afterwards: type, then Backspace twice.
        $sel.TypeText('Z'); $typed = Get-Story $doc; $mathsTyped = Describe-Maths $doc.Content
        $sel.TypeBackspace(); $bs1 = Get-Story $doc
        $sel.TypeBackspace(); $bs2 = Get-Story $doc; $bs2sel = "$($word.Selection.Start)-$($word.Selection.End)"
        $sel.TypeBackspace(); $bs3 = Get-Story $doc; $bs3maths = $doc.Content.OMaths.Count
        Write-Log "$name | latex=$latex | $info | before='$before' | after='$after' | paragraphs=$paras | revisions=$revs | maths=$maths | $caretInfo"
        Write-Log "$name | typed='$typed' maths=$mathsTyped | bs1='$bs1' | bs2='$bs2' sel=$bs2sel | bs3='$bs3' maths=$bs3maths"
        # Undo the edits (3 backspaces + typing) then the paste record; compare with the original.
        $doc.Undo(4) | Out-Null; $restoredMaths = $doc.Content.OMaths.Count
        $doc.Undo(1) | Out-Null
        Write-Log "$name | before-undo-paste maths=$restoredMaths | after one undo='$(Get-Story $doc)' equal=$((Get-Story $doc) -eq $before)"
        if ($roundTrip) {
            $doc.Redo(1) | Out-Null
            $path = "$env:TEMP\probe-$name.docx"
            $doc.SaveAs2([ref]$path, [ref]16)
            $doc.Close([ref]0)
            $doc = $word.Documents.Open($path)
            Write-Log "$name | reopened='$(Get-Story $doc)' maths=$(Describe-Maths $doc.Content) paragraphs=$($doc.Paragraphs.Count)"
        }
        $doc.Close([ref]0)
    } catch {
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        Write-Log "$name | ERROR $($e.GetType().Name): $($e.Message)"
        try { $doc.Close([ref]0) } catch {}
    }
    Write-Log "$name | duration $([int]((Get-Date) - $t0).TotalMilliseconds) ms"
}

function At($doc, [int]$pos) { $doc.Range($pos, $pos) }

try {
    Run-Case 'InlineMiddle' { param($d) $d.Content.Text = "ab cd"; At $d 3 } '$x^2$' $false $true
    Run-Case 'InlineUndelimited' { param($d) $d.Content.Text = "ab cd"; At $d 3 } 'x^2'
    Run-Case 'InlineEndOfParagraph' { param($d) $d.Content.Text = "ab`rnext"; At $d 2 } '$y$'
    Run-Case 'InlineStart' { param($d) $d.Content.Text = "cd"; At $d 0 } '$y$'
    Run-Case 'DisplayEmptyMiddle' { param($d) $d.Content.Text = "p1`r`rp3"; At $d 3 } '$$a+b$$' $false $true
    Run-Case 'DisplayUndelimitedEmpty' { param($d) $d.Content.Text = "p1`r`rp3"; At $d 3 } '\frac{a}{b}'
    Run-Case 'DisplayWhitespaceOnly' { param($d) $d.Content.Text = "p1`r  `rp3"; At $d 4 } '\frac{a}{b}'
    Run-Case 'DisplayEmptyLast' { param($d) $d.Content.Text = "p1`r"; At $d 3 } '$$a$$'
    Run-Case 'DisplayNumbered' { param($d) $d.Content.Text = "p1`r`rp3"; At $d 3 } "\begin{equation}`r`na=1`r`n\end{equation}" $false $true
    Run-Case 'DisplayMiddleRefused' { param($d) $d.Content.Text = "ab cd"; At $d 3 } '$$a$$'
    Run-Case 'TableCellDisplay' { param($d) $d.Content.Text = "x"; $t = $d.Tables.Add($d.Paragraphs.Item(1).Range, 1, 2); $t.Cell(1,1).Range }  '$$a$$'
    Run-Case 'TrackInline' { param($d) $d.Content.Text = "ab cd"; At $d 3 } '$x^2$' $true
    Run-Case 'TrackDisplay' { param($d) $d.Content.Text = "p1`r`rp3"; At $d 3 } '$$a$$' $true
    Run-Case 'FootnoteInline' { param($d) $d.Content.Text = "body"; $f = $d.Footnotes.Add($d.Range(4,4)); $f.Range.Text = "note"; $r = $f.Range.Duplicate; $r.SetRange($r.End, $r.End); $r } '$y$'
    Run-Case 'FootnoteDisplayEmpty' { param($d) $d.Content.Text = "body"; $f = $d.Footnotes.Add($d.Range(4,4)); $f.Range.Text = ""; $r = $f.Range.Duplicate; $r.SetRange($r.Start, $r.Start); $r } '$$y$$'
    Run-Case 'HeaderInline' { param($d) $d.Content.Text = "body"; $h = $d.Sections.Item(1).Headers.Item(1).Range; $h.Text = "hd"; $r = $h.Duplicate; $r.SetRange($r.Start + 1, $r.Start + 1); $r } '$y$'

    # Detection probes for refusals: a caret inside an equation or a field.
    $d = $word.Documents.Add(); $d.Content.Text = 'see $x+y$ end'
    Invoke-Conversion $d.Range(4, 9) | Out-Null
    $m = $d.OMaths.Item(1).Range
    foreach ($p in @($m.Start, ($m.Start + 1), ($m.End - 1), $m.End)) { $r = $d.Range($p, $p); $r.Select(); Write-Log "InsideMath pos=$p math=$($m.Start)-$($m.End) range.OMaths=$($r.OMaths.Count) selection.OMaths=$($word.Selection.OMaths.Count) paragraphOMaths=$($r.Paragraphs.Item(1).Range.OMaths.Count)" }
    $d.Close([ref]0)
    $d = $word.Documents.Add(); $d.Content.Text = 'a b'; $f = $d.Fields.Add($d.Range(1,1), -1, 'QUOTE "xyz"', $false)
    $c = $f.Code; $res = $f.Result
    foreach ($p in @(($res.Start), ($res.Start + 1), ($res.End))) { $r = $d.Range($p, $p); Write-Log "InsideField pos=$p code=$($c.Start)-$($c.End) result=$($res.Start)-$($res.End) range.Fields=$($r.Fields.Count) text='$(Format-StoryText $d.Content.Text)'" }
    $d.Close([ref]0)
} finally { Stop-ConversionHarness }
