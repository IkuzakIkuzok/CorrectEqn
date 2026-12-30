# Probe for issue #80 (task 20261230-page-break-revisions): the add-in's commands on a document whose main text has
# a page break that ends its paragraph (Content.Text "a<CR>x<FF><CR>..."), on a build given with -Bin. Each case runs
# in a PowerShell and a Word of its own; a watchdog kills Word when a step takes longer than its limit. Run with Word
# closed:
#   powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 1500 <this> -Bin <dir> [-Case C1,C2]
param([Parameter(Mandatory = $true)][string]$Bin, [string[]]$Case = @(), [string]$Single = '')
. (Join-Path $PSScriptRoot 'WordProbe.ps1')
Add-Type -TypeDefinition @'
using System; using System.Diagnostics; using System.Threading;
public static class CommandWatchdog {
  static Timer timer; public static bool Fired;
  public static void Arm(int pid, int ms) { Fired = false; timer = new Timer(_ => { try { Process.GetProcessById(pid).Kill(); Fired = true; } catch { } }, null, ms, Timeout.Infinite); }
  public static void Disarm() { if (timer != null) { timer.Dispose(); timer = null; } } }
'@

$work = Join-Path $env:TEMP 'ceq-page-break-commands'
$FF = [string][char]12

function Step([string]$what, [scriptblock]$body, [int]$limit = 20000) {
    if ($script:Killed) { return }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    [CommandWatchdog]::Arm($WordProcess.Id, $limit)
    $result = $null
    try { $result = (& $body) -join ' ' }
    catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; $result = "ERROR $($e.Message)" }
    finally { [CommandWatchdog]::Disarm() }
    if ([CommandWatchdog]::Fired) { $result = "HANG (Word killed after $limit ms)"; $script:Killed = $true }
    "  $($what): $result ($($watch.ElapsedMilliseconds) ms)"
}

# The main text "a<CR>x<FF><CR><last>": Word ends paragraph 2 at the page break.
function New-HangDoc([string]$last) { New-Doc "a`rx$FF`r$last" }
function Last-Start { $Doc.Paragraphs.Item($Doc.Paragraphs.Count).Range.Start }
function Invoke-Check([string]$method) {
    $arguments = [object[]]@($Word.Selection.Range.Duplicate, $null)
    $result = $Target.GetMethod($method, $BF).Invoke($null, $arguments)
    "returned [$result], equation null: $($null -eq $arguments[1]), msg: [$(Get-Messages)]"
}
function Invoke-Rename([string]$label) {
    $view = $Addin.GetType('CorrectEqn.Numbering.EquationLabelView')
    $Doc.OMaths.Item(1).Range.Select()
    $rows = $view.GetMethod('ReadRows', $BF).Invoke($null, [object[]]@($Word.Selection.Range))
    $row = @($rows)[0]
    $label0 = $row.GetType().GetProperty('Label', [Reflection.BindingFlags]'Public,NonPublic,Instance').GetValue($row)
    "rows $(@($rows).Count), label [$label0], rename returned [$($view.GetMethod('RenameLabel', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $row, $label)))]"
}

