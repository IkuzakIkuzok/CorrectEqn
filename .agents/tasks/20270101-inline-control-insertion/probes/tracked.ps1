# Probe for issue #86 (task 20270101-inline-control-insertion): with Track Changes on, conversions, pastes and editor
# replacements of LaTeX or an equation in a content control, then Accept All or Reject All. Helpers copied from
# 20261231-content-controls/probes/controls.ps1. Each case runs in a new document of one hidden Word through the
# add-in's own code (test automation build).
#   powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 1800 <this> -Configuration Release [-Case S1,K2]
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string[]]$Case = @(), [string]$Log = '', [string]$ScratchTemplate = '')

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
    $text = $body.OuterXml -replace ' xmlns:\w+="[^"]*"', '' -replace '<w:rPr>.*?</w:rPr>', '' -replace '<w:sdtPr>.*?</w:sdtPr>', '<w:sdtPr/>' -replace '<w:sectPr.*?</w:sectPr>', '' -replace ' (w:author|w:date|w16du:dateUtc|w:rsid\w*)="[^"]*"', ''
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

function Revs {
    $items = foreach ($r in @($script:doc.Revisions)) { "type=$($r.Type) [$($r.Range.Start)-$($r.Range.End)] '$(Show $r.Range.Text)'" }
    "revisions=$($script:doc.Revisions.Count) " + ($items -join ' | ')
}
# Runs $setup (which leaves $doc and returns the control), turns Track Changes on, runs $op, prints the state,
# then for accept and reject repeats it and ends with Accept All or Reject All, comparing with the setup's state.
function Tracked([scriptblock]$setup, [scriptblock]$op, [switch]$Undo) {
    $ends = @('accept', 'reject'); if ($Undo) { $ends += 'undo' }
    foreach ($end in $ends) {
        "-- $end"
        $c = & $setup
        $id = if ($c) { $c.ID } else { '' }
        $original = Fingerprint
        $script:doc.TrackRevisions = $true
        $messages = & $op $c
        "messages: $(if ($messages) { $messages -join ' || ' } else { '(none)' })"
        State; Controls; Revs; Body
        $sel = $script:HarnessWord.Selection
        $p = $sel.Range.ParentContentControl
        "caret $($sel.Start)-$($sel.End) parentCC=$(if ($p) { $TypeNames[[int]$p.Type] } else { 'none' })"
        if ($end -eq 'undo') { [void]$script:doc.Undo(1); 'after one undo:' }
        elseif ($end -eq 'accept') { $script:doc.Revisions.AcceptAll(); 'after accept all:' }
        else { $script:doc.Revisions.RejectAll(); 'after reject all:' }
        State; Controls; Revs
        $k = @($script:doc.ContentControls | Where-Object { $_.ID -eq $id }).Count
        "original control present=$k restored=$((Fingerprint) -eq $original)"
        $script:doc.Close([ref]0); $script:doc = $null
    }
}
function Rich([string]$text, [string]$inside) { [void](New-Doc $text); return (Add-Control 0 (Find-Range $inside)) }
function Inline-In-Control {
    $c = Rich 'see $x+1$ here' '$x+1$'
    $m = Invoke-Conversion -Range $c.Range
    if ($m) { "setup messages: $($m -join ' || ')" | Out-Host }
    return $script:doc.ContentControls.Item(1)
}
function Editor-Op($range, [string]$text, [bool]$replacing) {
    $range.Select()
    $covers = $script:CoversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $arguments = [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $replacing, $script:conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty)))
    $result = $script:InsertFromEditor.Invoke($null, $arguments)
    [void][CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
    @("result=$result") + @([CorrectEqnHarness.DialogWatcher]::Take())
}

