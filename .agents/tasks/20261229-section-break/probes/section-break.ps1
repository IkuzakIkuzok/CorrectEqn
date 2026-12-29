# Word probe for task 20261229-section-break: converting, pasting and inserting from the editor over a paragraph
# that ends in a section break, and the related cases (caret, interior break, other break types, replacement of an
# equation, Track Changes, save and reopen, editing afterwards).
#
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this script> -Bin <folder with CorrectEqn.dll> -Work <folder>
param([Parameter(Mandatory = $true)][string]$Bin, [Parameter(Mandatory = $true)][string]$Work, [string[]]$Only = @())
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'WordProbe.ps1')
# powershell -File passes "-Only S1,S2" as one string.
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })
New-Item -ItemType Directory -Force $Work | Out-Null
$Work = (Resolve-Path $Work).Path

# Two sections: the first paragraph holds $Text and ends with a break of type $Type (2 next page, 3 continuous,
# 4 even page); section 1 is landscape with header H1, section 2 is portrait with header H2.
function New-Sections([string]$Text, [int]$Type = 2) {
    [void](New-Doc $Text)
    $Doc.Range($Text.Length, $Text.Length).InsertBreak($Type)
    $Doc.Range($Doc.Content.End - 1, $Doc.Content.End - 1).InsertAfter('second')
    $Doc.Sections.Item(1).PageSetup.Orientation = 1
    $Doc.Sections.Item(1).Headers.Item(1).Range.Text = 'H1'
    $Doc.Sections.Item(2).Headers.Item(1).LinkToPrevious = $false
    $Doc.Sections.Item(2).Headers.Item(1).Range.Text = 'H2'
}
function Select-Range([int]$Start, [int]$End) { $Doc.Range($Start, $End).Select(); "selected $Start-$End [$(Show $Word.Selection.Range)]" }
function First-End { $Doc.Paragraphs.Item(1).Range.End }
function Show-Break {
    $p = $Doc.Paragraphs.Item(1).Range
    $last = $Doc.Range($p.End - 1, $p.End)
    "first paragraph $($p.Start)-$($p.End), last char code $([int][char]$last.Text), section 1 ends $($Doc.Sections.Item(1).Range.End)"
}
function Undo-Check([string]$Before) {
    [void]$Doc.Undo(1)
    "undo once restores: $((Get-Fingerprint) -eq $Before)"
}
function Run([string]$Name, [scriptblock]$Body) {
    if ($Only.Count -and -not ($Only | Where-Object { $Name -like "$_*" })) { return }
    Invoke-Case $Name $Body
}

