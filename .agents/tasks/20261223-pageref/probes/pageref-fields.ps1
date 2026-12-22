# Probe (hidden Word through tools/harness; build with -p:EnableTestAutomation=true; Word must not be running):
# PAGEREF fields to a CorrectEqn equation label, inserted as the add-in inserts its REF fields (a one-character
# placeholder replaced by Fields.Add with an empty field type and the code without its outer spaces, then Update),
# in the main text, a footnote, a comment, the primary header and a text box. Reads each field's type, exact code,
# result and the result's bold format (the placeholder is bold in the main text); updates them after the equation
# moves to a later page; after a lower-case roman page number format; saves, closes and reopens; types after a
# field; inserts one with Track Changes on (then accepts it); and times updating 200 PAGEREF fields against 200 REF fields. One progress line per step.
param([string]$ResultFile = 'result-pageref-fields.txt')
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$out = New-Object System.Collections.Generic.List[string]
$clock = [Diagnostics.Stopwatch]::StartNew()
function Note([string]$line) { $line = ('{0,6:N1}s {1}' -f $clock.Elapsed.TotalSeconds, $line); $out.Add($line); Write-Output $line }
$code = 'PAGEREF CEq_eq_ca \h \* CHARFORMAT'
function Add-PageRef($story, [int]$at, [bool]$bold = $false) {
    $range = $story.Duplicate; $range.SetRange($at, $at)
    $range.Text = 'X'
    $placeholder = $story.Duplicate; $placeholder.SetRange($at, $at + 1)
    if ($bold) { $placeholder.Font.Bold = 1 }
    $field = $placeholder.Fields.Add($placeholder, -1, $code, $false)
    $field.Update()
    return $field
}
function Describe($field) {
    "type $($field.Type), code [$($field.Code.Text)], result [$($field.Result.Text)], bold $($field.Result.Font.Bold), result OMaths $($field.Result.OMaths.Count)"
}
function Describe-All($doc) {
    foreach ($story in $doc.StoryRanges) {
        for ($s = $story; $null -ne $s; $s = $s.NextStoryRange) {
            foreach ($f in $s.Fields) { if ($f.Type -eq 37) { Note "  story $($s.StoryType): $(Describe $f)" } }
        }
    }
}
Start-ConversionHarness -Configuration Release
try {
    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = "see X here`rfiller`r\begin{equation}x\label{eq:a}\end{equation}`rafter"
    $pageBreak = $doc.Paragraphs.Item(3).Range; $pageBreak.SetRange($pageBreak.Start, $pageBreak.Start); $pageBreak.InsertBreak(7)
    $all = $doc.Content.Text
    $eqStart = $all.IndexOf('\begin'); $eqEnd = $all.IndexOf('\end{equation}') + '\end{equation}'.Length
    $messages = @(Invoke-Conversion $doc.Range($eqStart, $eqEnd))
    Note "equation converted: messages [$($messages -join ' | ')]; bookmarks $(@($doc.Bookmarks | ForEach-Object { $_.Name }) -join ',')"
    $bm = $doc.Bookmarks.Item('CEq_eq_ca')
    Note "bookmark on page $($bm.Range.Information(3)) (wdActiveEndPageNumber)"
    $main = $doc.Content
    $x = $doc.Content.Text.IndexOf('X')
    $doc.Range($x, $x + 1).Delete() | Out-Null
    $f = Add-PageRef $main $x $true
    Note "main text: $(Describe $f)"
    $doc.TrackRevisions = $true
    $end = $doc.Paragraphs.Item(1).Range.End - 1
    $f = Add-PageRef $main $end
    Note "main text with Track Changes on: $(Describe $f); revisions in paragraph 1: $(@($doc.Paragraphs.Item(1).Range.Revisions | ForEach-Object { "type $($_.Type) [$($_.Range.Text)]" }) -join '; ')"
    $doc.TrackRevisions = $false
    $doc.Revisions.AcceptAll()
    $note = $doc.Footnotes.Add($doc.Range(3, 3))
    $f = Add-PageRef $note.Range $note.Range.Start
    Note "footnote: $(Describe $f)"
    $comment = $doc.Comments.Add($doc.Range(0, 3), 'c')
    $f = Add-PageRef $comment.Range $comment.Range.Start
    Note "comment: $(Describe $f)"
    $header = $doc.Sections.Item(1).Headers.Item(1).Range
    $header.Text = 'h'
    $f = Add-PageRef $header $header.Start
    Note "header: $(Describe $f)"
    $shape = $doc.Shapes.AddTextbox(1, 100, 300, 200, 50, $doc.Range(0, 0))
    $tb = $shape.TextFrame.TextRange; $tb.Text = 't'
    $f = Add-PageRef $tb $tb.Start
    Note "text box: $(Describe $f)"

    $p2 = $doc.OMaths.Item(1).Range.Paragraphs.Item(1).Range; $p2.SetRange($p2.Start, $p2.Start); $p2.InsertBreak(7)
    Note "page break before the equation: bookmark on page $($doc.Bookmarks.Item('CEq_eq_ca').Range.Information(3)); results before update:"
    Describe-All $doc
    foreach ($story in $doc.StoryRanges) { for ($s = $story; $null -ne $s; $s = $s.NextStoryRange) { foreach ($ff in $s.Fields) { if ($ff.Type -eq 37) { [void]$ff.Update() } } } }
    Note "after Field.Update on each:"
    Describe-All $doc

    $doc.Sections.Item(1).Headers.Item(1).PageNumbers.NumberStyle = 2  # wdPageNumberStyleLowercaseRoman
    foreach ($story in $doc.StoryRanges) { for ($s = $story; $null -ne $s; $s = $s.NextStoryRange) { foreach ($ff in $s.Fields) { if ($ff.Type -eq 37) { [void]$ff.Update() } } } }
    Note "lower-case roman page numbers, after update:"
    Describe-All $doc

    $path = Join-Path $env:TEMP ('pageref-probe-' + [guid]::NewGuid().ToString('N') + '.docx')
    $doc.SaveAs2([string]$path); $doc.Close([ref]0)
    $doc = $script:HarnessWord.Documents.Open([string]$path)
    Note "reopened:"
    Describe-All $doc
    $first = $null; foreach ($ff in $doc.Content.Fields) { if ($ff.Type -eq 37) { $first = $ff; break } }
    $doc.Range($first.Result.End + 1, $first.Result.End + 1).Select()
    $script:HarnessWord.Selection.TypeText('z')
    Note "typed z right after the main-text field end: paragraph [$(Format-StoryText $doc.Paragraphs.Item(1).Range.Text)], field result [$($first.Result.Text)], fields in paragraph $($doc.Paragraphs.Item(1).Range.Fields.Count)"
    $doc.Close([ref]0); Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue

    foreach ($kind in 'PAGEREF', 'REF') {
        $doc = $script:HarnessWord.Documents.Add()
        $doc.Content.Text = "\begin{equation}x\label{eq:a}\end{equation}`r" + ((1..200 | ForEach-Object { "r$_ X" }) -join "`r")
        $null = Invoke-Conversion $doc.Range(0, $doc.Content.Text.IndexOf('\end{equation}') + '\end{equation}'.Length)
        $c = if ($kind -eq 'PAGEREF') { $code } else { 'REF CEq_eq_ca \h \* CHARFORMAT' }
        for ($i = 200; $i -ge 1; $i--) {
            $r = $doc.Paragraphs.Item($i + 1).Range; $pos = $r.End - 2
            $ph = $doc.Range($pos, $pos + 1); [void]$ph.Fields.Add($ph, -1, $c, $false)
        }
        $watch = [Diagnostics.Stopwatch]::StartNew()
        foreach ($ff in $doc.Content.Fields) { if ($ff.Type -eq 37 -or $ff.Type -eq 3) { [void]$ff.Update() } }
        Note ("{0}: 200 fields updated one by one in {1:N0} ms; first result [{2}]" -f $kind, $watch.ElapsedMilliseconds, $doc.Paragraphs.Item(2).Range.Fields.Item(1).Result.Text)
        $doc.Close([ref]0)
    }
}
catch { Note "ERROR: $_" }
finally { Stop-ConversionHarness; $out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile) }