# Packages made once in a scratch document: an inline equation from the add-in, and a plain run.
function Package([string]$kind) {
    if (-not $script:packages) {
        $scratch = $script:HarnessWord.Documents.Add()
        $scratch.Content.Text = 'a $x+1$ b'
        $r = $scratch.Content; [void]$r.Find.Execute('$x+1$')
        $m = Invoke-Conversion -Range $r
        if ($m) { "package messages: $($m -join ' || ')" | Out-Host }
        $script:packages = @{ math = $scratch.OMaths.Item(1).Range.WordOpenXML; text = $scratch.Range(0, 1).WordOpenXML }
        $scratch.Close([ref]0)
    }
    return $script:packages[$kind]
}
function Mid { Rich 'see y $x+1$ z here' 'y $x+1$ z' }
function Untracked([scriptblock]$setup, [scriptblock]$op) {
    $c = & $setup
    $original = Fingerprint
    $messages = & $op $c
    "messages: $(if ($messages) { $messages -join ' || ' } else { '(none)' })"
    State; Controls; Revs; Body
    "changed=$((Fingerprint) -ne $original)"
    $script:doc.Close([ref]0); $script:doc = $null
}
function Normal-Big { $n = $script:doc.Styles.Item(-1); $n.Font.Size = 14; $n.Font.Name = 'Arial' }
function Own-Style {
    $st = $script:doc.Styles.Add('ProbeStyle', 1); $st.Font.Size = 16; $st.Font.Name = 'Georgia'; $st.Font.Color = 255
    $script:doc.Paragraphs.Item(1).Style = 'ProbeStyle'
}
function Direct-Format { $r = $script:doc.Paragraphs.Item(1).Range; $r.Font.Size = 18; $r.Font.Bold = $true; $r.Font.Color = 16711680 }
function MathFont {
    $r = $script:doc.OMaths.Item(1).Range
    "math font: size=$($r.Font.Size) name=$($r.Font.Name) bold=$($r.Font.Bold) color=$($r.Font.Color) style=$($r.ParagraphFormat.Style.NameLocal)"
    "para text font: size=$($script:doc.Range(0, 3).Font.Size) name=$($script:doc.Range(0, 3).Font.Name)"
}
function MathXml {
    $xml = [xml]$script:doc.OMaths.Item(1).Range.WordOpenXML
    $ns = New-Object Xml.XmlNamespaceManager $xml.NameTable
    $ns.AddNamespace('m', 'http://schemas.openxmlformats.org/officeDocument/2006/math')
    $node = $xml.SelectSingleNode('//m:oMath', $ns)
    "math xml: " + ($node.OuterXml -replace ' xmlns:\w+="[^"]*"', '' -replace ' (w:author|w:date|w16du:dateUtc|w:rsid\w*)="[^"]*"', '')
}
# Inline equation built in a hidden scratch document, copied with FormattedText inside one custom undo record.
function Scratch-Copy($target) {
    $scratch = $script:HarnessWord.Documents.Add([Type]::Missing, [Type]::Missing, [Type]::Missing, $false)
    $scratch.Range(0, 0).InsertXML((Package math))
    $script:HarnessWord.UndoRecord.StartCustomRecord('probe')
    try { $target.FormattedText = $scratch.OMaths.Item(1).Range.FormattedText }
    finally { $script:HarnessWord.UndoRecord.EndCustomRecord() }
    $scratch.Close([ref]0)
    "active is doc=$($script:HarnessWord.ActiveDocument.FullName -eq $script:doc.FullName) documents=$($script:HarnessWord.Documents.Count)"
}
# Staged at the paragraph's end (outside every inline control), copied, then the staging removed.
function Stage-Copy($target) {
    $script:HarnessWord.UndoRecord.StartCustomRecord('probe')
    try {
        $paragraph = $target.Paragraphs.Item(1).Range
        $p = $paragraph.End - 1
        $count = $script:doc.Paragraphs.Count
        $length = $script:doc.Content.End
        $script:doc.Range($p, $p).InsertXML((Package math))
        "staged: $(State) $(Revs)"
        $added = $script:doc.Content.End - $length
        $staged = $script:doc.Range($p, $p + $added)
        "staged range text=[$(Show $staged.Text)] paras=$($script:doc.Paragraphs.Count) (was $count)"
        $math = $staged.OMaths.Item(1).Range
        $target.FormattedText = $math.FormattedText
        $shift = $script:doc.Content.End - $length - $added
        $script:doc.Range($p + $shift, $p + $shift + $added).Text = ''
    }
    finally { $script:HarnessWord.UndoRecord.EndCustomRecord() }
}
# Prototype 4 (templates): the scratch made from a template of the probe's own, in both processes (the conversion and
# paste run in Word, the editor in the harness process).
$ScratchDll = Join-Path ([IO.Path]::GetTempPath()) ('ScratchProbe-' + [guid]::NewGuid().ToString('N') + '.dll')
Add-Type -Path (Join-Path $PSScriptRoot 'ScratchProbe.cs') -ReferencedAssemblies System.Core -OutputAssembly $ScratchDll
function Local-Scratch([string]$method, [object[]]$arguments) {
    [Reflection.Assembly]::LoadFrom($ScratchDll).GetType('ScratchProbe').GetMethod($method).Invoke($null, $arguments)
}
function Set-Scratch($path) {
    $path = if ($path) { [string]$path } else { $null }
    [void]$script:HarnessAutomation.Run($ScratchDll, 'ScratchProbe', 'Set', [object[]]@($path))
    [void](Local-Scratch 'Set' ([object[]]@($path)))
}
function Take-Scratch {
    "Word: $($script:HarnessAutomation.Run($ScratchDll, 'ScratchProbe', 'Take', [object[]]@())) | harness: $(Local-Scratch 'Take' ([object[]]@()))"
}
$Templates = @{}
function Template([string]$kind) {
    if ($Templates[$kind]) { return $Templates[$kind] }
    $t = $script:HarnessWord.Documents.Add()
    switch ($kind) {
        'blank' { }
        'text' { $t.Content.Text = "Boilerplate first line`rSecond line" }
        'table' { $t.Content.Text = 'after the table'; [void]$t.Tables.Add($t.Range(0, 0), 1, 2); $t.Tables.Item(1).Cell(1, 1).Range.Text = 'cell' }
        'inlinecc' { $t.Content.Text = 'Boiler plate'; [void]$t.ContentControls.Add(0, $t.Range(0, 6)) }
        'blockcc' { $t.Content.Text = 'Boiler plate'; [void]$t.ContentControls.Add(0, $t.Paragraphs.Item(1).Range) }
        'readonly' { $t.Content.Text = 'Boiler plate'; $t.Protect(3) }
        'forms' { $t.Content.Text = 'Boiler plate'; $t.Protect(2) }
        'style' { $n = $t.Styles.Item(-1); $n.Font.Size = 20; $n.Font.Name = 'Courier New'; $n.Font.Color = 32768; $n.ParagraphFormat.SpaceAfter = 24 }
        'tracked' { $t.TrackRevisions = $true }
        'numbered' { $t.Content.Text = 'Item'; $t.Paragraphs.Item(1).Range.ListFormat.ApplyNumberDefault() }
        'math' { $t.OMathFontName = 'Latin Modern Math'; $t.OMathSmallFrac = $true; $t.OMathIntSubSupLim = $false; $t.OMathNarySupSubLim = $false }
        default { throw "unknown template $kind" }
    }
    $path = Join-Path ([IO.Path]::GetTempPath()) ("CorrectEqn-probe-$kind-" + [guid]::NewGuid().ToString('N') + '.dotx')
    $t.SaveAs2([string]$path, 14)
    $t.Close([ref]0)
    $Templates[$kind] = $path
    return $path
}
function With-Template([string]$kind, [scriptblock]$body) {
    $path = if ($kind -eq 'normal') { $null } else { Template $kind }
    Set-Scratch $path
    try { & $body }
    finally { Set-Scratch $null; "scratch: $(Take-Scratch)" }
}
function Template-Check([string]$kind) {
    $d = $script:HarnessWord.Documents.Add((Template $kind), $false, 0, $false)
    try {
        $n = $d.Styles.Item(-1).Font
        "new document: text=[$(Show $d.Content.Text)] tables=$($d.Tables.Count) controls=$($d.ContentControls.Count) protection=$($d.ProtectionType) tracked=$($d.TrackRevisions) mathFont=$($d.OMathFontName) smallFrac=$($d.OMathSmallFrac) normal=$($n.Name) $($n.Size) list=$($d.Paragraphs.Item(1).Range.ListFormat.ListType)"
    }
    finally { $d.Close([ref]0) }
}
$Rich2 = '$\frac{a}{b} + \int_{0} x \, \mathrm{d}x$'
# Sixth round (third review): editing after the copy (Backspace, arrow keys); controls in a header and a text box.
function Caret-Info {
    $s = $script:HarnessWord.Selection
    $p = $s.Range.ParentContentControl
    "$($s.Start)-$($s.End)$(if ($p) { ' in' } else { ' out' })"
}
function Edit-Case([bool]$control, [bool]$tracked, [string]$keys) {
    [void](New-Doc 'see y $x+1$ z here')
    if ($control) { [void](Add-Control 0 (Find-Range 'y $x+1$ z')) }
    $script:doc.TrackRevisions = $tracked
    $m = Invoke-Conversion -Range (Find-Range '$x+1$')
    "convert: messages=$(if ($m) { $m -join ' || ' } else { '(none)' }) caret $(Caret-Info)"
    $s = $script:HarnessWord.Selection
    foreach ($key in $keys.ToCharArray()) {
        switch ($key) {
            'B' { $s.TypeBackspace() }
            'L' { [void]$s.MoveLeft(1, 1) }
            'R' { [void]$s.MoveRight(1, 1) }
        }
        "$key -> caret $(Caret-Info) text=[$(Show $script:doc.Content.Text)] maths=$($script:doc.OMaths.Count) $(Controls) revisions=$($script:doc.Revisions.Count)"
    }
    $script:doc.Close([ref]0); $script:doc = $null
}
function Story-Range([string]$kind) {
    if ($kind -eq 'header') { return $script:doc.Sections.Item(1).Headers.Item(1).Range }
    return $script:doc.Shapes.Item(1).TextFrame.TextRange
}
function Story-State([string]$kind) {
    $r = Story-Range $kind
    $items = foreach ($c in @($r.ContentControls)) { "[$($c.Range.Start)-$($c.Range.End)] '$(Show $c.Range.Text)'" }
    "text=[$(Show $r.Text)] maths=$($r.OMaths.Count) controls=$(@($r.ContentControls).Count) $($items -join ' | ') revisions=$($r.Revisions.Count)"
}
function Story-Case([string]$kind, [string]$text, [string]$inside, [bool]$tracked, [string]$end) {
    [void](New-Doc 'body')
    if ($kind -eq 'header') { $script:doc.Sections.Item(1).Headers.Item(1).Range.Text = $text }
    else { $shape = $script:doc.Shapes.AddTextbox(1, 100, 100, 300, 60); $shape.TextFrame.TextRange.Text = $text }
    $r = (Story-Range $kind).Duplicate
    if (-not $r.Find.Execute($inside)) { throw "not found: $inside" }
    [void]$script:doc.ContentControls.Add(0, $r)
    "setup: $(Story-State $kind)"
    $script:doc.TrackRevisions = $tracked
    $l = (Story-Range $kind).Duplicate
    if (-not $l.Find.Execute('$x+1$')) { throw 'latex not found' }
    $m = Invoke-Conversion -Range $l
    "convert: messages=$(if ($m) { $m -join ' || ' } else { '(none)' }) caret $(Caret-Info)"
    "after: $(Story-State $kind)"
    switch ($end) {
        'reject' { (Story-Range $kind).Revisions.RejectAll(); "reject all: $(Story-State $kind)" }
        'accept' { (Story-Range $kind).Revisions.AcceptAll(); "accept all: $(Story-State $kind)" }
        'undo' { [void]$script:doc.Undo(1); "one undo: $(Story-State $kind)" }
    }
    $script:doc.Close([ref]0); $script:doc = $null
}
$Rich = '$\text{if } \mathrm{d}x \mathbf{v} \textcolor{red}{z} \sqrt{a_{n}}$'
$cases = [ordered]@{
    # The LaTeX fills a rich text control.
    W1 = { Tracked { Rich 'see $x+1$ here' '$x+1$' } { param($c) Invoke-Conversion -Range $c.Range } -Undo }
    W2 = { Tracked { Rich 'see $x+1$ here' '$x+1$' } { param($c) Invoke-Conversion -Range (Caret-In 'x+1' 1) } }
    W3 = { Tracked { Rich 'see $x+1$ here' '$x+1$' } { param($c) Invoke-Conversion -Range $doc.Range($c.Range.Start - 1, $c.Range.End + 1) } }
    # The LaTeX at the start, the end, the middle of a control's contents.
    W4 = { Tracked { Rich 'see $x+1$ y here' '$x+1$ y' } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } }
    W5 = { Tracked { Rich 'see y $x+1$ here' 'y $x+1$' } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } }
    W6 = { Tracked { Rich 'see y $x+1$ z here' 'y $x+1$ z' } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } }
    W7 = { Tracked { Rich 'see y $x+1$ here' 'y $x+1$' } { param($c) Invoke-Conversion -Range (Caret-In 'x+1' 1) } }
    # Paste over a control's contents; at a caret in an empty control.
    W8 = { Tracked { Rich 'see x+1 here' 'x+1' } { param($c) Invoke-Paste -Range $c.Range -Text '$y$' } }
    W9 = { Tracked { Rich 'see y x+1 here' 'y x+1' } { param($c) Invoke-Paste -Range (Find-Range 'x+1') -Text '$y$' } }
    W10 = { Tracked { [void](New-Doc 'see  here'); Add-Control 0 $doc.Range(4, 4) } { param($c) Invoke-Paste -Range $doc.Range($c.Range.Start, $c.Range.Start) -Text '$y$' } }
    # An equation that fills a control replaced by the editor and by a paste.
    W11 = { Tracked { Inline-In-Control } { param($c) Editor-Op $doc.OMaths.Item(1).Range '$y$' $true } }
    W12 = { Tracked { Inline-In-Control } { param($c) Invoke-Paste -Range $doc.OMaths.Item(1).Range -Text '$y$' } }
    W13 = { Tracked { Inline-In-Control } { param($c) $r = $doc.OMaths.Item(1).Range; Invoke-Paste -Range $doc.Range($r.Start + 1, $r.Start + 1) -Text '$y$' } }
    # Display LaTeX as the last and the first paragraph of a control over two paragraphs.
    W14 = { Tracked { [void](New-Doc "before`r`$`$x+1`$`$"); Add-Control 0 $doc.Range(0, $doc.Paragraphs.Item(2).Range.End - 1) } { param($c) Invoke-Conversion -Range $doc.Paragraphs.Item(2).Range } }
    W15 = { Tracked { [void](New-Doc "`$`$x+1`$`$`rafter"); Add-Control 0 $doc.Range(0, $doc.Paragraphs.Item(2).Range.End - 1) } { param($c) Invoke-Conversion -Range $doc.Paragraphs.Item(1).Range } }
    # Earlier tracked edits in the LaTeX (split replacement).
    W16 = { Tracked { $c = Rich 'see $x+1$ here' '$x+1$'; $doc.TrackRevisions = $true; $p = (Find-Range '+').Start; $doc.Range($p, $p + 1).Delete() | Out-Null; $doc.TrackRevisions = $false; $c } { param($c) Invoke-Conversion -Range $c.Range } }
    # \TeX and \ref fill a control (Range.Text path).
    W17 = { Tracked { Rich 'see \TeX here' '\TeX' } { param($c) Invoke-Conversion -Range $c.Range } }
    # A rich control in a table cell filled by the LaTeX.
    W18 = { Tracked { [void](New-Doc ''); $t = $doc.Tables.Add($doc.Range(0, 0), 1, 2); $t.Cell(1, 1).Range.Text = 'see $x+1$ here'; Add-Control 0 (Find-Range '$x+1$') } { param($c) Invoke-Conversion -Range $c.Range } }
    # The LaTeX fills a control at the end of the paragraph and of the document.
    W19 = { Tracked { Rich 'see $x+1$' '$x+1$' } { param($c) Invoke-Conversion -Range $c.Range } }
    # Nested: the LaTeX fills an inner control inside an outer one that holds only it.
    W20 = { Tracked { $outer = Rich 'see $x+1$ here' '$x+1$'; $doc.ContentControls.Add(0, $outer.Range) } { param($c) Invoke-Conversion -Range $c.Range } }
    # Track Changes off, through the add-in: the LaTeX at the start, the end, the middle, filling.
    N1 = { Untracked { Rich 'see $x+1$ here' '$x+1$' } { param($c) Invoke-Conversion -Range $c.Range } }
    N4 = { Untracked { Rich 'see $x+1$ y here' '$x+1$ y' } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } }
    N5 = { Untracked { Rich 'see y $x+1$ here' 'y $x+1$' } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } }
    N6 = { Untracked { Mid } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } }
    # Word's own typing into an empty control, Track Changes on (compare W10).
    N10 = { Tracked { [void](New-Doc 'see  here'); Add-Control 0 $doc.Range(4, 4) } { param($c) $doc.Range($c.Range.Start, $c.Range.Start).Select(); $HarnessWord.Selection.TypeText('Z') } }
    # Raw Word calls, Track Changes on unless named.
    R1 = { [void](Package math); Untracked { Mid } { param($c) (Find-Range '$x+1$').InsertXML((Package math)) } }
    R2 = { [void](Package math); Tracked { Mid } { param($c) (Find-Range '$x+1$').InsertXML((Package math)) } }
    R3 = { [void](Package text); Tracked { Mid } { param($c) (Find-Range '$x+1$').InsertXML((Package text)) } }
    R4 = { [void](Package math); Tracked { Mid } { param($c) $p = (Find-Range '$x+1$').Start; $doc.Range($p, $p).InsertXML((Package math)) } }
    R5 = { [void](Package math); Tracked { Mid } { param($c) $r = Find-Range '$x+1$'; $s = $r.Start; $r.Text = ''; $doc.Range($s, $s).InsertXML((Package math)) } }
    R6 = { [void](Package math); Tracked { Mid } { param($c) $r = Find-Range '$x+1$'; $e = $r.End; $r.Text = ''; $doc.Range($e, $e).InsertXML((Package math)) } }
    R7 = { Tracked { Mid } { param($c) (Find-Range '$x+1$').Text = 'Q' } }
    R8 = { [void](Package math); Tracked { Mid } { param($c) $r = Find-Range '$x+1$'; $s = $r.Start; $r.Text = 'Q'; $doc.Range($s, $s + 1).InsertXML((Package math)) } }
    R9 = { Tracked { Mid } { param($c) $src = $HarnessWord.Documents.Add(); $src.Content.Text = 'a $x+1$ b'; $r = $src.Content; [void]$r.Find.Execute('$x+1$'); [void](Invoke-Conversion -Range $r); $t = Find-Range '$x+1$'; $t.FormattedText = $src.OMaths.Item(1).Range.FormattedText; $src.Close([ref]0) } }
    R10 = { [void](Package math); Tracked { Rich 'see y z here' 'y z' } { param($c) $p = (Find-Range 'z').Start; $doc.Range($p, $p).InsertXML((Package math)) } }
    R11 = { [void](Package math); Tracked { Rich 'see $x+1$ here' '$x+1$' } { param($c) $r = $c.Range; $s = $r.Start; $r.Text = ''; $doc.Range($s, $s).InsertXML((Package math)) } }
    R12 = { [void](Package math); Tracked { Rich 'see $x+1$ here' '$x+1$' } { param($c) $r = $c.Range; $e = $r.End; $r.Text = ''; $doc.Range($e, $e).InsertXML((Package math)) } }
    # Candidate fixes, raw.
    S1 = { [void](Package math); Tracked { Rich 'see $x+1$ here' '$x+1$' } { param($c) Scratch-Copy $c.Range } -Undo }
    S2 = { [void](Package math); Tracked { Mid } { param($c) Scratch-Copy (Find-Range '$x+1$') } -Undo }
    S3 = { [void](Package math); Untracked { Mid } { param($c) Scratch-Copy (Find-Range '$x+1$'); MathXml } }
    S4 = { [void](Package math); Tracked { Rich 'see y z here' 'y z' } { param($c) $p = (Find-Range 'z').Start; Scratch-Copy $doc.Range($p, $p) } }
    S5 = { [void](Package math); Untracked { Rich 'see $x+1$ here' 'see' } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$'); MathXml } }
    S6 = { [void](Package math); Tracked { Rich 'see $x+1$ here' '$x+1$' } { param($c) Stage-Copy $c.Range } -Undo }
    S7 = { [void](Package math); Tracked { Mid } { param($c) Stage-Copy (Find-Range '$x+1$') } -Undo }
    S8 = { [void](Package math); Untracked { Mid } { param($c) Stage-Copy (Find-Range '$x+1$'); MathXml } }
    S9 = { [void](Package math); Tracked { Rich 'see $x+1$' '$x+1$' } { param($c) Stage-Copy $c.Range } -Undo }
    # More places (run on main and on the prototype).
    W21 = { Tracked { Inline-In-Control } { param($c) Invoke-Paste -Range $doc.Range($c.Range.End, $c.Range.End) -Text '\TeX' } }
    W22 = { Tracked { Rich 'see y z here' 'y z' } { param($c) $p = (Find-Range 'z').Start; Invoke-Paste -Range $doc.Range($p, $p) -Text '$y$' } -Undo }
    W23 = { foreach ($end in 'accept', 'reject') { "-- $end"; [void](New-Doc 'body'); $fn = $doc.Footnotes.Add($doc.Range(4, 4)); $fn.Range.Text = 'see $x+1$ here'; $r = $fn.Range.Duplicate; [void]$r.Find.Execute('$x+1$'); $c = $doc.ContentControls.Add(0, $r); $doc.TrackRevisions = $true
            $m = Invoke-Conversion -Range $c.Range; "messages: $m"; $f = $doc.Footnotes.Item(1).Range
            "footnote=[$(Show $f.Text)] maths=$($f.OMaths.Count) controls=$(@($f.ContentControls | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)] '$(Show $_.Range.Text)'" }) -join ' | ') revisions=$($f.Revisions.Count)"
            if ($end -eq 'accept') { $f.Revisions.AcceptAll() } else { $f.Revisions.RejectAll() }; $f = $doc.Footnotes.Item(1).Range
            "after ${end}: footnote=[$(Show $f.Text)] maths=$($f.OMaths.Count) controls=$(@($f.ContentControls | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)] '$(Show $_.Range.Text)'" }) -join ' | ') revisions=$($f.Revisions.Count)"
            $script:doc.Close([ref]0); $script:doc = $null } }
    W24 = { Tracked { Rich 'see y $x+1$ z here' 'y $x+1$ z' } { param($c) $p = (Find-Range '+').Start; $doc.Range($p, $p + 1).Text = ''; Invoke-Conversion -Range (Find-Range '$x+1$') } -Undo }
    W25 = { Tracked { Inline-In-Control } { param($c) Editor-Op $doc.Range($c.Range.End, $c.Range.End) '$y$' $false } }
    # Track Changes off.
    N21 = { Untracked { Inline-In-Control } { param($c) Invoke-Paste -Range $doc.Range($c.Range.End, $c.Range.End) -Text '\TeX' } }
    N22 = { Untracked { Rich 'see y z here' 'y z' } { param($c) $p = (Find-Range 'z').Start; Invoke-Paste -Range $doc.Range($p, $p) -Text '$y$' } }
    N23 = { Untracked { Rich 'see $x+1$ y here' '$x+1$ y' } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$'); [void]$doc.Undo(1); "after undo: $(State) $(Controls)" } }
    N24 = { Untracked { Rich 'see y $x+1$ z here' 'y $x+1$ z' } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$'); $s = $HarnessWord.Selection; "caret $($s.Start)-$($s.End) parentCC=$([bool]$s.Range.ParentContentControl)"; $s.TypeText('Q'); "typed: $(State) $(Controls)" } }
    # The same LaTeX inside and outside a control: the equation's XML.
    X1 = { Untracked { [void](New-Doc "see $Rich here") } { param($c) Invoke-Conversion -Range (Find-Range $Rich); MathXml } }
    X2 = { Untracked { Rich "see $Rich here" $Rich } { param($c) Invoke-Conversion -Range $c.Range; MathXml } }
    # Second round: block-level controls, notes, save and reopen, groups, locks, plain text, math font.
    W26 = { Tracked { [void](New-Doc "before`rsee `$x+1`$ here`rafter"); Add-Control 0 $doc.Range(0, $doc.Paragraphs.Item(3).Range.End - 1) } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } -Undo }
    N26 = { Untracked { [void](New-Doc "before`rsee `$x+1`$ here`rafter"); Add-Control 0 $doc.Range(0, $doc.Paragraphs.Item(3).Range.End - 1) } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } }
    W27 = { Tracked { [void](New-Doc 'see $x+1$ here'); Add-Control 0 $doc.Paragraphs.Item(1).Range } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } }
    W28 = { foreach ($end in 'accept', 'reject') { "-- $end"; [void](New-Doc 'body'); $fn = $doc.Footnotes.Add($doc.Range(4, 4)); $fn.Range.Text = 'see $x+1$'; $r = $fn.Range.Duplicate; [void]$r.Find.Execute('$x+1$'); $c = $doc.ContentControls.Add(0, $r); $doc.TrackRevisions = $true
            $m = Invoke-Conversion -Range $c.Range; "messages: $m"; $f = $doc.Footnotes.Item(1).Range
            "footnote=[$(Show $f.Text)] maths=$($f.OMaths.Count) paras=$($f.Paragraphs.Count) controls=$(@($f.ContentControls | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)] '$(Show $_.Range.Text)'" }) -join ' | ') revisions=$($f.Revisions.Count) caret=$($HarnessWord.Selection.Start)"
            if ($end -eq 'accept') { $f.Revisions.AcceptAll() } else { $f.Revisions.RejectAll() }; $f = $doc.Footnotes.Item(1).Range
            "after ${end}: footnote=[$(Show $f.Text)] maths=$($f.OMaths.Count) paras=$($f.Paragraphs.Count) controls=$(@($f.ContentControls | ForEach-Object { "[$($_.Range.Start)-$($_.Range.End)] '$(Show $_.Range.Text)'" }) -join ' | ') revisions=$($f.Revisions.Count)"
            $script:doc.Close([ref]0); $script:doc = $null } }
    W29 = { [void](Mid); $doc.TrackRevisions = $true; [void](Invoke-Conversion -Range (Find-Range '$x+1$')); State; Controls; Revs
            $path = Join-Path $env:TEMP 'cc86-w29.docx'; $doc.SaveAs2([string]$path, 16); $doc.Close([ref]0); $script:doc = $HarnessWord.Documents.Open($path); 'reopened:'; State; Controls; Revs
            $doc.Revisions.RejectAll(); 'reject all after reopening:'; State; Controls; Revs; $doc.Close([ref]0); $script:doc = $null; Remove-Item -LiteralPath $path }
    W30 = { Tracked { $c = Rich 'see $x+1$ here' '$x+1$'; [void](Add-Group $doc.Paragraphs.Item(1).Range); $doc.ContentControls.Item(2) } { param($c) "control types: $(@($doc.ContentControls | ForEach-Object { [int]$_.Type }) -join ',') target type=$([int]$c.Type)"; Invoke-Conversion -Range $c.Range } }
    W31 = { Tracked { $c = Rich 'see $x+1$ here' '$x+1$'; $c.LockContentControl = $true; $c } { param($c) Invoke-Conversion -Range $c.Range } }
    W32 = { Tracked { [void](New-Doc 'see $x+1$ here'); Add-Control 1 (Find-Range '$x+1$') } { param($c) Invoke-Conversion -Range $c.Range } }
    W35 = { Tracked { [void](New-Doc 'see $x+1$ here'); [void](Invoke-Conversion -Range (Find-Range '$x+1$')); $null } { param($c) Editor-Op $doc.OMaths.Item(1).Range '$y$' $true } }
    X3 = { Untracked { [void](New-Doc "see $Rich here"); $doc.OMathFontName = 'Latin Modern Math' } { param($c) Invoke-Conversion -Range (Find-Range $Rich); MathXml } }
    X4 = { Untracked { $c = Rich "see $Rich here" $Rich; $doc.OMathFontName = 'Latin Modern Math'; $c } { param($c) Invoke-Conversion -Range $c.Range; MathXml } }
    N30 = { Untracked { $c = Rich 'see $x+1$ here' '$x+1$'; [void](Add-Group $doc.Paragraphs.Item(1).Range); $doc.ContentControls.Item(2) } { param($c) Invoke-Conversion -Range $c.Range } }
    N31 = { Untracked { $c = Rich 'see $x+1$ here' '$x+1$'; [void](Add-Group $doc.Paragraphs.Item(1).Range); $doc.ContentControls.Item(2) } { param($c) Invoke-Conversion -Range (Caret-In 'x+1' 1) } }
    N32 = { Untracked { $c = Rich 'see $x+1$ here' '$x+1$'; [void](Add-Group $doc.Paragraphs.Item(1).Range); $doc.ContentControls.Item(2) } { param($c) $HarnessWord.Selection.SetRange($c.Range.Start, $c.Range.End); $HarnessWord.Selection.TypeText('Z'); 'typed Z over the inner contents' } }
    # Third round: a caret at a paragraph's end inside a block-level control (InsertXML's deleted-mark quirk, issue #29).
    W33 = { Tracked { [void](New-Doc "before`rsee here`rafter"); Add-Control 0 $doc.Range(0, $doc.Paragraphs.Item(3).Range.End - 1) } { param($c) $p = $doc.Paragraphs.Item(2).Range.End - 1; Invoke-Paste -Range $doc.Range($p, $p) -Text '$y$' } -Undo }
    W34 = { Tracked { [void](New-Doc "see here`rafter"); Add-Control 0 $doc.Paragraphs.Item(1).Range } { param($c) $p = $doc.Paragraphs.Item(1).Range.End - 1; Invoke-Paste -Range $doc.Range($p, $p) -Text '$y$' } -Undo }
    W36 = { Tracked { [void](New-Doc "see here`rafter") ; $null } { param($c) $p = $doc.Paragraphs.Item(1).Range.End - 1; Invoke-Paste -Range $doc.Range($p, $p) -Text '$y$' } }
    W37 = { Tracked { Rich 'see y z here' 'y z' } { param($c) Invoke-Paste -Range $doc.Range($c.Range.End, $c.Range.End) -Text '$y$' } -Undo }
    # Fourth round (review): Undo of W6; formatting from the user's document (Normal style, a paragraph style, direct
    # formatting) inside and outside a control; a tracked paste at the end of a control that ends its paragraph.
    W6U = { Tracked { Rich 'see y $x+1$ z here' 'y $x+1$ z' } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } -Undo }
    X5 = { Untracked { [void](New-Doc "see $Rich here"); Normal-Big } { param($c) Invoke-Conversion -Range (Find-Range $Rich); MathXml; MathFont } }
    X6 = { Untracked { $c = Rich "see $Rich here" $Rich; Normal-Big; $c } { param($c) Invoke-Conversion -Range $c.Range; MathXml; MathFont } }
    X7 = { Untracked { [void](New-Doc "see $Rich here"); Own-Style } { param($c) Invoke-Conversion -Range (Find-Range $Rich); MathXml; MathFont } }
    X8 = { Untracked { $c = Rich "see $Rich here" $Rich; Own-Style; $c } { param($c) Invoke-Conversion -Range $c.Range; MathXml; MathFont } }
    X9 = { Untracked { [void](New-Doc "see $Rich here"); Direct-Format } { param($c) Invoke-Conversion -Range (Find-Range $Rich); MathXml; MathFont } }
    X10 = { Untracked { $c = Rich "see $Rich here" $Rich; Direct-Format; $c } { param($c) Invoke-Conversion -Range $c.Range; MathXml; MathFont } }
    W38 = { Tracked { Rich 'see y z' 'y z' } { param($c) Invoke-Paste -Range $doc.Range($c.Range.End, $c.Range.End) -Text '$y$' } -Undo }
    N38 = { Untracked { Rich 'see y z' 'y z' } { param($c) Invoke-Paste -Range $doc.Range($c.Range.End, $c.Range.End) -Text '$y$'; Selection-Info } }
    # Fifth round (second review): the inner control's ID in W20; N22's caret; the editor without a modal form; the
    # code of Word's refusal of InsertXML in a rich text control inside a group.
    W20I = { $outer = Rich 'see $x+1$ here' '$x+1$'; $inner = $doc.ContentControls.Add(0, $outer.Range); $doc.TrackRevisions = $true
        Invoke-Conversion -Range $inner.Range | Out-Null
        $p = $doc.OMaths.Item(1).Range.ParentContentControl
        "outer id=$($outer.ID) [$($outer.Range.Start)-$($outer.Range.End)] inner id=$($inner.ID) [$($inner.Range.Start)-$($inner.Range.End)] math parent id=$($p.ID) math [$($doc.OMaths.Item(1).Range.Start)-$($doc.OMaths.Item(1).Range.End)]"
        $doc.Close([ref]0); $script:doc = $null }
    N22S = { Untracked { Rich 'see y z here' 'y z' } { param($c) $p = (Find-Range 'z').Start; Invoke-Paste -Range $doc.Range($p, $p) -Text '$y$'; Selection-Info } }
    E1 = { Untracked { Rich 'see y z here' 'y z' } { param($c) $p = $c.Range.Start + 2; Editor-Op $doc.Range($p, $p) '$q$' $false; Selection-Info; "documents=$($script:HarnessWord.Documents.Count)" } }
    E2 = { Tracked { Rich 'see y z here' 'y z' } { param($c) $p = $c.Range.Start + 2; Editor-Op $doc.Range($p, $p) '$q$' $false } -Undo }
    R13 = { $x = Package math; $c = Rich 'see $x+1$ here' '$x+1$'; [void](Add-Group $doc.Paragraphs.Item(1).Range); $inner = $doc.ContentControls.Item(2)
        try { $inner.Range.InsertXML($x); 'R13 inserted' } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; 'R13 HResult=0x{0:X8} {1}' -f $e.HResult, $e.Message }
        $doc.Close([ref]0); $script:doc = $null }
}