# The paragraph count test and both detection variants of the prototype on the current document.
function Get-Detect {
    $story = $Doc.StoryRanges.Item(1); $story.TextRetrievalMode.IncludeHiddenText = $true; $story.TextRetrievalMode.IncludeFieldCodes = $false
    $t = $story.Text; $marks = ($t.ToCharArray() | Where-Object { $_ -eq "`r" }).Count; $ff = ($t.ToCharArray() | Where-Object { $_ -eq [char]12 }).Count
    $paragraphs = $story.Paragraphs.Count; $sections = $story.Sections.Count
    $verdict = if ($paragraphs -eq $marks + $sections - 1) { 'EQUAL' } else { 'DIFFERENT' }
    $w = [Diagnostics.Stopwatch]::StartNew(); $walk = $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)); $tw = $w.ElapsedMilliseconds
    $w.Restart(); $index = $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)); $ti = $w.ElapsedMilliseconds
    "$verdict paragraphs $paragraphs marks $marks sections $sections FF $ff; text $($t.Length) story $($story.End - $story.Start); walk $walk ($tw ms), index $index ($ti ms)"
}
# Builds the construct in a new document "start / middle / end", then reports it alone, with the hanging text
# inserted at the start, and with it inserted before the last paragraph mark.
function Test-Construct([scriptblock]$build) {
    foreach ($variant in 'alone', 'hang at start', 'hang at end') {
        $null = New-Doc "start`rmiddle`rend"
        Step "$variant" {
            & $build
            if ($variant -eq 'hang at start') { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r") }
            if ($variant -eq 'hang at end') { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r") }
            Get-Detect } 60000
        $Doc.Close(0)
    }
}
$cases = [ordered]@{
    C1 = @('Convert a selection ($y$) in the paragraph after the page break', {
        $null = New-HangDoc 'see $y$ here'; $s = Last-Start
        Step 'convert' { $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C2 = @('Convert at the caret inside $y$', {
        $null = New-HangDoc 'see $y$ here'; $s = Last-Start
        Step 'convert' { $Doc.Range($s + 5, $s + 5).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C3 = @('Paste LaTeX $z$ at the end of the last paragraph', {
        $null = New-HangDoc 'see'; $e = $Doc.Content.End - 1
        Step 'paste' { $Doc.Range($e, $e).Select(); Invoke-Paste '$z$' }; Step 'state' { Get-State } })
    C4 = @('The editor target check at the caret (as when the editor opens), then InsertFromEditor of $z$ with fixed conditions', {
        $null = New-HangDoc 'see'; $e = $Doc.Content.End - 1; $Doc.Range($e, $e).Select()
        Step 'CheckEditorTarget' { Invoke-Check 'CheckEditorTarget' }
        Step 'InsertFromEditor' {
            $conditions = $Addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($BF + [Reflection.BindingFlags]'Instance')[0].Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
            "returned $($Converter.GetMethod('InsertFromEditor', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, '$z$', $false, $conditions))), msg: [$(Get-Messages)]" }
        Step 'state' { Get-State } })
    C5 = @('Convert $y$ in a footnote added before the page break appears in the main text', {
        $null = New-Doc 'see'
        Step 'add a footnote' { $script:note = $Doc.Footnotes.Add($Doc.Range(1, 1)); $script:note.Range.Text = 'n $y$'; 'ok' }
        Step 'add the page break' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); Show $Doc.Content }
        Step 'convert' { $r = $script:note.Range.Duplicate; $r.SetRange($r.Start + 2, $r.Start + 5); $r.Select(); "sel [$($Word.Selection.Text)] " + (Invoke-Convert) }
        Step 'footnote text' { Show $script:note.Range } })
    C6 = @('Rename the label of a numbered equation after the page break appears', {
        $null = New-Doc "see`r"; $e = $Doc.Content.End - 1; $Doc.Range($e, $e).Select()
        Step 'paste a labelled equation' { Invoke-Paste '\begin{equation}x\label{a}\end{equation}' } 60000
        Step 'add the page break' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); Show $Doc.Content }
        Step 'rename a to b' { Invoke-Rename 'b' }; Step 'bookmarks' { (@($Doc.Bookmarks) | ForEach-Object { $_.Name }) -join ',' } })
    C7 = @('Convert refused, then save, close, reopen and convert again', {
        $null = New-HangDoc 'see $y$ here'; $path = Join-Path $work 'c7.docx'; $Doc.SaveAs2([string]$path, 16)
        $s = Last-Start
        Step 'convert' { $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }
        Step 'save and close' { $Doc.Save(); $Doc.Close(0); 'ok' } 60000
        Step 'reopen' { $script:Doc = $Word.Documents.Open($path, $false, $false, $false); Show $Doc.Content } 60000
        Step 'paragraph 2' { "$($Doc.Paragraphs.Item(2).Range.Start)-$($Doc.Paragraphs.Item(2).Range.End) [$(Show $Doc.Paragraphs.Item(2).Range)]" }
        Step 'convert again' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State }; Step 'Revisions.Count' { $Doc.Revisions.Count } })
    C8 = @('Control: page breaks from InsertBreak(7) and a next-page section break, convert $y$', {
        $null = New-Doc "a`rx`ry`rsee `$y`$ here"; $Doc.Range(3, 3).Select(); $Word.Selection.InsertBreak(7)
        $e = $Doc.Paragraphs.Item($Doc.Paragraphs.Count - 1).Range.End - 1; $Doc.Range($e, $e).Select(); $Word.Selection.InsertBreak(2)
        $s = Last-Start
        Step 'text' { Show $Doc.Content }; Step 'convert' { $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C9 = @('The find-and-replace state (P7): convert $y$', {
        $null = New-Doc "a`rxq`rsee `$y`$ here"; $f = $Doc.Content.Find; [void]$f.Execute('q', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2)
        $s = Last-Start
        Step 'text' { Show $Doc.Content }; Step 'convert' { $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C10 = @('Control: page breaks from a docx (x + break + y in one paragraph), convert $y$', {
        $null = New-Doc "a`rx$($FF)q`rsee `$y`$ here"; $path = Join-Path $work 'c10.docx'; $Doc.SaveAs2([string]$path, 16); $Doc.Close(0)
        $script:Doc = $Word.Documents.Open($path, $false, $false, $false); $s = Last-Start
        Step 'text' { Show $Doc.Content }; Step 'convert' { $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C11 = @('HasUnstablePageBreak times: 1000 and 10000 paragraphs, without and with page breaks from InsertBreak(7)', {
        $check = $Target.GetMethod('HasUnstablePageBreak', $BF)
        foreach ($n in 1000, 10000) {
            $null = New-Doc ((1..$n | ForEach-Object { "line $_" }) -join "`r")
            Step "$n paragraphs, no breaks" { $w = [Diagnostics.Stopwatch]::StartNew(); $r = $check.Invoke($null, @($Doc.psobject.BaseObject)); "$r in $($w.ElapsedMilliseconds) ms" }
            Step "$n paragraphs, insert 20 breaks" { foreach ($i in 1..20) { $p = $Doc.Paragraphs.Item($i * [int]($n / 25)).Range; $Doc.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }; 'ok' } 120000
            Step "$n paragraphs, 20 breaks" { $w = [Diagnostics.Stopwatch]::StartNew(); $r = $check.Invoke($null, @($Doc.psobject.BaseObject)); "$r in $($w.ElapsedMilliseconds) ms" }
            Step "$n paragraphs, 20 breaks, again" { $w = [Diagnostics.Stopwatch]::StartNew(); $r = $check.Invoke($null, @($Doc.psobject.BaseObject)); "$r in $($w.ElapsedMilliseconds) ms" }
            $Doc.Close(0)
        } })
    C12 = @('A page break right after a paragraph mark (P69 shape): convert $y$', {
        $null = New-Doc "a`rx`r$FF`rsee `$y`$ here"; $s = Last-Start
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End) $(Show $_.Range)]" }) -join ' ' }
        Step 'convert' { $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C13 = @('x<FF>y in one call (P2 shape): convert $y$', {
        $null = New-Doc "a`rx$($FF)y`rsee `$y`$ here"; $s = Last-Start
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End) $(Show $_.Range)]" }) -join ' ' }
        Step 'convert' { $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C14 = @('Control: a continuous section break inside a paragraph, convert $y$', {
        $null = New-Doc "a`rxy`rsee `$y`$ here"; $Doc.Range(3, 3).Select(); $Word.Selection.InsertBreak(3); $s = Last-Start
        Step 'text' { Show $Doc.Content }; Step 'convert' { $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { "$(Get-State) sections=$($Doc.Sections.Count)" } })
    C15 = @('Misaligned text: a PAGE field (codes hidden), hidden text, a footnote and a table before the page break; convert $y$ and HasUnstablePageBreak', {
        $null = New-Doc "see  here`rhid den`rfoot`rcell`rsee `$y`$ here"
        $null = $Doc.Fields.Add($Doc.Range(4, 4), 33)
        $p = $Doc.Paragraphs.Item(2).Range; $Doc.Range($p.Start + 3, $p.Start + 4).Font.Hidden = $true
        $p = $Doc.Paragraphs.Item(3).Range; $null = $Doc.Footnotes.Add($Doc.Range($p.End - 1, $p.End - 1))
        $p = $Doc.Paragraphs.Item(4).Range; $null = $Doc.Tables.Add($p, 1, 2)
        Step 'add the page break before the last paragraph' { $s = Last-Start; $Doc.Range($s, $s).InsertBefore("x$FF`r"); Show $Doc.Content }
        Step 'lengths' { $c = $Doc.StoryRanges.Item(1); "story $($c.Start)-$($c.End), text $($c.Text.Length)" }
        Step 'paragraph of the break' { $c = $Doc.Paragraphs.Item($Doc.Paragraphs.Count - 2).Range; "$($c.Start)-$($c.End) [$(Show $c)]" }
        Step 'HasUnstablePageBreak' { $w = [Diagnostics.Stopwatch]::StartNew(); $r = $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)); "$r in $($w.ElapsedMilliseconds) ms" }
        Step 'convert' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C16 = @('Misaligned text as C15 without the page break state (a docx-shape break, counts equal): convert $y$', {
        $null = New-Doc "see  here`rhid den`rx$($FF)q`rsee `$y`$ here"; $path = Join-Path $work 'c16.docx'; $Doc.SaveAs2([string]$path, 16); $Doc.Close(0)
        $script:Doc = $Word.Documents.Open($path, $false, $false, $false)
        $null = $Doc.Fields.Add($Doc.Range(4, 4), 33)
        $p = $Doc.Paragraphs.Item(2).Range; $Doc.Range($p.Start + 3, $p.Start + 4).Font.Hidden = $true
        Step 'text' { Show $Doc.Content }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'convert' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    X1 = @('Counts: a 2x2 table', { Test-Construct { $null = $Doc.Tables.Add($Doc.Paragraphs.Item(2).Range, 2, 2) } })
    X2 = @('Counts: a nested table', { Test-Construct { $t = $Doc.Tables.Add($Doc.Paragraphs.Item(2).Range, 2, 2); $null = $t.Cell(2, 2).Tables.Add($t.Cell(2, 2).Range, 2, 2) } })
    X3 = @('Counts: a 3x3 table with merged cells', { Test-Construct { $t = $Doc.Tables.Add($Doc.Paragraphs.Item(2).Range, 3, 3); $t.Cell(1, 1).Merge($t.Cell(1, 2)); $t.Cell(2, 3).Merge($t.Cell(3, 3)) } })
    X4 = @('Counts: a table at the end of the document', { Test-Construct { $null = $Doc.Tables.Add($Doc.Paragraphs.Item(3).Range, 2, 2) } })
    X5 = @('Counts: a table followed directly by a next-page section break', { Test-Construct { $null = $Doc.Tables.Add($Doc.Paragraphs.Item(2).Range, 2, 2); $p = $Doc.Paragraphs.Item($Doc.Paragraphs.Count).Range; $Doc.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(2) } })
    X6 = @('Counts: a next-page section break at the end of paragraph 1', { Test-Construct { $e = $Doc.Paragraphs.Item(1).Range.End - 1; $Doc.Range($e, $e).Select(); $Word.Selection.InsertBreak(2) } })
    X7 = @('Counts: a continuous section break inside paragraph 2', { Test-Construct { $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).Select(); $Word.Selection.InsertBreak(3) } })
    X8 = @('Counts: an even-page section break and an odd-page one', { Test-Construct { $e = $Doc.Paragraphs.Item(1).Range.End - 1; $Doc.Range($e, $e).Select(); $Word.Selection.InsertBreak(4); $e = $Doc.Paragraphs.Item($Doc.Paragraphs.Count - 1).Range.End - 1; $Doc.Range($e, $e).Select(); $Word.Selection.InsertBreak(5) } })
    X9 = @('Counts: two section breaks in a row', { Test-Construct { $e = $Doc.Paragraphs.Item(1).Range.End - 1; $Doc.Range($e, $e).Select(); $Word.Selection.InsertBreak(2); $Word.Selection.InsertBreak(2) } })
    X10 = @('Counts: a hidden paragraph (its mark hidden)', { Test-Construct { $p = $Doc.Paragraphs.Item(2).Range; $p.Font.Hidden = $true } })
    X11 = @('Counts: an IF field whose code holds a paragraph mark', { Test-Construct { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false) } })
    X12 = @('Counts: a table of contents', { Test-Construct { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)) } })
    X13 = @('Counts: a display equation', { Test-Construct { $m = $Doc.Paragraphs.Item(2).Range; $m = $Doc.Range($m.Start, $m.End - 1); $null = $m.OMaths.Add($m); $Doc.OMaths.Item(1).Type = 0 } })
    X14 = @('Counts: a two-paragraph align pasted by the add-in into an empty paragraph', { Test-Construct { $e = $Doc.Paragraphs.Item(2).Range.End - 1; $Doc.Range($e, $e).InsertAfter("`r"); $p = $Doc.Paragraphs.Item(3).Range; $p.Select(); $Word.Selection.Collapse(1); [void]$Converter.GetMethod('Paste', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, '\begin{align}a&=b\\c&=d\end{align}')); [void](Get-Messages) } })
    X15 = @('Counts: a numbered equation pasted by the add-in', { Test-Construct { $e = $Doc.Paragraphs.Item(2).Range.End - 1; $Doc.Range($e, $e).InsertAfter("`r"); $p = $Doc.Paragraphs.Item(3).Range; $p.Select(); $Word.Selection.Collapse(1); [void]$Converter.GetMethod('Paste', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, '\begin{equation}x\label{q}\end{equation}')); [void](Get-Messages) } })
    X16 = @('Counts: tracked: an inserted paragraph mark and a deleted one', { Test-Construct { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false } })
    X17 = @('Counts: tracked: a deleted table row', { Test-Construct { $t = $Doc.Tables.Add($Doc.Paragraphs.Item(2).Range, 3, 2); $Doc.TrackRevisions = $true; $t.Rows.Item(2).Delete(); $Doc.TrackRevisions = $false } })
    X18 = @('Counts: content controls: rich text over two paragraphs, and one around a table', { Test-Construct { $null = $Doc.ContentControls.Add(0, $Doc.Range($Doc.Paragraphs.Item(1).Range.Start, $Doc.Paragraphs.Item(2).Range.End - 1)); $t = $Doc.Tables.Add($Doc.Paragraphs.Item(3).Range, 2, 2); $null = $Doc.ContentControls.Add(0, $t.Range) } })
    X19 = @('Counts: a frame around paragraph 2', { Test-Construct { $null = $Doc.Frames.Add($Doc.Paragraphs.Item(2).Range) } })
    X20 = @('Counts: a column break (U+000E) inside paragraph 2', { Test-Construct { $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).Select(); $Word.Selection.InsertBreak(8) } })
    X21 = @('Counts: a footnote with two paragraphs, a text box with two paragraphs and a comment', { Test-Construct { $n = $Doc.Footnotes.Add($Doc.Range(1, 1)); $n.Range.Text = "n1`rn2"; $b = $Doc.Shapes.AddTextbox(1, 100, 100, 200, 100); $b.TextFrame.TextRange.Text = "b1`rb2"; $null = $Doc.Comments.Add($Doc.Paragraphs.Item(2).Range, "c1`rc2") } })
    X22 = @('Counts: page breaks from InsertBreak(7) at the start of paragraph 2 and at the end', { Test-Construct { $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s, $s).Select(); $Word.Selection.InsertBreak(7); $e = $Doc.Content.End - 1; $Doc.Range($e, $e).Select(); $Word.Selection.InsertBreak(7) } })
    X23 = @('Equal lengths but shifted positions: a one-row table before the hanging break and a PAGE field after it', {
        foreach ($k in 1..30) {
            $null = New-Doc "t`rmid`rtail here"
            $null = $Doc.Tables.Add($Doc.Paragraphs.Item(1).Range, 1, $k)
            $p = $Doc.Paragraphs.Item($Doc.Paragraphs.Count - 1).Range; $Doc.Range($p.Start, $p.Start).InsertBefore("x$FF`r")
            $p = $Doc.Paragraphs.Item($Doc.Paragraphs.Count).Range; $null = $Doc.Fields.Add($Doc.Range($p.Start + 4, $p.Start + 4), 33)
            $story = $Doc.StoryRanges.Item(1); $story.TextRetrievalMode.IncludeHiddenText = $true; $story.TextRetrievalMode.IncludeFieldCodes = $false
            $t = $story.Text
            if ($t.Length -eq $story.End - $story.Start) {
                Step "k=$k equal lengths" { $i = $t.IndexOf([char]12); "text $($t.Length) story $($story.End - $story.Start); FF at text index $i, character at that position [$(Show $Doc.Range($i, $i + 1))]; $(Get-Detect)" }
                Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End) $(Show $_.Range)]" }) -join ' ' }
                Step 'convert $y$ typed at the end' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore(' $y$'); $e = $Doc.Content.End - 1; $Doc.Range($e - 3, $e).Select(); Invoke-Convert }
                break
            }
            $Doc.Close(0)
        }
        if (-not $script:Killed) { "  lengths of the last try: text $($t.Length) story $($story.End - $story.Start)" } })
    X24 = @('Detection times of both variants: 10000 paragraphs with the hanging break at the end, and with 300 page breaks too', {
        $null = New-Doc ((1..10000 | ForEach-Object { "line $_" }) -join "`r")
        Step 'hang at end' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); Get-Detect } 120000
        Step 'insert 300 breaks' { foreach ($i in 1..300) { $p = $Doc.Paragraphs.Item($i * 33).Range; $Doc.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }; 'ok' } 600000
        Step '300 breaks and the hang at end' { Get-Detect } 120000
        Step 'find-and-replace state in 10000 paragraphs, no other break' { $script:Doc2 = $Word.Documents.Add(); $Doc2.Content.Text = ((1..10000 | ForEach-Object { "line $_" }) -join "`r") + "`rxq"; $f = $Doc2.Content.Find; [void]$f.Execute('q', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2); $script:Doc = $Doc2; Get-Detect } 120000 })
    X25 = @('IF field with a paragraph mark in its code: what the counts see, and which read hangs with the break at the end', {
        $null = New-Doc "start`rmiddle`rend"
        $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false)
        Step 'field code and result' { $f = $Doc.Fields.Item(1); "code [$(Show $f.Code)] result [$(Show $f.Result)]" }
        Step 'text without codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ' }
        Step 'insert the hanging text at the end' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X26 = @('IF field and the hanging text at the start: counts equal; what a conversion does', {
        $null = New-Doc "start`rmiddle`rsee `$y`$ end"
        $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false)
        Step 'insert the hanging text at the start' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); 'ok' }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ' }
        Step 'detect' { Get-Detect }
        Step 'convert $y$' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000 })
    X27 = @('Where the add-in equation counts differ: a numbered equation and an align', {
        foreach ($latex in '\begin{equation}x\label{q}\end{equation}', '\begin{equation*}x\end{equation*}', '\begin{align*}a&=b\\c&=d\end{align*}', '\begin{align}a&=b\\c&=d\end{align}') {
            $null = New-Doc "start`r`rend"
            $Doc.Paragraphs.Item(2).Range.Select(); $Word.Selection.Collapse(1)
            [void]$Converter.GetMethod('Paste', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $latex)); $m = Get-Messages
            Step "$latex" { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true
                $t = $c.Text; $marks = ($t.ToCharArray() | Where-Object { $_ -eq "`r" }).Count
                "msg [$m] paragraphs $($c.Paragraphs.Count) marks $marks fields $($Doc.Fields.Count) tables $($Doc.Tables.Count); text [$(Show $c)]; paragraphs $((@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
            $Doc.Close(0)
        } })
    X28 = @('Equal lengths but shifted positions: a one-row table before the break and a PAGE field after it (built first, the break last)', {
        foreach ($k in 20..40) {
            $null = New-Doc "t`rmid`rtail here"
            $null = $Doc.Tables.Add($Doc.Paragraphs.Item(1).Range, 1, $k)
            $p = $Doc.Paragraphs.Item($Doc.Paragraphs.Count).Range; $null = $Doc.Fields.Add($Doc.Range($p.Start + 4, $p.Start + 4), 33)
            $story = $Doc.StoryRanges.Item(1); $story.TextRetrievalMode.IncludeHiddenText = $true; $story.TextRetrievalMode.IncludeFieldCodes = $false
            $d = $story.Text.Length - ($story.End - $story.Start)
            "  k=$k text minus story $d"
            if ($d -eq 0) {
                Step 'insert the hanging text before the last paragraph' { $p = $Doc.Paragraphs.Item($Doc.Paragraphs.Count).Range; $Doc.Range($p.Start, $p.Start).InsertBefore("x$FF`r"); 'ok' }
                Step 'lengths and the character at the text index' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeHiddenText = $true; $c.TextRetrievalMode.IncludeFieldCodes = $false; $t = $c.Text; $i = $t.IndexOf([char]12); "text $($t.Length) story $($c.End - $c.Start); FF at text index $i, character there [$(Show $Doc.Range($i, $i + 1))]" }
                Step 'detect' { Get-Detect } 60000
                Step 'convert $y$ typed at the end' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore(' $y$'); $e = $Doc.Content.End - 1; $Doc.Range($e - 3, $e).Select(); Invoke-Convert } 60000
                Step 'state' { Get-State }
                break
            }
            $Doc.Close(0)
        } })
    X29 = @('Times without the count test: 10000 paragraphs and 1, 20 or 100 page breaks from InsertBreak(7), then 20 numbered equations too', {
        $null = New-Doc ((1..10000 | ForEach-Object { "line $_" }) -join "`r")
        $done = 0
        foreach ($n in 1, 20, 100) {
            Step "insert breaks up to $n" { foreach ($i in ($done + 1)..$n) { $p = $Doc.Paragraphs.Item($i * 97).Range; $Doc.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }; 'ok' } 300000
            $done = $n
            Step "$n breaks" { Get-Detect } 120000
        }
        Step 'paste 20 numbered equations' { foreach ($i in 1..20) { $p = $Doc.Paragraphs.Item($i * 401).Range; $Doc.Range($p.End - 1, $p.End - 1).InsertAfter("`r"); $Doc.Paragraphs.Item($i * 401 + 1).Range.Select(); $Word.Selection.Collapse(1); [void]$Converter.GetMethod('Paste', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, "\begin{equation}x_{$i}\end{equation}")) }; "msg [$(Get-Messages)] maths $($Doc.OMaths.Count)" } 300000
        Step '100 breaks and 20 equations' { Get-Detect } 120000
        Step 'and the hanging text at the end' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); Get-Detect } 120000 })
    X30 = @('Repeated detection and cheaper paragraph reads: 10000 paragraphs, 100 page breaks from InsertBreak(7)', {
        $null = New-Doc ((1..10000 | ForEach-Object { "line $_" }) -join "`r")
        Step 'insert 100 breaks' { foreach ($i in 1..100) { $p = $Doc.Paragraphs.Item($i * 97).Range; $Doc.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }; 'ok' } 300000
        foreach ($try in 1..3) { Step "detect, try $try" { Get-Detect } 120000 }
        $t = $Doc.Content.Text; $positions = @(); for ($i = $t.IndexOf([char]12); $i -ge 0; $i = $t.IndexOf([char]12, $i + 1)) { $positions += $i }
        Step 'Paragraphs[1].Range.End for each break' { $w = [Diagnostics.Stopwatch]::StartNew(); $n = 0; foreach ($q in $positions) { if ($Doc.Range($q, $q + 1).Paragraphs.Item(1).Range.End -eq $q + 1) { $n++ } }; "$n end there, $($w.ElapsedMilliseconds) ms" } 120000
        Step 'Paragraphs.First.Range.End for each break' { $w = [Diagnostics.Stopwatch]::StartNew(); $n = 0; foreach ($q in $positions) { if ($Doc.Range($q, $q + 1).Paragraphs.First.Range.End -eq $q + 1) { $n++ } }; "$n end there, $($w.ElapsedMilliseconds) ms" } 120000
        Step 'Expand(wdParagraph) for each break' { $w = [Diagnostics.Stopwatch]::StartNew(); $n = 0; foreach ($q in $positions) { $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); if ($r.End -eq $q + 1) { $n++ } }; "$n end there, $($w.ElapsedMilliseconds) ms" } 120000
        Step 'Range.Text of each break only' { $w = [Diagnostics.Stopwatch]::StartNew(); $n = 0; foreach ($q in $positions) { if ($Doc.Range($q, $q + 1).Text -eq $FF) { $n++ } }; "$n are U+000C, $($w.ElapsedMilliseconds) ms" } 120000
        Step 'and the hanging text at the end, Expand on it' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); $c = $r.Text; [void]$r.Expand(4); "char [$(Show $Doc.Range($q, $q + 1))], paragraph $($r.Start)-$($r.End), break at $q" } 60000
        Step 'detect' { Get-Detect } 120000 })
    X31 = @('Detection times on 1000 paragraphs with 10 page breaks, repeated', {
        $null = New-Doc ((1..1000 | ForEach-Object { "line $_" }) -join "`r")
        Step 'insert 10 breaks' { foreach ($i in 1..10) { $p = $Doc.Paragraphs.Item($i * 97).Range; $Doc.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }; 'ok' } 120000
        foreach ($try in 1..3) { Step "detect, try $try" { Get-Detect } 60000 } })
    X32 = @('Which read hangs: IF, hanging text at the end, try 1', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false); 'ok' }
        Step 'insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'Range.Text of the break' { $q = $Doc.Content.End - 3; Show $Doc.Range($q, $q + 1) }
        Step 'Expand paragraph' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); "$($r.Start)-$($r.End) break $q" }
        Step 'Expand section' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(8); "$($r.Start)-$($r.End)" }
        Step 'MoveUntil' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); $r.Start }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X33 = @('Which read hangs: IF, hanging text at the end, try 2', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false); 'ok' }
        Step 'insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'Range.Text of the break' { $q = $Doc.Content.End - 3; Show $Doc.Range($q, $q + 1) }
        Step 'Expand paragraph' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); "$($r.Start)-$($r.End) break $q" }
        Step 'Expand section' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(8); "$($r.Start)-$($r.End)" }
        Step 'MoveUntil' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); $r.Start }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X34 = @('Which read hangs: IF, hanging text at the end, try 3', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false); 'ok' }
        Step 'insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'Range.Text of the break' { $q = $Doc.Content.End - 3; Show $Doc.Range($q, $q + 1) }
        Step 'Expand paragraph' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); "$($r.Start)-$($r.End) break $q" }
        Step 'Expand section' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(8); "$($r.Start)-$($r.End)" }
        Step 'MoveUntil' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); $r.Start }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X35 = @('Which read hangs: TOC, hanging text at the end, try 1', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)); 'ok' }
        Step 'insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'Range.Text of the break' { $q = $Doc.Content.End - 3; Show $Doc.Range($q, $q + 1) }
        Step 'Expand paragraph' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); "$($r.Start)-$($r.End) break $q" }
        Step 'Expand section' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(8); "$($r.Start)-$($r.End)" }
        Step 'MoveUntil' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); $r.Start }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X36 = @('Which read hangs: TOC, hanging text at the end, try 2', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)); 'ok' }
        Step 'insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'Range.Text of the break' { $q = $Doc.Content.End - 3; Show $Doc.Range($q, $q + 1) }
        Step 'Expand paragraph' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); "$($r.Start)-$($r.End) break $q" }
        Step 'Expand section' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(8); "$($r.Start)-$($r.End)" }
        Step 'MoveUntil' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); $r.Start }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X37 = @('Which read hangs: TOC, hanging text at the end, try 3', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)); 'ok' }
        Step 'insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'Range.Text of the break' { $q = $Doc.Content.End - 3; Show $Doc.Range($q, $q + 1) }
        Step 'Expand paragraph' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); "$($r.Start)-$($r.End) break $q" }
        Step 'Expand section' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(8); "$($r.Start)-$($r.End)" }
        Step 'MoveUntil' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); $r.Start }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X38 = @('Which read hangs: tracked, hanging text at the end, try 1', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false; 'ok' }
        Step 'insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'Range.Text of the break' { $q = $Doc.Content.End - 3; Show $Doc.Range($q, $q + 1) }
        Step 'Expand paragraph' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); "$($r.Start)-$($r.End) break $q" }
        Step 'Expand section' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(8); "$($r.Start)-$($r.End)" }
        Step 'MoveUntil' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); $r.Start }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X39 = @('Which read hangs: tracked, hanging text at the end, try 2', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false; 'ok' }
        Step 'insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'Range.Text of the break' { $q = $Doc.Content.End - 3; Show $Doc.Range($q, $q + 1) }
        Step 'Expand paragraph' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); "$($r.Start)-$($r.End) break $q" }
        Step 'Expand section' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(8); "$($r.Start)-$($r.End)" }
        Step 'MoveUntil' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); $r.Start }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X40 = @('Which read hangs: tracked, hanging text at the end, try 3', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false; 'ok' }
        Step 'insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'story text' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'Sections.Count' { $Doc.StoryRanges.Item(1).Sections.Count }
        Step 'Range.Text of the break' { $q = $Doc.Content.End - 3; Show $Doc.Range($q, $q + 1) }
        Step 'Expand paragraph' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(4); "$($r.Start)-$($r.End) break $q" }
        Step 'Expand section' { $q = $Doc.Content.End - 3; $r = $Doc.Range($q, $q + 1); [void]$r.Expand(8); "$($r.Start)-$($r.End)" }
        Step 'MoveUntil' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); $r.Start }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X41 = @('As Test-Construct, step by step: IF, try 1', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'alone: build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false); 'ok' }
        Step 'alone: detect' { Get-Detect }
        Step 'alone: close' { $Doc.Close(0); 'ok' }
        $null = New-Doc "start`rmiddle`rend"
        Step 'start: build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false); 'ok' }
        Step 'start: insert' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); 'ok' }
        Step 'start: detect' { Get-Detect }
        Step 'start: close' { $Doc.Close(0); 'ok' }
        Step 'new document' { $null = New-Doc "start`rmiddle`rend"; 'ok' }
        Step 'end: build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false); 'ok' }
        Step 'end: insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'end: Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'end: HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'end: HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X42 = @('As Test-Construct, step by step: IF, try 2', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'alone: build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false); 'ok' }
        Step 'alone: detect' { Get-Detect }
        Step 'alone: close' { $Doc.Close(0); 'ok' }
        $null = New-Doc "start`rmiddle`rend"
        Step 'start: build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false); 'ok' }
        Step 'start: insert' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); 'ok' }
        Step 'start: detect' { Get-Detect }
        Step 'start: close' { $Doc.Close(0); 'ok' }
        Step 'new document' { $null = New-Doc "start`rmiddle`rend"; 'ok' }
        Step 'end: build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false); 'ok' }
        Step 'end: insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'end: Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'end: HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'end: HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X43 = @('As Test-Construct, step by step: TOC, try 1', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'alone: build' { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)); 'ok' }
        Step 'alone: detect' { Get-Detect }
        Step 'alone: close' { $Doc.Close(0); 'ok' }
        $null = New-Doc "start`rmiddle`rend"
        Step 'start: build' { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)); 'ok' }
        Step 'start: insert' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); 'ok' }
        Step 'start: detect' { Get-Detect }
        Step 'start: close' { $Doc.Close(0); 'ok' }
        Step 'new document' { $null = New-Doc "start`rmiddle`rend"; 'ok' }
        Step 'end: build' { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)); 'ok' }
        Step 'end: insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'end: Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'end: HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'end: HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X44 = @('As Test-Construct, step by step: TOC, try 2', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'alone: build' { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)); 'ok' }
        Step 'alone: detect' { Get-Detect }
        Step 'alone: close' { $Doc.Close(0); 'ok' }
        $null = New-Doc "start`rmiddle`rend"
        Step 'start: build' { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)); 'ok' }
        Step 'start: insert' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); 'ok' }
        Step 'start: detect' { Get-Detect }
        Step 'start: close' { $Doc.Close(0); 'ok' }
        Step 'new document' { $null = New-Doc "start`rmiddle`rend"; 'ok' }
        Step 'end: build' { $Doc.Paragraphs.Item(1).Style = -2; $Doc.Paragraphs.Item(3).Style = -2; $null = $Doc.TablesOfContents.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start)); 'ok' }
        Step 'end: insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'end: Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'end: HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'end: HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X45 = @('As Test-Construct, step by step: tracked, try 1', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'alone: build' { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false; 'ok' }
        Step 'alone: detect' { Get-Detect }
        Step 'alone: close' { $Doc.Close(0); 'ok' }
        $null = New-Doc "start`rmiddle`rend"
        Step 'start: build' { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false; 'ok' }
        Step 'start: insert' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); 'ok' }
        Step 'start: detect' { Get-Detect }
        Step 'start: close' { $Doc.Close(0); 'ok' }
        Step 'new document' { $null = New-Doc "start`rmiddle`rend"; 'ok' }
        Step 'end: build' { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false; 'ok' }
        Step 'end: insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'end: Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'end: HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'end: HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    X46 = @('As Test-Construct, step by step: tracked, try 2', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'alone: build' { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false; 'ok' }
        Step 'alone: detect' { Get-Detect }
        Step 'alone: close' { $Doc.Close(0); 'ok' }
        $null = New-Doc "start`rmiddle`rend"
        Step 'start: build' { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false; 'ok' }
        Step 'start: insert' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); 'ok' }
        Step 'start: detect' { Get-Detect }
        Step 'start: close' { $Doc.Close(0); 'ok' }
        Step 'new document' { $null = New-Doc "start`rmiddle`rend"; 'ok' }
        Step 'end: build' { $Doc.TrackRevisions = $true; $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 3, $s + 3).InsertBefore("`r"); $e = $Doc.Paragraphs.Item(1).Range.End; $null = $Doc.Range($e - 1, $e).Delete(); $Doc.TrackRevisions = $false; 'ok' }
        Step 'end: insert' { $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore("`rx$FF`r"); 'ok' }
        Step 'end: Paragraphs.Count' { $Doc.StoryRanges.Item(1).Paragraphs.Count }
        Step 'end: HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'end: HasUnstablePageBreakByIndex' { $Target.GetMethod('HasUnstablePageBreakByIndex', $BF).Invoke($null, @($Doc.psobject.BaseObject)) } })
    F1 = @('Not in the text: Fields.Add whose code text holds x<FF><CR> in one call (an IF field)', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 2 `"yes`" `"no`" x$FF`r", $false); 'ok' }
        Step 'story text without codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'story text with codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $true; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'field code and result' { $f = $Doc.Fields.Item(1); "code $($f.Code.Start)-$($f.Code.End) [$(Show $f.Code)] result [$(Show $f.Result)]" }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ' }
        Step 'MoveUntil U+000C from the start' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); "$($r.Start) [$(Show $Doc.Range($r.Start, $r.Start + 1))]" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000
    })
    F2 = @('Not in the text: Fields.Add of a QUOTE field whose quoted text is x<FF><CR> (the result shows it too)', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "QUOTE `"x$FF`ry`"", $false); 'ok' }
        Step 'story text without codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'story text with codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $true; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'field code and result' { $f = $Doc.Fields.Item(1); "code $($f.Code.Start)-$($f.Code.End) [$(Show $f.Code)] result [$(Show $f.Result)]" }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ' }
        Step 'MoveUntil U+000C from the start' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); "$($r.Start) [$(Show $Doc.Range($r.Start, $r.Start + 1))]" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000
    })
    F3 = @('Not in the text: An existing field code range given x<FF><CR> by InsertAfter', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, 'IF 1 = 2 "yes" "no"', $false); $Doc.Fields.Item(1).Code.InsertAfter(" x$FF`r"); 'ok' }
        Step 'story text without codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'story text with codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $true; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'field code and result' { $f = $Doc.Fields.Item(1); "code $($f.Code.Start)-$($f.Code.End) [$(Show $f.Code)] result [$(Show $f.Result)]" }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ' }
        Step 'MoveUntil U+000C from the start' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); "$($r.Start) [$(Show $Doc.Range($r.Start, $r.Start + 1))]" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000
    })
    F4 = @('Not in the text: An existing field code text set to one holding x<FF><CR> (Code.Text)', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, 'IF 1 = 2 "yes" "no"', $false); $Doc.Fields.Item(1).Code.Text = " IF 1 = 2 `"yes`" `"no`" x$FF`r"; 'ok' }
        Step 'story text without codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'story text with codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $true; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'field code and result' { $f = $Doc.Fields.Item(1); "code $($f.Code.Start)-$($f.Code.End) [$(Show $f.Code)] result [$(Show $f.Result)]" }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ' }
        Step 'MoveUntil U+000C from the start' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); "$($r.Start) [$(Show $Doc.Range($r.Start, $r.Start + 1))]" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000
    })
    F5 = @('Not in the text: An IF field whose shown result is x<FF><CR>y', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"x$FF`ry`" `"no`"", $false); 'ok' }
        Step 'story text without codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'story text with codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $true; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'field code and result' { $f = $Doc.Fields.Item(1); "code $($f.Code.Start)-$($f.Code.End) [$(Show $f.Code)] result [$(Show $f.Result)]" }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ' }
        Step 'MoveUntil U+000C from the start' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); "$($r.Start) [$(Show $Doc.Range($r.Start, $r.Start + 1))]" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000
    })
    F6 = @('Not in the text: F1, then the field updated', {
        $null = New-Doc "start`rmiddle`rend"
        Step 'build' { $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 2 `"yes`" `"no`" x$FF`r", $false); [void]$Doc.Fields.Item(1).Update(); 'ok' }
        Step 'story text without codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'story text with codes' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $true; $c.TextRetrievalMode.IncludeHiddenText = $true; Show $c }
        Step 'field code and result' { $f = $Doc.Fields.Item(1); "code $($f.Code.Start)-$($f.Code.End) [$(Show $f.Code)] result [$(Show $f.Result)]" }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ' }
        Step 'MoveUntil U+000C from the start' { $r = $Doc.Range(0, 0); $o = $FF; [void]$r.MoveUntil([ref]$o); "$($r.Start) [$(Show $Doc.Range($r.Start, $r.Start + 1))]" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000
    })
    C17 = @('An IF field whose code holds a paragraph mark, then the hanging text at the start (paragraph counts equal): convert $y$', {
        $null = New-Doc "start`rmiddle`rsee `$y`$ end"
        $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 1 `"yes`ryes`" `"no`"", $false)
        Step 'insert the hanging text at the start' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); 'ok' }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ' }
        Step 'counts' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $false; $c.TextRetrievalMode.IncludeHiddenText = $true; $t = $c.Text; "paragraphs $($c.Paragraphs.Count) marks $(($t.ToCharArray() | Where-Object { $_ -eq "`r" }).Count) sections $($c.Sections.Count)" }
        Step 'convert' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C18 = @('Equal lengths but shifted positions (a 1-by-24 table first, a PAGE field in the last paragraph), then x<FF><CR> before the last paragraph: convert $y$', {
        $null = New-Doc "t`rmid`rtail here"
        $null = $Doc.Tables.Add($Doc.Paragraphs.Item(1).Range, 1, 24)
        $p = $Doc.Paragraphs.Item($Doc.Paragraphs.Count).Range; $null = $Doc.Fields.Add($Doc.Range($p.Start + 4, $p.Start + 4), 33)
        $e = $Doc.Content.End - 1; $Doc.Range($e, $e).InsertBefore(' $y$')
        Step 'insert the hanging text before the last paragraph' { $p = $Doc.Paragraphs.Item($Doc.Paragraphs.Count).Range; $Doc.Range($p.Start, $p.Start).InsertBefore("x$FF`r"); 'ok' }
        Step 'lengths and the character at the text index' { $c = $Doc.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeHiddenText = $true; $c.TextRetrievalMode.IncludeFieldCodes = $false; $t = $c.Text; $i = $t.IndexOf([char]12); "text $($t.Length) story $($c.End - $c.Start); FF at text index $i, character there [$(Show $Doc.Range($i, $i + 1))]" }
        Step 'convert' { $e = $Doc.Content.End - 1; $Doc.Range($e - 3, $e).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    C19 = @('A field whose code holds x<FF><CR> (no page break in the text): convert $y$', {
        $null = New-Doc "start`rmiddle`rsee `$y`$ end"
        $null = $Doc.Fields.Add($Doc.Range($Doc.Paragraphs.Item(2).Range.Start, $Doc.Paragraphs.Item(2).Range.Start), -1, "IF 1 = 2 `"yes`" `"no`" x$FF`r", $false)
        Step 'code' { "[$(Show $Doc.Fields.Item(1).Code)] paragraphs $($Doc.Paragraphs.Count)" }
        Step 'convert' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    G1 = @('Two page breaks in a row written in one call: x<FF><FF><CR>', {
        $null = New-Doc "a`rx$FF$FF`rsee `$y`$ here"
        Step 'MoveUntil walk' { $r = $Doc.Range(0, 0); $o = $FF; $out = @(); foreach ($n in 1..6) { [void]$r.MoveUntil([ref]$o); $q = $r.Start; $out += "$q[$(Show $Doc.Range($q, $q + 1))]"; $r.SetRange($q + 1, $q + 1) }; $out -join ' ' }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End) $(Show $_.Range)]" }) -join ' ' }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'convert' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000 })
    G2 = @('Two page breaks in a row from InsertBreak(7), then the hanging text after them (x<FF><CR> right after the second break)', {
        $null = New-Doc "a`rbb`rsee `$y`$ here"
        Step 'two breaks' { $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 1, $s + 1).Select(); $Word.Selection.InsertBreak(7); $Word.Selection.InsertBreak(7); Show $Doc.Content }
        Step 'walk before' { $r = $Doc.Range(0, 0); $o = $FF; $out = @(); foreach ($n in 1..6) { [void]$r.MoveUntil([ref]$o); $q = $r.Start; $out += "$q[$(Show $Doc.Range($q, $q + 1))]"; $r.SetRange($q + 1, $q + 1) }; $out -join ' ' }
        Step 'paragraphs before' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End) $(Show $_.Range)]" }) -join ' ' }
        Step 'HasUnstablePageBreak before' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'insert x<FF><CR> right after the second break' { $q = $Doc.Content.Text.LastIndexOf([char]12); $Doc.Range($q + 1, $q + 1).InsertBefore("x$FF`r"); Show $Doc.Content }
        Step 'MoveUntil walk' { $r = $Doc.Range(0, 0); $o = $FF; $out = @(); foreach ($n in 1..6) { [void]$r.MoveUntil([ref]$o); $q = $r.Start; $out += "$q[$(Show $Doc.Range($q, $q + 1))]"; $r.SetRange($q + 1, $q + 1) }; $out -join ' ' }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End) $(Show $_.Range)]" }) -join ' ' }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'convert' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert } })
    G3 = @('Comments-only protection: a page break from InsertBreak(7), then the hanging text; convert each time', {
        $null = New-Doc "a`rbb`rsee `$y`$ here"
        Step 'break and protect' { $s = $Doc.Paragraphs.Item(2).Range.Start; $Doc.Range($s + 1, $s + 1).Select(); $Word.Selection.InsertBreak(7); $Doc.Protect(1); "protection $($Doc.ProtectionType)" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'convert' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }
        Step 'unprotect, add the hanging text, protect' { $Doc.Unprotect(); $Doc.Range(0, 0).InsertBefore("c`rx$FF`r"); $Doc.Protect(1); "protection $($Doc.ProtectionType)" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'convert' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    G4 = @('A docx with a page break opened read-only: HasUnstablePageBreak and convert', {
        $null = New-Doc "a`rx$($FF)q`rsee `$y`$ here"; $path = Join-Path $work 'g4.docx'; $Doc.SaveAs2([string]$path, 16); $Doc.Close(0)
        $script:Doc = $Word.Documents.Open($path, $false, $true, $false)
        Step 'read-only' { $Doc.ReadOnly }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'convert' { $s = Last-Start; $Doc.Range($s + 4, $s + 7).Select(); Invoke-Convert }; Step 'state' { Get-State } })
    G5 = @('AddLabel on a numbered equation after the page break appears', {
        $null = New-Doc "see`r"
        Step 'paste an unlabelled numbered equation' { $Doc.Paragraphs.Item(2).Range.Select(); $Word.Selection.Collapse(1); "paste returned $($Converter.GetMethod('Paste', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, '\begin{equation}x\end{equation}'))), msg: [$(Get-Messages)]" } 60000
        Step 'add the page break' { $Doc.Range(0, 0).InsertBefore("a`rx$FF`r"); Show $Doc.Content }
        Step 'AddLabel b' { $view = $Addin.GetType('CorrectEqn.Numbering.EquationLabelView'); $Doc.OMaths.Item(1).Range.Select(); $rows = $view.GetMethod('ReadRows', $BF).Invoke($null, [object[]]@($Word.Selection.Range)); $row = @($rows)[0]; "rows $(@($rows).Count), add returned [$($view.GetMethod('AddLabel', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $row, 'b')))]" } 30000
        Step 'bookmarks' { (@($Doc.Bookmarks) | ForEach-Object { $_.Name }) -join ' ' } })
    O1 = @('C1-C10 and C12-C19 one after another in one Word, every document closed after its case', {
        foreach ($n in 'C1', 'C2', 'C3', 'C4', 'C5', 'C6', 'C7', 'C8', 'C9', 'C10', 'C12', 'C13', 'C14', 'C15', 'C16', 'C17', 'C18', 'C19') {
            if ($script:Killed) { break }
            "-- $n"
            & $cases[$n][1]
            Step "close the documents of $n" { while ($Word.Documents.Count -gt 0) { $Word.Documents.Item(1).Close(0) }; 'ok' }
        } })
    K1 = @('Hidden text: the hanging document, then paragraph 2 and the empty paragraph after it made hidden', {
        $null = New-HangDoc 'see $y$ here'
        Step 'hide 2-5' { $Doc.Range(2, 5).Font.Hidden = $true; 'ok' }
        Step 'shown hidden text (read only)' { "ShowHidden $($Word.ActiveWindow.View.ShowHidden), ShowAll $($Word.ActiveWindow.View.ShowAll)" }
        Step 'hidden flags' { "paragraph 2 hidden $($Doc.Paragraphs.Item(2).Range.Font.Hidden), paragraph 3 hidden $($Doc.Paragraphs.Item(3).Range.Font.Hidden)" }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End) $(Show $_.Range)]" }) -join ' ' }
        Step 'MoveUntil walk' { $r = $Doc.Range(0, 0); $o = $FF; $out = @(); foreach ($n in 1..3) { [void]$r.MoveUntil([ref]$o); $q = $r.Start; $out += "$q[$(Show $Doc.Range($q, $q + 1))]"; $r.SetRange($q + 1, $q + 1) }; $out -join ' ' }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000
    })
    K2 = @('Hidden text: x<FF><CR> inserted in one call inside a hidden paragraph', {
        $null = New-Doc "a`rhid`rsee `$y`$ here"
        Step 'hide paragraph 2 and insert' { $Doc.Paragraphs.Item(2).Range.Font.Hidden = $true; $Doc.Range(4, 4).InsertAfter("x$FF`r"); "inserted hidden $($Doc.Range(4, 7).Font.Hidden): $(Show $Doc.Content)" }
        Step 'shown hidden text (read only)' { "ShowHidden $($Word.ActiveWindow.View.ShowHidden), ShowAll $($Word.ActiveWindow.View.ShowAll)" }
        Step 'hidden flags' { "paragraph 2 hidden $($Doc.Paragraphs.Item(2).Range.Font.Hidden), paragraph 3 hidden $($Doc.Paragraphs.Item(3).Range.Font.Hidden)" }
        Step 'paragraphs' { (@($Doc.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End) $(Show $_.Range)]" }) -join ' ' }
        Step 'MoveUntil walk' { $r = $Doc.Range(0, 0); $o = $FF; $out = @(); foreach ($n in 1..3) { [void]$r.MoveUntil([ref]$o); $q = $r.Start; $out += "$q[$(Show $Doc.Range($q, $q + 1))]"; $r.SetRange($q + 1, $q + 1) }; $out -join ' ' }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'Revisions.Count (hangs if the state is there)' { $Doc.Revisions.Count } 30000
    })
    S1 = @('Hanging text in a footnote: document Revisions.Count', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the footnote' { $n = $Doc.Footnotes.Add($Doc.Range(1, 1)); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Footnotes.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'Document.Revisions.Count' { $Doc.Revisions.Count } 30000 })
    S2 = @('Hanging text in a footnote: the footnote range Revisions.Count', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the footnote' { $n = $Doc.Footnotes.Add($Doc.Range(1, 1)); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Footnotes.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'story Revisions.Count' { $Story.Revisions.Count } 30000 })
    S3 = @('Hanging text in a footnote: convert $y$ in the main text', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the footnote' { $n = $Doc.Footnotes.Add($Doc.Range(1, 1)); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Footnotes.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'convert' { $Doc.Range(5, 8).Select(); "sel [$($Word.Selection.Text)] $(Invoke-Convert)" } 30000 })
    S4 = @('Hanging text in a footnote: convert $y$ in the footnote', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the footnote' { $n = $Doc.Footnotes.Add($Doc.Range(1, 1)); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Footnotes.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'convert' { $i = $Story.Text.IndexOf('$y$'); $r = $Story.Duplicate; $r.SetRange($Story.Start + $i, $Story.Start + $i + 3); $r.Select(); "sel [$($Word.Selection.Text)] $(Invoke-Convert)" } 30000 })
    S5 = @('Hanging text in a endnote: document Revisions.Count', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the endnote' { $n = $Doc.Endnotes.Add($Doc.Range(1, 1)); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Endnotes.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'Document.Revisions.Count' { $Doc.Revisions.Count } 30000 })
    S6 = @('Hanging text in a endnote: the endnote range Revisions.Count', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the endnote' { $n = $Doc.Endnotes.Add($Doc.Range(1, 1)); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Endnotes.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'story Revisions.Count' { $Story.Revisions.Count } 30000 })
    S7 = @('Hanging text in a endnote: convert $y$ in the main text', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the endnote' { $n = $Doc.Endnotes.Add($Doc.Range(1, 1)); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Endnotes.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'convert' { $Doc.Range(5, 8).Select(); "sel [$($Word.Selection.Text)] $(Invoke-Convert)" } 30000 })
    S8 = @('Hanging text in a endnote: convert $y$ in the endnote', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the endnote' { $n = $Doc.Endnotes.Add($Doc.Range(1, 1)); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Endnotes.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'convert' { $i = $Story.Text.IndexOf('$y$'); $r = $Story.Duplicate; $r.SetRange($Story.Start + $i, $Story.Start + $i + 3); $r.Select(); "sel [$($Word.Selection.Text)] $(Invoke-Convert)" } 30000 })
    S9 = @('Hanging text in a comment: document Revisions.Count', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the comment' { $n = $Doc.Comments.Add($Doc.Range(0, 1), 'c'); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Comments.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'Document.Revisions.Count' { $Doc.Revisions.Count } 30000 })
    S10 = @('Hanging text in a comment: the comment range Revisions.Count', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the comment' { $n = $Doc.Comments.Add($Doc.Range(0, 1), 'c'); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Comments.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'story Revisions.Count' { $Story.Revisions.Count } 30000 })
    S11 = @('Hanging text in a comment: convert $y$ in the main text', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the comment' { $n = $Doc.Comments.Add($Doc.Range(0, 1), 'c'); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Comments.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'HasUnstablePageBreak' { $Target.GetMethod('HasUnstablePageBreak', $BF).Invoke($null, @($Doc.psobject.BaseObject)) }
        Step 'convert' { $Doc.Range(5, 8).Select(); "sel [$($Word.Selection.Text)] $(Invoke-Convert)" } 30000 })
    S12 = @('Hanging text in a comment: convert $y$ in the comment', {
        $null = New-Doc "main see `$y`$ here"
        Step 'write the comment' { $n = $Doc.Comments.Add($Doc.Range(0, 1), 'c'); $n.Range.Text = "n`rx$FF`rsee `$y`$ here"; $script:Story = $Doc.Comments.Item(1).Range; "[$(Show $Story)] paragraphs $($Story.Paragraphs.Count): $((@($Story.Paragraphs) | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')" }
        Step 'convert' { $i = $Story.Text.IndexOf('$y$'); $r = $Story.Duplicate; $r.SetRange($Story.Start + $i, $Story.Start + $i + 3); $r.Select(); "sel [$($Word.Selection.Text)] $(Invoke-Convert)" } 30000 })
}

if ($Single) {
    $script:Killed = $false
    "== $Single $($cases[$Single][0])"
    Start-Probe $Bin | Out-Null
    Set-Content -Path (Join-Path $work "word-$Single.pid") -Value $WordProcess.Id
    try { & $cases[$Single][1] }
    catch { "  CASE ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
    finally {
        if (-not $script:Killed -and -not $WordProcess.HasExited) {
            [CommandWatchdog]::Arm($WordProcess.Id, 30000)
            try { Stop-Probe | Out-Null } catch { "  stop error: $($_.Exception.Message)" } finally { [CommandWatchdog]::Disarm() }
        }
        if (-not $WordProcess.WaitForExit(30000)) { $WordProcess.Kill() }
    }
    exit 0
}

if (Test-Path $work) { Remove-Item -Recurse -Force $work }
$null = New-Item -ItemType Directory $work
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name" } }
foreach ($name in $Case) {
    $out = Join-Path $work "out-$name.txt"
    $child = Start-Process powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Bin', "`"$Bin`"", '-Single', $name) `
        -RedirectStandardOutput $out -RedirectStandardError "$out.err" -NoNewWindow -PassThru
    if (-not $child.WaitForExit(180000)) {
        $child.Kill(); [void]$child.WaitForExit(10000)
        $pidFile = Join-Path $work "word-$name.pid"
        if (Test-Path $pidFile) { try { Stop-Process -Id ([int](Get-Content $pidFile)) -Force -ErrorAction Stop } catch { } }
        "  CASE TIMEOUT: $name did not finish within 180 s"
    }
    Get-Content $out
    if ((Test-Path "$out.err") -and (Get-Item "$out.err").Length) { Get-Content "$out.err" | Select-Object -First 5 | ForEach-Object { "  stderr: $_" } }
    Start-Sleep -Seconds 2
}
'done'
