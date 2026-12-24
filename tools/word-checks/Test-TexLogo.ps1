<#
.SYNOPSIS
Checks the TeX and LaTeX logos outside math (spec 20261223-tex-logo, W1-W8) in a hidden Word.
Close Word first. The conversion harness answers the add-in's message boxes automatically.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-TexLogo.ps1 -Configuration Release -Case W1,W3
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

# Character, Font.Size, Position, Spacing, then the run's w:position and w:spacing.
$tex = @('T 10.5 0 -1.75 0 -35', 'E 10.5 -2 -1.3 -4 -26', 'X 10.5 0 0 0 0')
$latex = @('L 10.5 0 -3.8 0 -76', 'A 7.5 2 -1.6 4 -32') + $tex
$tex12 = @('T 12 0 -2 0 -40', 'E 12 -3 -1.5 -6 -30', 'X 12 0 0 0 0')

function Test-Equal($actual, $expected, [string]$what) {
    if ("$actual" -cne "$expected") { $script:failures += "$($what): [$actual], expected [$expected]" }
}

# Return the range as one object, without enumerating its characters.
function Get-Slice($story, [int]$start, [int]$length = 0) {
    $range = $story.Duplicate
    $range.SetRange($start, $start + $length)
    return , $range
}

function Get-Letter($range) {
    $font = $range.Font
    $xml = [xml]$range.WordOpenXML
    $ns = New-Object Xml.XmlNamespaceManager($xml.NameTable)
    $ns.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
    $run = $xml.SelectSingleNode('//w:body//w:r[w:t]', $ns)
    if (!$run) { throw "No text run for [$($range.Text)] at $($range.Start)." }
    # Read only the current properties, excluding the old ones inside w:rPrChange.
    $position = [int]$run.SelectSingleNode('w:rPr/w:position/@w:val', $ns).Value
    $spacing = [int]$run.SelectSingleNode('w:rPr/w:spacing/@w:val', $ns).Value
    return "$($range.Text) $($font.Size) $($font.Position) $($font.Spacing) $position $spacing"
}

function Test-Letters($story, [int]$start, [string[]]$expected, [switch]$Bold) {
    for ($i = 0; $i -lt $expected.Count; $i++) {
        $letter = Get-Slice $story ($start + $i) 1
        Test-Equal (Get-Letter $letter) $expected[$i] "letter $i"
        if ($Bold) { Test-Equal $letter.Font.Bold -1 "letter $i bold" }
    }
}

function Get-Snapshot($doc, $target) {
    $parts = @()
    foreach ($first in $doc.StoryRanges) {
        for ($story = $first; $null -ne $story; $story = $story.NextStoryRange) {
            $parts += "story $($story.StoryType) [$(Format-StoryText $story.Text)]"
            foreach ($revision in $story.Revisions) { $parts += "  revision $($revision.Type) [$(Format-StoryText $revision.Range.Text)]" }
            foreach ($field in $story.Fields) { $parts += "  field $($field.Type) [$($field.Code.Text)]=[$(Format-StoryText $field.Result.Text)]" }
        }
    }
    # Font properties only: WordOpenXML of a range holding just a space ends Word's process in headers and
    # footnotes (docs/WORD-BEHAVIOR.md, "Text formatted as the TeX logos").
    foreach ($letter in $target.Paragraphs.Item(1).Range.Characters) {
        $font = $letter.Font
        $parts += "  [$(Format-StoryText $letter.Text)] $($font.Size) $($font.Position) $($font.Spacing) $($font.Name) $($font.Bold)"
    }
    $bookmarks = foreach ($bookmark in $doc.Bookmarks) {
        "bookmark $($bookmark.Name) $($bookmark.Range.StoryType) $($bookmark.Range.Start)-$($bookmark.Range.End)"
    }
    return ($parts + @($bookmarks | Sort-Object)) -join "`n"
}

function Set-MainText($doc, [string]$text, [single]$size = 10.5) {
    $doc.Content.Text = $text
    $doc.Content.Font.Size = $size
}