$Kinds = 'normal', 'blank', 'text', 'table', 'inlinecc', 'blockcc', 'readonly', 'forms', 'style', 'tracked', 'numbered', 'math'
$cases['T-base-X'] = { Untracked { [void](New-Doc "see $Rich2 here") } { param($c) Invoke-Conversion -Range (Find-Range $Rich2); MathXml; MathFont } }
foreach ($kind in $Kinds) {
    if ($kind -ne 'normal') { $cases["T-$kind-C"] = { Template-Check ($name -split '-')[1] } }
    $cases["T-$kind-W1"] = { With-Template ($name -split '-')[1] { Tracked { Rich 'see $x+1$ here' '$x+1$' } { param($c) Invoke-Conversion -Range $c.Range } -Undo } }
    $cases["T-$kind-N6"] = { With-Template ($name -split '-')[1] { Untracked { Mid } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$') } } }
    $cases["T-$kind-E"] = { With-Template ($name -split '-')[1] { Untracked { Rich 'see y z here' 'y z' } { param($c) $p = $c.Range.Start + 2; Editor-Op $doc.Range($p, $p) '$q$' $false; "documents=$($script:HarnessWord.Documents.Count)" } } }
    $cases["T-$kind-X"] = { With-Template ($name -split '-')[1] { Untracked { Rich "see $Rich2 here" $Rich2 } { param($c) Invoke-Conversion -Range $c.Range; MathXml; MathFont } } }
}

# Prototype 5: the scratch's template bytes are missing (stands in for a failure to write the temporary file). The
# results write the drive as %SystemDrive%.
$cases['F1'] = { Set-Scratch (Join-Path $env:SystemDrive 'CorrectEqn-missing\none.dotx'); try { Untracked { Mid } { param($c) Invoke-Conversion -Range (Find-Range '$x+1$'); "documents=$($script:HarnessWord.Documents.Count)" } } finally { Set-Scratch $ScratchTemplate } }
$cases['F2'] = { Set-Scratch (Join-Path $env:SystemDrive 'CorrectEqn-missing\none.dotx'); try { Untracked { Rich 'see y z here' 'y z' } { param($c) $p = $c.Range.Start + 2; Editor-Op $doc.Range($p, $p) '$q$' $false; "documents=$($script:HarnessWord.Documents.Count)" } } finally { Set-Scratch $ScratchTemplate } }

$cases['K1'] = { Edit-Case $true $false 'BB' }
$cases['K2'] = { Edit-Case $false $false 'BB' }
$cases['K3'] = { Edit-Case $true $true 'BB' }
$cases['K4'] = { Edit-Case $false $true 'BB' }
$cases['K5'] = { Edit-Case $true $false 'LLLLLLRRRRRR' }
$cases['K6'] = { Edit-Case $false $false 'LLLLLLRRRRRR' }
$cases['K7'] = { Edit-Case $true $true 'LLLLLLRRRRRR' }
foreach ($kind in 'header', 'textbox') {
    $cases["H-$kind-T"] = { $k = ($name -split '-')[1]; foreach ($e in 'reject', 'accept', 'undo') { "-- $e"; Story-Case $k 'see $x+1$ here' '$x+1$' $true $e } }
    $cases["H-$kind-N"] = { $k = ($name -split '-')[1]; Story-Case $k 'see y $x+1$ z here' 'y $x+1$ z' $false '' }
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
    if ($ScratchTemplate) { Set-Scratch $ScratchTemplate }
    foreach ($name in $Case) {
        $watch = [Diagnostics.Stopwatch]::StartNew()
        Write-Output "== $name"
        if ($Log) { Add-Content -LiteralPath $Log -Value "$(Get-Date -Format HH:mm:ss) $name start" }
        $doc = $null
        try { & $cases[$name] | ForEach-Object { "   $_" } }
        catch { Write-Output "   ERROR: $($_.Exception.InnerException.Message) $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { if ($doc) { try { $doc.Close([ref]0) } catch { } } }
        if ($ScratchTemplate) { "   scratch: $(Take-Scratch)"; if (-not $name.StartsWith('F')) { Set-Scratch $ScratchTemplate } }
        if ($Log) { Add-Content -LiteralPath $Log -Value "$(Get-Date -Format HH:mm:ss) $name done $($watch.ElapsedMilliseconds) ms" }
    }
}
finally {
    Stop-ConversionHarness
    foreach ($path in $Templates.Values) { Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue }
}
'done'
