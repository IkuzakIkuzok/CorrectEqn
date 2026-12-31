# Probe for issues #65-#68 (task 20261231-content-controls): content controls and the add-in's conversion, paste,
# editor insertion and Labels rows. Each case runs in a new document of one hidden Word through the add-in's own code
# (test automation build). Prints the document, controls and messages before and after each operation.
#   powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 1800 <this> -Configuration Release [-Case S1,K2]
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string[]]$Case = @(), [string]$Log = '')

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$TypeNames = @{ 0 = 'rich'; 1 = 'plain'; 2 = 'picture'; 3 = 'combo'; 4 = 'dropdown'; 6 = 'date'; 7 = 'group' }

function Show([string]$text) {
    if ($null -eq $text) { return '<null>' }
    return (Format-StoryText $text)
}
function New-Doc([string]$text) {
    $script:doc = $script:HarnessWord.Documents.Add()
    if ($text) { $script:doc.Content.Text = $text }
    return $script:doc
}
function Find-Range([string]$text) {
    $r = $script:doc.Content
    if (-not $r.Find.Execute($text)) { throw "not found: $text" }
    return $r
}
function Add-Control([int]$type, $range, [bool]$lockContents = $false, [bool]$lockControl = $false) {
    $c = $script:doc.ContentControls.Add($type, $range)
    if ($type -in 3, 4) { [void]$c.DropdownListEntries.Add('item') }
    if ($lockControl) { $c.LockContentControl = $true }
    if ($lockContents) { $c.LockContents = $true }
    return $c
}
# ContentControls.Add(7, range) fails with "the selection is not valid"; adding at the selection works (G1, G2).
function Add-Group($range) {
    $range.Select()
    return $script:HarnessWord.Selection.Range.ContentControls.Add(7)
}
function Controls {
    $items = foreach ($c in @($script:doc.ContentControls)) {
        "$($TypeNames[[int]$c.Type]) lockC=$($c.LockContents) lockCC=$($c.LockContentControl) [$($c.Range.Start)-$($c.Range.End)] '$(Show $c.Range.Text)'"
    }
    "controls=$($script:doc.ContentControls.Count) " + ($items -join ' | ')
}
function State {
    $maths = foreach ($m in @($script:doc.OMaths)) {
        $p = $m.Range.ParentContentControl
        "[$($m.Range.Start)-$($m.Range.End) type=$([int]$m.Type) parentCC=$(if ($p) { $TypeNames[[int]$p.Type] } else { 'none' })]"
    }
    "text=[$(Show $script:doc.Content.Text)] maths=$($script:doc.OMaths.Count) $($maths -join ' ') paras=$($script:doc.Paragraphs.Count)"
}
function Fingerprint { "$(Show $script:doc.Content.Text)|$($script:doc.OMaths.Count)|$(Controls)" }
function Positions($range) {
    $cells = for ($p = $range.Start; $p -lt $range.End; $p++) { "${p}:'$(Show $script:doc.Range($p, $p + 1).Text)'" }
    $cells -join ' '
}
function Selection-Info {
    $r = $script:HarnessWord.Selection.Range
    $p = $r.ParentContentControl
    "selection=$($r.Start)-$($r.End) parentCC=$(if ($p) { $TypeNames[[int]$p.Type] } else { 'none' }) rangeCC=$($r.ContentControls.Count)"
}
function Run-Op([scriptblock]$op) {
    $before = Fingerprint
    $messages = & $op
    "messages: $(if ($messages) { $messages -join ' || ' } else { '(none)' })"
    State
    Controls
    $after = Fingerprint
    "changed=$($before -ne $after)"
}
function Convert-Range($range) { Run-Op { Invoke-Conversion -Range $range } }
function Paste-Range($range, [string]$text) { Run-Op { Invoke-Paste -Range $range -Text $text } }
function Editor-Range($range, [string]$text, [bool]$replacing = $false) {
    Run-Op {
        $range.Select()
        $stray = @([CorrectEqnHarness.DialogWatcher]::Take() | ForEach-Object { "STRAY: $_" })
        $covers = $script:CoversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
        $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $replacing, $script:conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty)))
        $result = $script:InsertFromEditor.Invoke($null, $arguments)
        [void][CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
        $stray + @("result=$result") + @([CorrectEqnHarness.DialogWatcher]::Take())
    }
}
function Body {
    $xml = [xml]$script:doc.Content.WordOpenXML
    $ns = New-Object Xml.XmlNamespaceManager $xml.NameTable
    $ns.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
    $body = $xml.SelectSingleNode('//w:body', $ns)
    $text = $body.OuterXml -replace ' xmlns:\w+="[^"]*"', '' -replace '<w:rPr>.*?</w:rPr>', '' -replace '<w:sdtPr>.*?</w:sdtPr>', '<w:sdtPr/>' -replace '<w:sectPr.*?</w:sectPr>', ''
    "body: $text"
}
function Finish-Tracked([string]$end, [string]$id) {
    State; Controls
    if ($end -eq 'accept') { $script:doc.Revisions.AcceptAll() } else { $script:doc.Revisions.RejectAll() }
    "after $end all:"; State; Controls
    $k = @($script:doc.ContentControls | Where-Object { $_.ID -eq $id }).Count
    "original control present=$k revisions=$($script:doc.Revisions.Count)"
    foreach ($r in @($script:doc.Revisions)) { "  left revision type=$($r.Type) [$($r.Range.Start)-$($r.Range.End)] '$(Show $r.Range.Text)'" }
}
function After-Insertion {
    $sel = $script:HarnessWord.Selection
    $p = $sel.Range.ParentContentControl
    "caret $($sel.Start)-$($sel.End) parentCC=$(if ($p) { $TypeNames[[int]$p.Type] } else { 'none' })"
    $sel.TypeText('z'); 'typed z:'; State; Controls
    $sel.TypeBackspace(); 'backspace:'; State; Controls
    $sel.TypeBackspace(); 'backspace again:'; State; Controls; "caret $($sel.Start)-$($sel.End)"
}
function Rows($range) {
    $rows = $script:ReadRows.Invoke($null, [object[]]@($range))
    "rows=$(@($rows).Count)"
}
function Functions {
    $m = $script:doc.OMaths.Item(1)
    foreach ($f in @($m.Functions)) {
        $r = $f.Range
        "function type=$([int]$f.Type) range=$($r.Start)-$($r.End) text=[$(Show $r.Text)] rangeCC=$($r.ContentControls.Count) shapes=$($r.ShapeRange.Count)"
    }
}
function Caret-In([string]$text, [int]$offset) {
    $r = Find-Range $text
    $p = $r.Start + $offset
    return $script:doc.Range($p, $p)
}
function Display-Doc([string]$latex) {
    [void](New-Doc '')
    $script:doc.Range(0, 0).Select()
    $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $latex, $false, $script:conditionsConstructor.Invoke(@($true, [CorrectEqn.Core.Latex.LatexMacros]::Empty)))
    [void]$script:InsertFromEditor.Invoke($null, $arguments)
    [void][CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
    $taken = @([CorrectEqnHarness.DialogWatcher]::Take())
    if ($taken) { "setup messages: $($taken -join ' || ')" }
}