Start-Probe $Bin
try {
    Run 'S1 convert display, whole paragraph with break' {
        New-Sections '$$x^2$$'; Show-Break; Get-Sections; $before = Get-Fingerprint
        Select-Range 0 (First-End); Invoke-Convert; Get-State; Get-Sections; Undo-Check $before }
    Run 'S2 convert inline, $ to break' {
        New-Sections 'see $x^2$'; $before = Get-Fingerprint
        Select-Range 4 (First-End); Invoke-Convert; Get-State; Get-Sections; Undo-Check $before }
    Run 'S3 convert display, text only (control)' {
        New-Sections '$$x^2$$'; Select-Range 0 ((First-End) - 1); Invoke-Convert; Get-State; Get-Sections }
    Run 'S4 convert ordinary paragraph mark (control)' {
        [void](New-Doc "`$`$x^2`$`$`rsecond"); Select-Range 0 $Doc.Paragraphs.Item(1).Range.End; Invoke-Convert; Get-State }
    Run 'S5 paste display over whole paragraph' {
        New-Sections 'abc'; $before = Get-Fingerprint
        Select-Range 0 (First-End); Invoke-Paste '$$x^2$$'; Get-State; Get-Sections; Undo-Check $before }
    Run 'S6 paste inline over whole paragraph' {
        New-Sections 'abc'; Select-Range 0 (First-End); Invoke-Paste '$x$'; Get-State; Get-Sections }
    Run 'S7 paste body (no $) over whole paragraph' {
        New-Sections 'abc'; Select-Range 0 (First-End); Invoke-Paste 'x^2'; Get-State; Get-Sections }
    Run 'S8 editor insert over whole paragraph' {
        New-Sections 'abc'; Select-Range 0 (First-End); Invoke-EditorInsert 'x^2'; Get-State; Get-Sections }
    Run 'S9 paste display at caret in empty paragraph with break' {
        New-Sections ''; Show-Break; Select-Range 0 0; Invoke-Paste '$$x^2$$'; Get-State; Get-Sections }
    Run 'S10 paste inline at caret before break' {
        New-Sections 'abc'; Select-Range 3 3; Invoke-Paste '$x$'; Get-State; Get-Sections }
    Run 'S11 paste display at caret before break' {
        New-Sections 'abc'; Select-Range 3 3; Invoke-Paste '$$x^2$$'; Get-State; Get-Sections }
    Run 'S12 convert at caret, display' {
        New-Sections '$$x^2$$'; Select-Range 3 3; Invoke-Convert; Get-State; Get-Sections }
    Run 'S13 continuous break' {
        New-Sections '$$x^2$$' 3; Show-Break; Get-Sections; Select-Range 0 (First-End); Invoke-Convert; Get-State; Get-Sections }
    Run 'S14 even page break' {
        New-Sections '$$x^2$$' 4; Get-Sections; Select-Range 0 (First-End); Invoke-Convert; Get-State; Get-Sections }
    Run 'S15 only the break selected' {
        New-Sections '$$x^2$$'; Select-Range ((First-End) - 1) (First-End); Invoke-Convert; Get-State; Get-Sections }
    Run 'S16 selection across the break (convert)' {
        New-Sections 'x'; Select-Range 0 $Doc.Content.End; "sections in range: $($Word.Selection.Range.Sections.Count)"; Invoke-Convert; Get-State; Get-Sections }
    Run 'S17 selection across the break (paste)' {
        New-Sections 'abc'; Select-Range 0 ((First-End) + 3); "sections in range: $($Word.Selection.Range.Sections.Count)"; Invoke-Paste 'x'; Get-State; Get-Sections }
    Run 'S18 sections count of a range ending at the break' {
        New-Sections 'abc'
        foreach ($e in @(2, 3, 4)) { "range 0-$e sections $($Doc.Range(0, $e).Sections.Count) text [$(Show $Doc.Range(0, $e))]" }
        "last char paragraph end $($Doc.Range(3, 4).Paragraphs.Item(1).Range.End)" }
    Run 'S19 manual page break at paragraph end (control)' {
        [void](New-Doc 'abc'); $Doc.Range(3, 3).InsertBreak(7); $Doc.Range($Doc.Content.End - 1, $Doc.Content.End - 1).InsertAfter('second')
        "paras=$($Doc.Paragraphs.Count) text=[$(Show $Doc.Content)]"
        $p = $Doc.Paragraphs.Item(1).Range; "first paragraph $($p.Start)-$($p.End) [$(Show $p)]"
        Select-Range 0 3; Invoke-Paste '$$x^2$$'; Get-State; Get-Sections }
    Run 'S20 replace a display equation in the paragraph (paste, paragraph selected)' {
        New-Sections '$$x^2$$'; Select-Range 0 ((First-End) - 1); Invoke-Convert; Get-Sections
        Select-Range 0 (First-End); Invoke-Paste '$$y^3$$'; Get-State; Get-Sections }
    Run 'S21 replace a display equation (paste, equation selected)' {
        New-Sections '$$x^2$$'; Select-Range 0 ((First-End) - 1); Invoke-Convert
        $e = $Doc.OMaths.Item(1).Range; Select-Range $e.Start $e.End; Invoke-Paste '$$y^3$$'; Get-State; Get-Sections }
    Run 'S22 replace a display equation from the editor' {
        New-Sections '$$x^2$$'; Select-Range 0 ((First-End) - 1); Invoke-Convert
        $e = $Doc.OMaths.Item(1).Range; Select-Range $e.Start $e.End
        $r = $Converter.GetMethod('InsertFromEditor', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, 'y^3', $true,
            $EditorCommand.GetMethod('ReadConditions', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject))))
        "editor replace returned $r, msg: [$(Get-Messages)]"; Get-State; Get-Sections }
    Run 'S23 tracked: convert display, whole paragraph' {
        New-Sections '$$x^2$$'; $Doc.TrackRevisions = $true; Select-Range 0 (First-End); Invoke-Convert; Get-State; Get-Sections
        "revisions $($Doc.Revisions.Count)"; $Doc.Revisions.AcceptAll(); Get-State; Get-Sections }
    Run 'S24 tracked: paste inline over whole paragraph' {
        New-Sections 'abc'; $Doc.TrackRevisions = $true; Select-Range 0 (First-End); Invoke-Paste '$x$'; Get-State; Get-Sections
        $Doc.Revisions.AcceptAll(); Get-State; Get-Sections }
    Run 'S25 save, reopen, edit after display' {
        New-Sections '$$x^2$$'; Select-Range 0 (First-End); Invoke-Convert; Get-State
        $path = Join-Path $Work 's25.docx'; $Doc.SaveAs2([string]$path, 16); $Doc.Close([ref]0)
        $script:Doc = $Word.Documents.Open($path); Get-State; Get-Sections
        $e = $Doc.OMaths.Item(1).Range; $Doc.Range($e.End, $e.End).Select()
        "after equation: sel=$($Word.Selection.Start) next char code $([int][char]$Doc.Range($e.End, $e.End + 1).Text)"
        $Word.Selection.TypeText('t'); Get-State; Get-Sections
        $Word.Selection.TypeBackspace(); Get-State; Get-Sections
        $Word.Selection.TypeBackspace(); Get-State; Get-Sections }
    Run 'S26 save, reopen, edit after inline' {
        New-Sections 'see $x^2$'; Select-Range 4 (First-End); Invoke-Convert; Get-State
        $path = Join-Path $Work 's26.docx'; $Doc.SaveAs2([string]$path, 16); $Doc.Close([ref]0)
        $script:Doc = $Word.Documents.Open($path); Get-State; Get-Sections
        $Doc.Range((First-End) - 1, (First-End) - 1).Select(); $Word.Selection.TypeText(' t'); Get-State; Get-Sections }
    Run 'S27 editor opening on a selection across the break' {
        New-Sections 'abc'; Select-Range 0 ((First-End) + 3)
        $m = $Target.GetMethod('CheckEditorTarget', $BF); $args2 = [object[]]@($Word.Selection.Range.Duplicate, $null)
        "refusal: [$($m.Invoke($null, $args2))]" }
    Run 'S28 editor opening on a whole paragraph with break' {
        New-Sections 'abc'; Select-Range 0 (First-End)
        $m = $Target.GetMethod('CheckEditorTarget', $BF); $args2 = [object[]]@($Word.Selection.Range.Duplicate, $null)
        "refusal: [$($m.Invoke($null, $args2))]" }
    Run 'S29 paste \TeX over whole paragraph' {
        New-Sections 'abc'; Select-Range 0 (First-End); Invoke-Paste '\TeX'; Get-State; Get-Sections }
    Run 'S30 convert \TeX, whole paragraph with break' {
        New-Sections '\TeX'; Select-Range 0 (First-End); Invoke-Convert; Get-State; Get-Sections }
    Run 'S31 paste reference over whole paragraph' {
        New-Sections 'abc'; $Doc.Range(0, 0).InsertParagraphBefore(); $Doc.Range(0, 0).Select()
        Invoke-Paste '\begin{equation}a\label{eq:a}\end{equation}'; Get-Sections
        $p = $Doc.Paragraphs.Item(2).Range; Select-Range $p.Start $p.End; Invoke-Paste '\ref{eq:a}'; Get-State; Get-Sections }
    Run 'S32 header story: selection Sections count' {
        New-Sections 'abc'; $h = $Doc.Sections.Item(2).Headers.Item(1).Range; $h.Text = '$x$ head'
        $r = $h.Duplicate; $r.SetRange($h.Start, $h.End); "header range sections $($r.Sections.Count)"
        $f = $Doc.Footnotes.Add($Doc.Range(1, 1)); $f.Range.Text = 'note'; "footnote range sections $($f.Range.Sections.Count)" }
    Run 'S33 editor opening on a display equation paragraph with break' {
        New-Sections '$$x^2$$'; Select-Range 0 ((First-End) - 1); Invoke-Convert; Get-Sections
        Select-Range 0 (First-End)
        $m = $Target.GetMethod('CheckEditorTarget', $BF); $args2 = [object[]]@($Word.Selection.Range.Duplicate, $null)
        $refusal = $m.Invoke($null, $args2)
        "refusal: [$refusal] equation: [$(if ($args2[1]) { "$($args2[1].Range.Start)-$($args2[1].Range.End) type $($args2[1].Type)" })]" }
    Run 'S34 editor opening on a display equation paragraph with ordinary mark (control)' {
        [void](New-Doc "`$`$x^2`$`$`rsecond"); Select-Range 0 7; Invoke-Convert
        $p = $Doc.Paragraphs.Item(1).Range; Select-Range $p.Start $p.End
        $m = $Target.GetMethod('CheckEditorTarget', $BF); $args2 = [object[]]@($Word.Selection.Range.Duplicate, $null)
        $refusal = $m.Invoke($null, $args2)
        "refusal: [$refusal] equation: [$(if ($args2[1]) { "$($args2[1].Range.Start)-$($args2[1].Range.End)" })]" }
    Run 'S35 Ctrl+Home then Ctrl+Shift+Down (Selection.HomeKey 6, MoveDown 4 1 1)' {
        New-Sections '$$x^2$$'; [void]$Word.Selection.HomeKey(6); [void]$Word.Selection.MoveDown(4, 1, 1)
        "selection $($Word.Selection.Start)-$($Word.Selection.End) [$(Show $Word.Selection.Range)]"
        Invoke-Convert; Get-State; Get-Sections }
    # S36-S41: manual page breaks (not to be trimmed) and continuous section breaks (to be kept).
    Run 'S36 page break typed into the text: convert text and break' {
        [void](New-Doc ('$$x^2$$' + [char]12 + 'second')); Show-Break; "paras=$($Doc.Paragraphs.Count) sections=$($Doc.Sections.Count) text=[$(Show $Doc.Content)]"
        Select-Range 0 8; Invoke-Convert; Get-State; Get-Sections }
    Run 'S37 page break typed into the text: paste inline over text and break' {
        [void](New-Doc ('abc' + [char]12 + 'second')); Select-Range 0 4; Invoke-Paste '$y$'; Get-State; Get-Sections }
    Run 'S38 page break paragraph (InsertBreak 7): selection ending with the break character' {
        [void](New-Doc '$$x^2$$'); $Doc.Range(7, 7).InsertBreak(7); $Doc.Range($Doc.Content.End - 1, $Doc.Content.End - 1).InsertAfter('second')
        "paras=$($Doc.Paragraphs.Count) text=[$(Show $Doc.Content)]"
        foreach ($p in @($Doc.Paragraphs)) { "  paragraph $($p.Range.Start)-$($p.Range.End) [$(Show $p.Range)]" }
        $f = $Doc.Paragraphs.Item(2).Range.Start; Select-Range 0 ($f + 1); Invoke-Convert; Get-State; Get-Sections }
    Run 'S39 page break paragraph: whole first paragraph and the page break paragraph' {
        [void](New-Doc '$$x^2$$'); $Doc.Range(7, 7).InsertBreak(7); $Doc.Range($Doc.Content.End - 1, $Doc.Content.End - 1).InsertAfter('second')
        Select-Range 0 $Doc.Paragraphs.Item(2).Range.End; Invoke-Convert; Get-State; Get-Sections }
    Run 'S40 continuous break as InsertBreak(3) gives it' {
        [void](New-Doc '$$x^2$$'); $Doc.Range(7, 7).InsertBreak(3); $Doc.Range($Doc.Content.End - 1, $Doc.Content.End - 1).InsertAfter('second')
        Show-Break; Get-Sections; foreach ($s in @($Doc.Sections)) { "  start=$($s.PageSetup.SectionStart) left=$($s.PageSetup.LeftMargin)" } }
    Run 'S41 continuous section, start set to 0, convert with the break, undo, save and reopen' {
        [void](New-Doc '$$x^2$$'); $Doc.Range(7, 7).InsertBreak(3); $Doc.Range($Doc.Content.End - 1, $Doc.Content.End - 1).InsertAfter('second')
        $Doc.Sections.Item(2).PageSetup.SectionStart = 0
        $Doc.Sections.Item(1).PageSetup.LeftMargin = 144
        $Doc.Sections.Item(1).Headers.Item(1).Range.Text = 'H1'
        $Doc.Sections.Item(2).Headers.Item(1).LinkToPrevious = $false
        $Doc.Sections.Item(2).Headers.Item(1).Range.Text = 'H2'
        $show = { Get-Sections; foreach ($s in @($Doc.Sections)) { "  start=$($s.PageSetup.SectionStart) left=$($s.PageSetup.LeftMargin)" } }
        & $show; $before = Get-Fingerprint
        Select-Range 0 (First-End); Invoke-Convert; Get-State; & $show
        Undo-Check $before; [void]$Doc.Redo(1); Get-State; & $show
        $path = Join-Path $Work 's41.docx'; $Doc.SaveAs2([string]$path, 16); $Doc.Close([ref]0)
        $script:Doc = $Word.Documents.Open($path); Get-State; & $show }
}
finally { Stop-Probe }