function Test-Conversion($range, [string]$expected = '') {
    $messages = Invoke-Conversion $range
    Test-Equal ($messages -join ' | ') $expected 'conversion messages'
}

function Test-MainLogo($doc, [switch]$Track) {
    Set-MainText $doc 'see \LaTeX here'
    $doc.TrackRevisions = [bool]$Track
    if ($Track) { $target = Get-Slice $doc.Content 4 6 }
    else { $target = Get-Slice $doc.Content 6 }
    $before = Get-Snapshot $doc $target
    Test-Conversion $target
    Test-Letters $doc.Content 4 $latex
    Test-Equal $doc.OMaths.Count 0 'equations'
    Test-Equal $doc.Fields.Count 0 'fields'
    if ($Track) {
        $revisions = foreach ($revision in $doc.Paragraphs.Item(1).Range.Revisions) {
            "$($revision.Type) [$($revision.Range.Text)]"
        }
        $expected = '1 [LATEX]', '2 [\LaTeX]', '3 [L]', '3 [A]', '3 [T]', '3 [E]'
        Test-Equal (($revisions | Sort-Object) -join ', ') (($expected | Sort-Object) -join ', ') 'revisions'
    }
    else {
        Test-Equal $doc.Content.Text "see LATEX here`r" 'main text'
        $selection = $script:HarnessWord.Selection
        Test-Equal $selection.StoryType 1 'caret story'
        Test-Equal $selection.Start 9 'caret before " here"'
        Test-Equal $selection.End $selection.Start 'collapsed caret'
    }
    $null = $doc.Undo(1)
    Test-Equal (Get-Snapshot $doc $doc.Content) $before 'after one undo'
}

function Get-StoryRange($doc, [string]$kind) {
    switch ($kind) {
        'Footnote' { return , $doc.Footnotes.Item(1).Range }
        'Header'   { return , $doc.Sections.Item(1).Headers.Item(1).Range }
        'TextBox'  { return , $doc.Shapes.Item(1).TextFrame.TextRange }
        'Comment'  { return , $doc.Comments.Item(1).Range }
    }
}

function Test-StoryLogo($doc, [string]$kind) {
    Set-MainText $doc 'body'
    $text = 'x \LaTeX x'
    switch ($kind) {
        'Footnote' { $note = $doc.Footnotes.Add((Get-Slice $doc.Content 3)); $note.Range.Text = $text }
        'Header'   { $doc.Sections.Item(1).Headers.Item(1).Range.Text = $text }
        'TextBox'  {
            $shape = $doc.Shapes.AddTextbox(1, 100, 300, 200, 50, (Get-Slice $doc.Content 0))
            $shape.TextFrame.TextRange.Text = $text
        }
        'Comment'  { $null = $doc.Comments.Add((Get-Slice $doc.Content 0 3), $text) }
    }
    $story = Get-StoryRange $doc $kind
    $story.Paragraphs.Item(1).Range.Font.Size = 10.5
    $offset = $story.Text.IndexOf('\LaTeX')
    if ($offset -lt 0) { throw "Missing command in $kind." }
    $start = $story.Start + $offset
    $before = Get-Snapshot $doc $story
    $caret = Get-Slice $story ($start + 2)
    if ($kind -eq 'Comment') {
        Test-Conversion $caret 'CorrectEqn: Conversion is not available in comments.'
    }
    else {
        Test-Conversion $caret
        $after = Get-StoryRange $doc $kind
        Test-Equal ($after.Text.Contains('x LATEX x')) $true "$kind text [$($after.Text)]"
        Test-Letters $after $start $latex
        $null = $doc.Undo(1)
    }
    Test-Equal (Get-Snapshot $doc (Get-StoryRange $doc $kind)) $before "$kind restored or unchanged"
}