$cases = [ordered]@{
    # Structure: positions, text and collections around a control.
    S1 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Control 0 (Find-Range '$x+1$')); Controls; $p = $doc.Paragraphs.Item(1).Range
        "paragraph $($p.Start)-$($p.End) textLength=$($p.Text.Length) paragraphCC=$($p.ContentControls.Count)"; Positions $p }
    S2 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Group $doc.Paragraphs.Item(1).Range); Controls; $p = $doc.Paragraphs.Item(1).Range
        "paragraph $($p.Start)-$($p.End) textLength=$($p.Text.Length) paragraphCC=$($p.ContentControls.Count)"; Positions $doc.Content }
    S3 = { [void](New-Doc 'name see $x+1$ here'); [void](Add-Control 1 (Find-Range 'name')); Controls; $p = $doc.Paragraphs.Item(1).Range
        "paragraph $($p.Start)-$($p.End) textLength=$($p.Text.Length) paragraphCC=$($p.ContentControls.Count)"; Positions $p }
    S4 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Control 0 (Find-Range '$x+1$')); $r = $doc.Paragraphs.Item(1).Range; $r.SetRange(0, $r.End - 1); [void](Add-Control 0 $r); Controls
        $p = $doc.Paragraphs.Item(1).Range; "paragraph $($p.Start)-$($p.End) textLength=$($p.Text.Length) paragraphCC=$($p.ContentControls.Count)"; Positions $doc.Content }
    S5 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$')
        foreach ($p in ($c.Range.Start - 1), $c.Range.Start, $c.Range.End, ($c.Range.End + 1)) { $r = $doc.Range($p, $p); $pc = $r.ParentContentControl; "caret $p parentCC=$(if ($pc) { $TypeNames[[int]$pc.Type] } else { 'none' }) rangeCC=$($r.ContentControls.Count)" }
        foreach ($pair in @(@(3, 10), @(4, 9), @(5, 9), @(4, 8), @(3, 9))) { $r = $doc.Range($pair[0], $pair[1]); $pc = $r.ParentContentControl; "range $($pair[0])-$($pair[1]) text=[$(Show $r.Text)] parentCC=$(if ($pc) { $TypeNames[[int]$pc.Type] } else { 'none' }) rangeCC=$($r.ContentControls.Count)" } }

    G1 = { foreach ($t in 'one', 'two') { [void](New-Doc "see `$x+1`$ here`rnext")
            $targets = @{ one = $doc.Paragraphs.Item(1).Range; two = $doc.Range(0, 14) }
            try { $c = $doc.ContentControls.Add(7, $targets[$t]); "group on $t ok"; Controls; Positions $doc.Content } catch { "group on $t failed: $($_.Exception.Message)" }
            $doc.Close([ref]0); $script:doc = $null } }
    G2 = { [void](New-Doc 'see $x+1$ here'); $doc.Paragraphs.Item(1).Range.Select(); try { $script:HarnessWord.Selection.Range.ContentControls.Add(7) | Out-Null; 'selection group ok'; Controls; Positions $doc.Content } catch { "selection group failed: $($_.Exception.Message)" } }
    # Caret conversion (#66).
    K1 = { [void](New-Doc 'see $x+1$ here'); Convert-Range (Caret-In 'x+1' 1) }
    K2 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Control 0 (Find-Range '$x+1$')); Convert-Range (Caret-In 'x+1' 1) }
    K3 = { [void](New-Doc 'name see $x+1$ here'); [void](Add-Control 1 (Find-Range 'name')); Convert-Range (Caret-In 'x+1' 1) }
    K4 = { [void](New-Doc 'see $x+1$ here name'); [void](Add-Control 0 (Find-Range 'name')); Convert-Range (Caret-In 'x+1' 1) }
    K5 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Group $doc.Paragraphs.Item(1).Range); Convert-Range (Caret-In 'x+1' 1) }
    K6 = { [void](New-Doc "name`rsee `$x+1`$ here"); [void](Add-Control 0 (Find-Range 'name')); Convert-Range (Caret-In 'x+1' 1) }
    K7 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Control 0 (Find-Range '+1$ he')); Convert-Range (Caret-In 'x+1' 1) }
    K8 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Control 0 (Find-Range '$x+1$') $true); Convert-Range (Caret-In 'x+1' 1) }
    K9 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Control 1 (Find-Range '$x+1$')); Convert-Range (Caret-In 'x+1' 1) }
    K10 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Control 0 (Find-Range 'x+1')); Convert-Range (Caret-In 'x+1' 1) }
    K11 = { [void](New-Doc 'see $x+1$ here'); $r = Find-Range 'x+1'; $r.SetRange($r.Start + 1, $r.Start + 2); [void](Add-Control 0 $r); Convert-Range (Caret-In 'x+1' 0) }
    K12 = { [void](New-Doc 'see \ref{a} here'); [void](Add-Control 0 (Find-Range 'see')); Convert-Range (Caret-In 'ref' 1) }

    # Labels rows (#67).
    L1 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; Rows $doc.Paragraphs.Item(1).Range; Functions }
    L2 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); Controls; Positions $doc.Content; Rows $doc.Paragraphs.Item(1).Range; Functions }
    L3 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; [void](Add-Control 0 $doc.OMaths.Item(1).Range); Controls; Positions $doc.Content; Rows $doc.Paragraphs.Item(1).Range; Functions }
    L4 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; [void](Add-Group $doc.Paragraphs.Item(1).Range); Controls; Rows $doc.Paragraphs.Item(1).Range; Functions }
    L6 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); $rows = $ReadRows.Invoke($null, [object[]]@($doc.Paragraphs.Item(1).Range)); "rows=$(@($rows).Count)"
        if (@($rows).Count -eq 1) { $r = $RenameLabel.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, @($rows)[0], 'b')); "rename result=[$r]"; "bookmarks=$((@($doc.Bookmarks) | ForEach-Object { $_.Name }) -join ',')"; Controls; State } }
    L7 = { Display-Doc '\begin{equation}a\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); $rows = $ReadRows.Invoke($null, [object[]]@($doc.Paragraphs.Item(1).Range)); "rows=$(@($rows).Count)"
        if (@($rows).Count -eq 1) { $r = $AddLabel.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, @($rows)[0], 'c')); "add result=[$r]"; "bookmarks=$((@($doc.Bookmarks) | ForEach-Object { $_.Name }) -join ',')"; Controls; State } }
    L8 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range $true); $rows = $ReadRows.Invoke($null, [object[]]@($doc.Paragraphs.Item(1).Range)); "rows=$(@($rows).Count)"
        if (@($rows).Count -eq 1) { $r = $RenameLabel.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, @($rows)[0], 'b')); "rename result=[$r]"; "bookmarks=$((@($doc.Bookmarks) | ForEach-Object { $_.Name }) -join ',')"; Controls; State } }
    L5 = { Display-Doc '\begin{align}a\label{a}\\b\label{b}\end{align}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); Controls; Rows $doc.Paragraphs.Item(1).Range; Functions }

    # Selections covering a control's boundaries (#68).
    B0 = { [void](New-Doc 'x+1'); Convert-Range $doc.Paragraphs.Item(1).Range }
    B13 = { [void](New-Doc "x+1`rnext"); [void](Add-Control 0 (Find-Range 'x+1')); Convert-Range $doc.Paragraphs.Item(1).Range }
    B14 = { [void](New-Doc "x+1`rnext"); Convert-Range $doc.Paragraphs.Item(1).Range }
    B15 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 1 (Find-Range 'x+1'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    B16 = { [void](New-Doc 'see \TeX here'); $c = Add-Control 0 (Find-Range '\TeX'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    B17 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; $e = $doc.Content.End - 1; $doc.Range($e, $e).InsertAfter('see \ref{a} here'); $c = Add-Control 0 (Find-Range '\ref{a}'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    B1 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1')); $r = $doc.Paragraphs.Item(1).Range; $r.Select(); Selection-Info; Convert-Range $doc.Paragraphs.Item(1).Range }
    B2 = { [void](New-Doc 'x+1'); [void](Add-Control 1 (Find-Range 'x+1')); $r = $doc.Paragraphs.Item(1).Range; $r.Select(); Selection-Info; Convert-Range $doc.Paragraphs.Item(1).Range }
    B3 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $r = $doc.Range($c.Range.Start - 1, $c.Range.End + 1); $r.Select(); Selection-Info; Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    B4 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1')); $doc.Paragraphs.Item(1).Range.Select(); Selection-Info; $before = Fingerprint; $script:HarnessWord.Selection.TypeText('abc'); State; Controls }
    B5 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $doc.Range($c.Range.Start - 1, $c.Range.End + 1).Select(); Selection-Info; $script:HarnessWord.Selection.TypeText('abc'); State; Controls }
    B6 = { [void](New-Doc 'x+1'); $c = Add-Control 0 (Find-Range 'x+1'); Convert-Range $c.Range }
    B7 = { [void](New-Doc 'x+1'); $c = Add-Control 0 (Find-Range 'x+1'); $doc.Range(0, $c.Range.End + 1).Select(); Selection-Info; Convert-Range $doc.Range(0, $c.Range.End + 1) }
    B8 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); Controls; $m = $doc.OMaths.Item(1); "equation range $($m.Range.Start)-$($m.Range.End)"; Editor-Range $m.Range '\begin{equation}b\label{a}\end{equation}' $true }
    B9 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range $true); Controls; $m = $doc.OMaths.Item(1); Editor-Range $m.Range '\begin{equation}b\label{a}\end{equation}' $true }
    B10 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 0 (Find-Range 'x+1'); $doc.Range($c.Range.Start - 1, $c.Range.End + 1).Select(); Selection-Info; Paste-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$' }
    B11 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $r = $doc.Range(0, $c.Range.End + 1); Convert-Range $r }
    B12 = { [void](New-Doc 'x+1 y'); $c = Add-Control 0 (Find-Range 'x+1'); Convert-Range $doc.Paragraphs.Item(1).Range }

    # Display equations and controls: XML of the body and the equation's type.
    X1 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1')); [void](Convert-Range $doc.Paragraphs.Item(1).Range); State; Body }
    X2 = { Display-Doc '\begin{equation}a\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); State; Body }
    X3 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1')); [void](Convert-Range $doc.Paragraphs.Item(1).Range); try { $doc.OMaths.Item(1).Type = 0; 'type set' } catch { "type set failed: $($_.Exception.Message)" }; State; Controls; Body }
    X4 = { [void](New-Doc 'x+1'); Convert-Range $doc.Paragraphs.Item(1).Range | Out-Null; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); State; Controls; Body }
    X5 = { [void](New-Doc 'x+1'); Convert-Range $doc.Paragraphs.Item(1).Range | Out-Null; [void](Add-Control 0 $doc.OMaths.Item(1).Range); State; Controls; Body }
    X6 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1')); Body; [void](New-Doc 'y+1'); [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); Body }
    X7 = { [void](New-Doc 'x+1'); $c = Add-Control 0 (Find-Range 'x+1'); $c.Tag = 'tag1'; $c.Title = 'title1'; $id = $c.ID; [void](Convert-Range $doc.Paragraphs.Item(1).Range); State; Controls; $n = $doc.ContentControls.Item(1); "id same=$($n.ID -eq $id) tag=$($n.Tag) title=$($n.Title)"; Body; Rows $doc.Paragraphs.Item(1).Range }
    X8 = { [void](New-Doc "x+1`rnext"); $c = Add-Control 0 $doc.Paragraphs.Item(1).Range; $id = $c.ID; [void](Convert-Range $doc.Paragraphs.Item(1).Range); State; Controls; "id same=$($doc.ContentControls.Item(1).ID -eq $id)"; Body }
    X9 = { [void](New-Doc '\begin{equation}a\label{a}\end{equation}'); $c = Add-Control 0 (Find-Range '\begin{equation}a\label{a}\end{equation}'); [void](Convert-Range $doc.Paragraphs.Item(1).Range); State; Controls; Body; Rows $doc.Paragraphs.Item(1).Range }
    X10 = { [void](New-Doc 'x+1'); Convert-Range $doc.Paragraphs.Item(1).Range | Out-Null; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); $xml = $doc.Content.WordOpenXML; $doc.Close([ref]0)
        [void](New-Doc ''); $doc.Range(0, 0).InsertXML($xml); 'into empty doc:'; State; Controls; Body
        [void](New-Doc 'x+1'); $doc.Paragraphs.Item(1).Range.InsertXML($xml); 'over a paragraph:'; State; Controls; Body }
    X12 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1')); [void](Convert-Range $doc.Paragraphs.Item(1).Range); State; Editor-Range $doc.OMaths.Item(1).Range '\[x+1\]' $true; Body }
    X13 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1')); $c = $doc.ContentControls.Item(1); $doc.OMaths.Add($c.Range) | Out-Null; $m = $doc.OMaths.Item(1); "after OMaths.Add type=$([int]$m.Type)"; try { $m.BuildUp(); 'built' } catch { "build failed $($_.Exception.Message)" }; State; Body; try { $doc.OMaths.Item(1).Type = 0; 'type set' } catch { "type failed: $($_.Exception.Message)" }; State; Controls; Body }
    X14 = { [void](New-Doc "x+1`rnext"); $c = Add-Control 0 (Find-Range 'x+1'); $c.Tag = 'tag1'; $id = $c.ID; [void](Convert-Range $doc.Paragraphs.Item(1).Range); State; Controls; [void]$doc.Undo(1); 'after undo:'; State; Controls; "id same=$($doc.ContentControls.Item(1).ID -eq $id) tag=$($doc.ContentControls.Item(1).Tag)"; [void]$doc.Redo(1); 'after redo:'; State; Controls }
    X15 = { [void](New-Doc "x+1`rnext"); $c = Add-Control 0 (Find-Range 'x+1'); $c.Tag = 'tag1'; [void](Convert-Range $doc.Paragraphs.Item(1).Range); State; Controls
        $path = Join-Path $env:TEMP 'cc-x15.docx'; $doc.SaveAs2([string]$path, 16); $doc.Close([ref]0); $script:doc = $script:HarnessWord.Documents.Open($path); 'reopened:'; State; Controls; Body
        $m = $doc.OMaths.Item(1); $end = $m.Range.End; "math $($m.Range.Start)-$end"; Positions $doc.Range(0, $doc.Paragraphs.Item(1).Range.End)
        $inner = $doc.Range(4, 4); $inner.Select(); $script:HarnessWord.Selection.TypeText('+y'); 'typed +y at 4:'; State; Controls; Body
        $script:HarnessWord.Selection.TypeBackspace(); 'backspace:'; State; Controls
        $doc.Range(0, 0).Select(); $moves = for ($i = 0; $i -lt 8; $i++) { [void]$script:HarnessWord.Selection.MoveRight(1, 1); $script:HarnessWord.Selection.Start }; "caret moves: $($moves -join ',')"
        $doc.Saved = $true; $doc.Close([ref]0); $script:doc = $null; Remove-Item -LiteralPath $path }
    X16 = { foreach ($variant in 'paragraph', 'math', 'numbered') {
            if ($variant -eq 'numbered') { Display-Doc '\begin{equation}a\label{a}\end{equation}' } else { [void](New-Doc 'x+1'); Convert-Range $doc.Paragraphs.Item(1).Range | Out-Null }
            if ($variant -eq 'math') { [void](Add-Control 0 $doc.OMaths.Item(1).Range) } else { [void](Add-Control 0 $doc.Paragraphs.Item(1).Range) }
            "${variant}:"; State
            $path = Join-Path $env:TEMP "cc-x16-$variant.docx"; $doc.SaveAs2([string]$path, 16); $doc.Close([ref]0); $script:doc = $null
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $zip = [IO.Compression.ZipFile]::OpenRead($path); try { $reader = New-Object IO.StreamReader($zip.GetEntry('word/document.xml').Open()); $xml = $reader.ReadToEnd(); $reader.Close() } finally { $zip.Dispose() }
            "saved has oMathPara=$($xml.Contains('m:oMathPara')) sdt=$($xml.Contains('w:sdt>'))"
            $script:doc = $script:HarnessWord.Documents.Open($path); 'reopened:'; State; if ($variant -eq 'numbered') { Rows $doc.Paragraphs.Item(1).Range }
            $doc.Close([ref]0); $script:doc = $null; Remove-Item -LiteralPath $path } }
    X17 = { foreach ($latex in 'x+1', '\begin{equation}a\label{a}\end{equation}') {
            [void](New-Doc "before`r$latex`rafter"); $r = $doc.Range(0, $doc.Paragraphs.Item(3).Range.End - 1); [void](Add-Control 0 $r); Controls
            [void](Convert-Range $doc.Paragraphs.Item(2).Range); State; Controls; Rows $doc.Paragraphs.Item(2).Range
            $path = Join-Path $env:TEMP 'cc-x17.docx'; $doc.SaveAs2([string]$path, 16); $doc.Close([ref]0)
            $script:doc = $script:HarnessWord.Documents.Open($path); 'reopened:'; State; Controls; Rows $doc.Paragraphs.Item(2).Range
            $doc.Close([ref]0); $script:doc = $null; Remove-Item -LiteralPath $path } }
    # Other stories and places.
    F1 = { [void](New-Doc 'body'); $fn = $doc.Footnotes.Add($doc.Range(4, 4)); $fn.Range.Text = 'see x+1 here'; $r = $fn.Range.Duplicate; [void]$r.Find.Execute('x+1'); $c = $doc.ContentControls.Add(0, $r)
        "control [$($c.Range.Start)-$($c.Range.End)] story=$($c.Range.StoryType)"; $t = $fn.Range.Duplicate; $t.SetRange($c.Range.Start - 1, $c.Range.End + 1)
        $m = Invoke-Paste -Range $t -Text '$y$'; "messages: $(if ($m) { $m -join ' || ' } else { '(none)' })"; "footnote=[$(Show $fn.Range.Text)] maths=$($fn.Range.OMaths.Count) controls=$($fn.Range.ContentControls.Count)"
        if ($fn.Range.ContentControls.Count) { $k = $fn.Range.ContentControls.Item(1); "control [$($k.Range.Start)-$($k.Range.End)] '$(Show $k.Range.Text)' maths in control=$($k.Range.OMaths.Count)" } }
    F2 = { [void](New-Doc ''); $t = $doc.Tables.Add($doc.Range(0, 0), 1, 2); $cell = $t.Cell(1, 1).Range; $cell.Text = 'x+1'; $cell = $t.Cell(1, 1).Range; $r = $doc.Range($cell.Start, $cell.End - 1); $c = Add-Control 0 $r; Controls
        $cell = $t.Cell(1, 1).Range; "cell $($cell.Start)-$($cell.End)"; Convert-Range $doc.Range($cell.Start, $cell.End - 1) }
    F3 = { [void](New-Doc ''); $t = $doc.Tables.Add($doc.Range(0, 0), 1, 2); $cell = $t.Cell(1, 1).Range; $cell.Text = 'see $x+1$ here'; $c = Add-Control 0 (Find-Range '$x+1$'); Convert-Range (Caret-In 'x+1' 1); Paste-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$' }
    # Refusals (#65).
    E15 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 0 (Find-Range 'x+1') $false $true; Paste-Range $doc.Range(0, $c.Range.End + 1) '$y$' }
    E16 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$') $false $true; Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    E17 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $c.Tag = 't'; $id = $c.ID; Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1); [void]$doc.Undo(1); 'after one undo:'; State; Controls; if ($doc.ContentControls.Count) { "id same=$($doc.ContentControls.Item(1).ID -eq $id)" } }
    E18 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 0 (Find-Range 'x+1'); $id = $c.ID; Paste-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$'; [void]$doc.Undo(1); 'after one undo:'; State; Controls; if ($doc.ContentControls.Count) { "id same=$($doc.ContentControls.Item(1).ID -eq $id)" } }
    E19 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; $e = $doc.Content.End - 1; $doc.Range($e, $e).InsertAfter('see \ref{a} here'); $c = Add-Control 1 (Find-Range '\ref{a}'); Convert-Range $c.Range }
    # Second round (review): Word decides for every covered control; drop-down lists; undo after a refusal.
    R1 = { [void](New-Doc 'see \TeX here'); $c = Add-Control 1 (Find-Range '\TeX'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    R2 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; $e = $doc.Content.End - 1; $doc.Range($e, $e).InsertAfter('see \ref{a} here'); $c = Add-Control 1 (Find-Range '\ref{a}'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    R3 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; $e = $doc.Content.End - 1; $doc.Range($e, $e).InsertAfter('see \ref{a} here'); $c = Add-Control 0 (Find-Range '\ref{a}'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1); $k = $doc.ContentControls.Item(1); "control fields=$($k.Range.Fields.Count) text=[$(Show $k.Range.Text)]" }
    R4 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 1 (Find-Range 'x+1'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    R5 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 4 (Find-Range '$x+1$'); Convert-Range $c.Range }
    R6 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 4 (Find-Range '$x+1$'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    R7 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$') $true; Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    R8 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Group $doc.Paragraphs.Item(1).Range); Convert-Range $doc.Range(0, $doc.Paragraphs.Item(1).Range.End) }
    R9 = { [void](New-Doc 'x+1'); $c = Add-Control 1 (Find-Range 'x+1'); Convert-Range $doc.Paragraphs.Item(1).Range; [void]$doc.Undo(1); 'after one undo:'; State; Controls }
    R10 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 1 (Find-Range 'x+1'); Paste-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$'; [void]$doc.Undo(1); 'after one undo:'; State; Controls }
    R11 = { [void](New-Doc 'x+1'); $c = Add-Control 0 (Find-Range 'x+1'); Convert-Range $doc.Paragraphs.Item(1).Range; [void]$doc.Undo(1); 'after one undo:'; State; Controls }
    R12 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range $true); $m = $doc.OMaths.Item(1); Editor-Range $m.Range '\begin{equation}b\label{a}\end{equation}' $true; [void]$doc.Undo(1); 'after one undo:'; State; Controls }
    R13 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 1 (Find-Range '$x+1$'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
    # Third round (review 2): Track Changes, an empty control around a paragraph, properties after success.
    T1 = { foreach ($end in 'accept', 'reject') { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $c.Tag = 't'; $id = $c.ID; $doc.TrackRevisions = $true
            "-- $end"; Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1); "revisions=$($doc.Revisions.Count)"; Finish-Tracked $end $id } }
    T2 = { foreach ($end in 'accept', 'reject') { [void](New-Doc 'see x+1 here'); $c = Add-Control 0 (Find-Range 'x+1'); $id = $c.ID; $doc.TrackRevisions = $true
            "-- $end"; Paste-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$'; "revisions=$($doc.Revisions.Count)"; Finish-Tracked $end $id } }
    T3 = { foreach ($end in 'accept', 'reject') { Display-Doc '\begin{equation}a\label{a}\end{equation}'; $c = Add-Control 0 $doc.Paragraphs.Item(1).Range; $id = $c.ID; $doc.TrackRevisions = $true
            "-- $end"; Editor-Range $doc.OMaths.Item(1).Range '\begin{equation}b\label{a}\end{equation}' $true; "revisions=$($doc.Revisions.Count)"; Rows $doc.Paragraphs.Item(1).Range; Finish-Tracked $end $id; Rows $doc.Paragraphs.Item(1).Range } }
    T4 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1')); $doc.TrackRevisions = $true; Convert-Range $doc.Paragraphs.Item(1).Range; "revisions=$($doc.Revisions.Count)" }
    T5 = { foreach ($end in 'accept', 'reject') { Display-Doc '\begin{equation}a\label{a}\end{equation}'; $e = $doc.Content.End - 1; $doc.Range($e, $e).InsertAfter('see \ref{a} here'); $c = Add-Control 0 (Find-Range '\ref{a}'); $id = $c.ID; $doc.TrackRevisions = $true
            "-- $end"; Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1); "revisions=$($doc.Revisions.Count)"; Finish-Tracked $end $id } }
    T6 = { foreach ($end in 'accept', 'reject') { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $id = $c.ID; $doc.TrackRevisions = $true
            "-- $end"; Convert-Range (Caret-In 'x+1' 1); "revisions=$($doc.Revisions.Count)"; Finish-Tracked $end $id } }
    T7 = { foreach ($end in 'accept', 'reject') { Display-Doc '\begin{equation}a\end{equation}'; $c = Add-Control 0 $doc.Paragraphs.Item(1).Range; $id = $c.ID; $doc.TrackRevisions = $true
            "-- $end"; Editor-Range $doc.OMaths.Item(1).Range '\begin{equation}b\end{equation}' $true; "revisions=$($doc.Revisions.Count)"; Finish-Tracked $end $id; Rows $doc.Paragraphs.Item(1).Range } }
    T8 = { foreach ($end in 'accept', 'reject') { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $id = $c.ID; $doc.TrackRevisions = $true
            "-- $end (Word types Z over the contents)"; $c.Range.Select(); $script:HarnessWord.Selection.TypeText('Z'); "revisions=$($doc.Revisions.Count)"; Finish-Tracked $end $id } }
    T9 = { foreach ($end in 'accept', 'reject') { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $id = $c.ID; $doc.TrackRevisions = $true
            "-- $end (contents selected)"; Convert-Range $c.Range; "revisions=$($doc.Revisions.Count)"; Finish-Tracked $end $id } }
    T10 = { foreach ($end in 'accept', 'reject') { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $id = $c.ID; $doc.TrackRevisions = $true
            "-- $end (Word types Z over the control with its marks)"; $doc.Range($c.Range.Start - 1, $c.Range.End + 1).Select(); $script:HarnessWord.Selection.TypeText('Z'); "revisions=$($doc.Revisions.Count)"; Finish-Tracked $end $id } }
    T11 = { foreach ($end in 'accept', 'reject') { Display-Doc '\begin{equation}a\end{equation}'; $id = ''; $doc.TrackRevisions = $true
            "-- $end (no control)"; Editor-Range $doc.OMaths.Item(1).Range '\begin{equation}b\end{equation}' $true; "revisions=$($doc.Revisions.Count)"; Finish-Tracked $end $id; Rows $doc.Paragraphs.Item(1).Range } }
    # Fourth round (Q3 A): a covered control with Track Changes on is refused.
    Q1 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $doc.TrackRevisions = $true; Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1); "revisions=$($doc.Revisions.Count)"; [void]$doc.Undo(1); 'after one undo:'; "track=$($doc.TrackRevisions)"; Controls }
    Q2 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 0 (Find-Range 'x+1'); $doc.TrackRevisions = $true; Paste-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$'; "revisions=$($doc.Revisions.Count)" }
    Q3 = { Display-Doc '\begin{equation}a\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); $doc.TrackRevisions = $true; Editor-Range $doc.OMaths.Item(1).Range '\begin{equation}b\end{equation}' $true; "revisions=$($doc.Revisions.Count)" }
    Q4 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1')); $doc.TrackRevisions = $true; Convert-Range $doc.Paragraphs.Item(1).Range; "revisions=$($doc.Revisions.Count)" }
    Q5 = { [void](New-Doc 'see \TeX here'); $c = Add-Control 1 (Find-Range '\TeX'); $doc.TrackRevisions = $true; Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1); "revisions=$($doc.Revisions.Count)" }
    Q6 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 1 (Find-Range '$x+1$'); $doc.TrackRevisions = $true; Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1); "revisions=$($doc.Revisions.Count)" }
    Q7 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $doc.TrackRevisions = $true; Convert-Range (Caret-In 'x+1' 1); "revisions=$($doc.Revisions.Count)" }
    # Fifth round (review 3): the caret and typing after an insertion into a control, reopening, locks, protection order.
    V1 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 0 (Find-Range 'x+1'); Paste-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$'; After-Insertion }
    V2 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Control 0 (Find-Range '$x+1$')); Convert-Range (Caret-In 'x+1' 1); After-Insertion }
    V3 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; [void](Add-Control 0 $doc.Paragraphs.Item(1).Range); Editor-Range $doc.OMaths.Item(1).Range '\begin{equation}b\label{a}\end{equation}' $true; After-Insertion }
    V4 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1); After-Insertion }
    V5 = { foreach ($case in 'paste', 'convert') { [void](New-Doc 'see x+1 here'); $c = Add-Control 0 (Find-Range 'x+1'); if ($case -eq 'convert') { $c.Range.Text = '$y$' }
            $path = Join-Path $env:TEMP 'cc-v5.docx'; "-- $case"
            if ($case -eq 'paste') { Paste-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$' } else { Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) }
            $doc.SaveAs2([string]$path, 16); $doc.Close([ref]0); $script:doc = $script:HarnessWord.Documents.Open($path); 'reopened:'; State; Controls
            $doc.Close([ref]0); $script:doc = $null; Remove-Item -LiteralPath $path } }
    V6 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 0 (Find-Range 'x+1') $false $true; Paste-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$' }
    V7 = { [void](New-Doc 'see x+1 here'); $c = Add-Control 0 (Find-Range 'x+1') $false $true; Editor-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) '$y$' }
    V8 = { [void](New-Doc 'see $x$ here'); $t = $doc.Range(4, 7); $t.Select(); $doc.Protect(3); Convert-Range $t; $doc.Unprotect() }
    V9 = { [void](New-Doc 'see $x$ here'); $t = $doc.Range(4, 7); $t.Select(); $doc.Protect(1); Convert-Range $t; $doc.Unprotect() }
    P1 = { [void](New-Doc ''); $c = Add-Control 0 $doc.Range(0, 0); Controls; Paste-Range $c.Range '\[x\]' }
    P2 = { [void](New-Doc ''); $c = Add-Control 0 $doc.Range(0, 0); Paste-Range $c.Range '$x$' }
    P3 = { [void](New-Doc ''); $c = Add-Control 0 $doc.Range(0, 0); $p = $c.Range.Start; Paste-Range $doc.Range($p, $p) '\[x\]' }
    P4 = { [void](New-Doc ''); $c = Add-Control 0 $doc.Range(0, 0); Editor-Range $c.Range '\[x\]' }
    P5 = { [void](New-Doc ''); $c = Add-Control 0 $doc.Range(0, 0); $p = $c.Range.Start; Editor-Range $doc.Range($p, $p) '\[x\]' }
    P6 = { [void](New-Doc ''); $c = Add-Control 0 $doc.Range(0, 0); $p = $c.Range.Start; Editor-Range $doc.Range($p, $p) '$x$' }
    P7 = { [void](New-Doc "a`rb"); $c = Add-Control 0 $doc.Range(2, 2); Controls; Paste-Range $c.Range '\[x\]' }
    P8 = { [void](New-Doc ''); $c = Add-Control 0 $doc.Range(0, 0); $c.Range.Text = '\[x\]'; Controls; Convert-Range $c.Range; Convert-Range (Caret-In 'x' 0) }
    M1 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$'); $c.Tag = 'tag1'; $c.Title = 'title1'; $c.Appearance = 1; $c.Color = 255; $id = $c.ID
        Convert-Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1); $k = $doc.ContentControls.Item(1); "id same=$($k.ID -eq $id) tag=$($k.Tag) title=$($k.Title) appearance=$($k.Appearance) color=$($k.Color)" }
    M2 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; $c = Add-Control 0 $doc.Paragraphs.Item(1).Range; $c.Tag = 'tag1'; $c.Title = 'title1'; $id = $c.ID
        Editor-Range $doc.OMaths.Item(1).Range '\begin{equation}b\label{a}\end{equation}' $true; $k = $doc.ContentControls.Item(1); "id same=$($k.ID -eq $id) tag=$($k.Tag) title=$($k.Title)" }
    E1 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 1 (Find-Range '$x+1$'); Convert-Range $c.Range }
    E2 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 0 (Find-Range '$x+1$') $true; Convert-Range $c.Range }
    E3 = { [void](New-Doc 'see $x+1$ here'); [void](Add-Group $doc.Paragraphs.Item(1).Range); Convert-Range (Find-Range '$x+1$') }
    E4 = { [void](New-Doc 'x+1'); [void](Add-Control 0 (Find-Range 'x+1') $false $true); Convert-Range $doc.Paragraphs.Item(1).Range }
    E5 = { Display-Doc '\begin{equation}a\label{a}\end{equation}'; $e = $doc.Content.End - 1; $doc.Range($e, $e).InsertParagraphAfter(); $doc.Content.InsertAfter('see \ref{a} here'); $c = Add-Control 1 (Find-Range '\ref{a}'); Convert-Range $c.Range }
    E6 = { [void](New-Doc 'see $x+1$ here'); $doc.Protect(1); Convert-Range (Find-Range '$x+1$'); $doc.Unprotect() }
    E7 = { [void](New-Doc 'see $x+1$ here'); $doc.Protect(3); Convert-Range (Find-Range '$x+1$'); $doc.Unprotect() }
    E8 = { [void](New-Doc 'see  here'); $c = Add-Control 1 $doc.Range(4, 4); Paste-Range $c.Range '$x$' }
    E9 = { [void](New-Doc 'see  here'); $c = Add-Control 0 $doc.Range(4, 4) $true; Paste-Range $c.Range '$x$' }
    E10 = { [void](New-Doc 'see  here'); $c = Add-Control 1 $doc.Range(4, 4); Editor-Range $c.Range '$x$' }
    E11 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 6 (Find-Range '$x+1$'); Convert-Range $c.Range }
    E12 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 3 (Find-Range '$x+1$'); Convert-Range $c.Range }
    E13 = { [void](New-Doc 'see \TeX here'); $c = Add-Control 1 (Find-Range '\TeX'); Convert-Range $c.Range }
    E14 = { [void](New-Doc 'see $x+1$ here'); $c = Add-Control 1 (Find-Range '$x+1$'); Convert-Range (Caret-In 'x+1' 1) }
}

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name" } }
Start-ConversionHarness -Configuration $Configuration
try {
    Write-Output "Word $($script:HarnessWord.Build)"
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $CoversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $ReadRows = $addin.GetType('CorrectEqn.Numbering.EquationLabelView').GetMethod('ReadRows', $flags)
    $RenameLabel = $addin.GetType('CorrectEqn.Numbering.EquationLabelView').GetMethod('RenameLabel', $flags)
    $AddLabel = $addin.GetType('CorrectEqn.Numbering.EquationLabelView').GetMethod('AddLabel', $flags)
    foreach ($name in $Case) {
        $watch = [Diagnostics.Stopwatch]::StartNew()
        Write-Output "== $name"
        $doc = $null
        try { & $cases[$name] | ForEach-Object { "   $_" } }
        catch { Write-Output "   ERROR: $($_.Exception.InnerException.Message) $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { if ($doc) { try { if ($doc.ProtectionType -ne -1) { $doc.Unprotect() } } catch { }; $doc.Close([ref]0) } }
        if ($Log) { Add-Content -LiteralPath $Log -Value "$(Get-Date -Format HH:mm:ss) $name $($watch.ElapsedMilliseconds) ms" }
    }
}
finally { Stop-ConversionHarness }
'done'