$cases = [ordered]@{
    W1 = { Test-MainLogo $doc }
    W1T = {
        Set-MainText $doc 'see \LaTeX here'
        Test-Conversion (Get-Slice $doc.Content 6)
        $script:HarnessWord.Selection.TypeText('Z')
        Test-Equal $doc.Content.Text "see LATEXZ here`r" 'text after typing'
        Test-Letters $doc.Content 9 @('Z 10.5 0 0 0 0')
    }
    W2 = {
        Set-MainText $doc 'a \TeX{} b' 12
        (Get-Slice $doc.Content 2 1).Font.Bold = -1
        Test-Conversion (Get-Slice $doc.Content 2 6)
        Test-Equal $doc.Content.Text "a TEX b`r" 'main text'
        Test-Letters $doc.Content 2 $tex12 -Bold
    }
    W3 = { Test-MainLogo $doc -Track }
    W4 = { Test-StoryLogo $doc $variant }
    W4C = { Test-StoryLogo $doc 'Comment' }
    W5 = {
        Set-MainText $doc 'a b'
        $messages = Invoke-Paste (Get-Slice $doc.Content 2) '\TeX'
        Test-Equal $script:HarnessPasteResult $true 'paste result'
        Test-Equal ($messages -join ' | ') '' 'paste messages'
        Test-Equal $doc.Content.Text "a TEXb`r" 'main text'
        Test-Letters $doc.Content 2 $tex
    }
    W6 = {
        Set-MainText $doc 'see $\LaTeX$ here'
        $before = Get-Snapshot $doc $doc.Content
        $marker = "$([char]0x27E8)here$([char]0x27E9)"
        Test-Conversion (Get-Slice $doc.Content 7) ('CorrectEqn: Unsupported command: \LaTeX / ' + $marker + '\LaTeX')
        Test-Equal (Get-Snapshot $doc $doc.Content) $before 'unchanged inside math'
    }
    W7 = {
        Set-MainText $doc 'see \LaTeXe here'
        $before = Get-Snapshot $doc $doc.Content
        Test-Conversion (Get-Slice $doc.Content 6) 'CorrectEqn: No equation to convert was found at the cursor.'
        Test-Equal (Get-Snapshot $doc $doc.Content) $before 'unchanged longer command'
    }
    W8 = {
        Set-MainText $doc 'see $a$ here'
        Test-Conversion (Get-Slice $doc.Content 4 3)
        Test-Equal $doc.OMaths.Count 1 'initial equation'
        $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
        $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
        $constructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
        $coversWhole = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
        $read = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
        $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
        $equation = $doc.OMaths.Item(1)
        $equation.Range.Select()
        $covers = $coversWhole.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
        $conditions = $constructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
        $arguments = [object[]]@($equation, $conditions, $null, $false)
        $null = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags).Invoke($null, @())
        Test-Equal ($read.Invoke($null, $arguments)) $null 'ReadEquation refusal'
        $equation.Range.Select()
        $result = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, '\TeX', $true, $conditions))
        if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
        $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
        Test-Equal $result $true 'InsertFromEditor result'
        Test-Equal ($messages -join ' | ') '' 'replacement messages'
        Test-Equal $doc.Content.Text "see TEX here`r" 'main text'
        Test-Equal $doc.OMaths.Count 0 'remaining equations'
        Test-Letters $doc.Content 4 $tex
        $fontName = (Get-Slice $doc.Content 0 1).Font.Name
        for ($i = 0; $i -lt $tex.Count; $i++) {
            $letter = Get-Slice $doc.Content (4 + $i) 1
            Test-Equal $letter.Font.Italic 0 "letter $i italic"
            Test-Equal $letter.Font.Name $fontName "letter $i font name"
        }
    }
}

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        $variants = if ($name -eq 'W4') { 'Footnote', 'Header', 'TextBox' } else { 'Main' }
        foreach ($variant in $variants) {
            $doc = $script:HarnessWord.Documents.Add()
            try {
                $doc.ActiveWindow.View.Type = 3 # print layout
                $doc.TrackRevisions = $false
                & $cases[$name]
            }
            catch { $script:failures += "HARNESS ERROR: $($variant): $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
            finally { $doc.Close([ref]0) }
        }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
