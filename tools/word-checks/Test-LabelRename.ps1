<#
.SYNOPSIS
Checks renaming a label from the Labels window (spec 20261220-rename-label, section 7, A2-A11, and
spec 20261220-anchor-label-rows, A10 in the case Anchor) with the built add-in
in a hidden Word.

.DESCRIPTION
Builds documents, converts LaTeX with the add-in's real code (tools/harness/ConversionHarness.ps1), and calls the add-in's
EquationLabelView.ReadRows and EquationLabelView.RenameLabel by reflection, as the Labels window does. Prints one
block per case with a FAIL line for each deviation from the expected result; the last line counts the failed cases,
and the exit code is 1 when there is any.
"Unchanged" compares a snapshot of the document: every story's text and revisions (type and text), every field's
type, code and result, and the bookmarks (name, story and range).
With -ShowSetup each case also prints the snapshot of its document before the rename. When the built add-in has no
RenameLabel, every case runs its setup and fails at the rename.
Word must not be running. Message boxes the add-in shows are answered automatically and may flash on screen.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-LabelRename.ps1 -Configuration Debug
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-LabelRename.ps1 -Case Rename,Tracked -ShowSetup
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @(),
    [switch]$ShowSetup
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

# Math italic letters as the converter writes tag text. Code points: Windows PowerShell 5.1 reads a script without a
# BOM as ANSI.
function Get-Italic([char]$letter) { [char]::ConvertFromUtf32(0x1D434 + [int]$letter - [int][char]'A') }

$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'

function Get-RowValue($row, [string]$name) { $row.GetType().GetProperty($name, $script:flags).GetValue($row) }

# The add-in's numbered rows of the equations in the range, as plain objects.
function Get-Rows($range) {
    $rows = $script:ReadRows.Invoke($null, [object[]]@($range))
    $result = @()
    foreach ($row in $rows) {
        $result += [pscustomobject]@{ Row = $row; Number = [string](Get-RowValue $row 'Number'); Label = Get-RowValue $row 'Label' }
    }
    return , $result
}

# The rows of the whole story that holds the range.
function Get-StoryRows($range) {
    $whole = $range.Duplicate
    $null = $whole.Expand(6) # wdStory
    return , (Get-Rows $whole)
}

function Get-RowWithLabel($range, [string]$label) {
    $row = @((Get-StoryRows $range) | Where-Object { $_.Label -eq $label })
    if ($row.Count -ne 1) {
        $all = @((Get-StoryRows $range) | ForEach-Object { "($($_.Number)) $($_.Label)" })
        throw "Setup: $($row.Count) rows with the label $label in story $($range.StoryType) (rows: $($all -join ', '))."
    }
    return $row[0]
}

# The selection as its story and the text before it and in it. Not as positions: rewriting a field code makes the
# field one character shorter, which moves every later position of its story.
function Get-Selection {
    $selection = $script:HarnessWord.Selection
    $before = $selection.Range.Duplicate
    $null = $before.Expand(6) # wdStory
    $before.SetRange($before.Start, $selection.Start)
    return "story $($selection.StoryType) after [$(Format-StoryText $before.Text)] selected [$(Format-StoryText $selection.Text)]"
}

# Calls RenameLabel; adds a failure when the selection changed.
function Rename-Label($row, [string]$label) {
    if ($null -eq $script:RenameLabel) { throw 'EquationLabelView.RenameLabel not found in the built add-in.' }
    $selection = Get-Selection
    $result = $script:RenameLabel.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $row.Row, $label))
    Test-Equal (Get-Selection) $selection 'selection after RenameLabel'
    return $result
}

# Converts the whole paragraph (without its mark).
function Convert-Paragraph($paragraph) {
    $range = $paragraph.Duplicate
    $range.SetRange($paragraph.Start, $paragraph.End - 1)
    $messages = Invoke-Conversion $range
    if ($messages) { throw "Conversion messages: $($messages -join ' | ')" }
}

# Selects the range, trying again for a while: in a hidden Word, Range.Select() into a text box just written
# sometimes leaves the selection in the main text.
function Select-Range($range) {
    $selection = $script:HarnessWord.Selection
    for ($try = 1; $try -le 20; $try++) {
        $range.Select()
        if ($selection.StoryType -eq $range.StoryType -and $selection.Start -eq $range.Start -and $selection.End -eq $range.End) { return }
        Start-Sleep -Milliseconds 100
    }
    throw "Setup: could not select $($range.Start)-$($range.End) in story $($range.StoryType)."
}

# Converts the first occurrence of the text in the range's story.
function Convert-Text($story, [string]$text) {
    $range = $story.Duplicate
    $null = $range.Expand(6) # wdStory
    if (-not $range.Find.Execute($text.Replace('^', '^^'))) { throw "Not found in story $($story.StoryType): $text" }
    Select-Range $range
    $messages = Invoke-Conversion $range
    if ($messages) { throw "Conversion messages for $text in story $($story.StoryType): $($messages -join ' | ')" }
}

function New-Document([string[]]$lines) {
    $doc = $script:HarnessWord.Documents.Add()
    $doc.ActiveWindow.View.Type = 3 # print layout, so headers, footers and comments can take a selection
    $doc.Content.Text = $lines -join "`r"
    return $doc
}

function Get-Stories($doc) {
    $stories = @()
    foreach ($story in $doc.StoryRanges) {
        for ($current = $story; $null -ne $current; $current = $current.NextStoryRange) { $stories += $current }
    }
    return $stories
}

function Get-FieldRange($field) {
    $range = $field.Code.Duplicate
    $range.SetRange($field.Code.Start - 1, $field.Result.End + 1)
    return $range
}

# Every story's text and revisions, every field (type, code, result), then the bookmarks sorted by name.
function Get-Snapshot($doc) {
    $parts = @()
    foreach ($story in (Get-Stories $doc)) {
        $parts += "story $($story.StoryType) [$(Format-StoryText $story.Text)]"
        foreach ($revision in $story.Revisions) { $parts += "  revision $($revision.Type) [$(Format-StoryText $revision.Range.Text)]" }
        foreach ($field in $story.Fields) { $parts += "  field $($field.Type) [$($field.Code.Text)]=[$(Format-StoryText $field.Result.Text)]" }
    }
    $bookmarks = @()
    foreach ($bookmark in $doc.Bookmarks) { $bookmarks += "bookmark $($bookmark.Name) $($bookmark.Range.StoryType) $($bookmark.Range.Start)-$($bookmark.Range.End)" }
    return (@($parts) + @($bookmarks | Sort-Object)) -join "`n"
}

# The snapshot expected after renaming the bookmark old to new: the codes of the references and the bookmark's name.
function Get-RenamedSnapshot([string]$snapshot, [string]$old, [string]$new) {
    $lines = $snapshot.Replace("[$(Get-ReferenceCode $old)]", "[$(Get-ReferenceCode $new)]") -split "`n"
    $lines = $lines | ForEach-Object { if ($_ -eq "bookmark $old" -or $_.StartsWith("bookmark $old ")) { "bookmark $new" + $_.Substring("bookmark $old".Length) } else { $_ } }
    $other = @($lines | Where-Object { -not $_.StartsWith('bookmark ') })
    $bookmarks = @($lines | Where-Object { $_.StartsWith('bookmark ') } | Sort-Object)
    return ($other + $bookmarks) -join "`n"
}

function Get-ReferenceCode([string]$name) { " REF $name \h \* CHARFORMAT " }
function Get-PageReferenceCode([string]$name) { ' PAGEREF ' + $name + ' \h \* CHARFORMAT ' }

function Update-AllFields($doc) { foreach ($story in (Get-Stories $doc)) { $null = $story.Fields.Update() } }

function Save-AndReopen($doc) {
    $saved = Join-Path $script:persistFolder 'case.docx'
    $copy = Join-Path $script:persistFolder 'copy.docx'
    $doc.SaveAs2([string]$saved, 16) # wdFormatXMLDocument
    Copy-Item $saved $copy -Force
    return $script:HarnessWord.Documents.Open([string]$copy)
}

function Test-Equal($actual, $expected, [string]$what) {
    if ("$actual" -ne "$expected") { $script:failures += "${what}: [$actual], expected [$expected]" }
}

# Compares snapshots line by line, so that a failure names the lines that differ.
function Test-Snapshot([string]$actual, [string]$expected, [string]$what) {
    if ($actual -eq $expected) { return }
    $differences = Compare-Object @($expected -split "`n") @($actual -split "`n") |
        ForEach-Object { "$(if ($_.SideIndicator -eq '=>') { 'got' } else { 'expected' }) $($_.InputObject)" }
    $script:failures += "${what}: $($differences -join ' | ')"
}

function Show-Setup($doc) {
    # Write-Host: a case's output is its document.
    if ($ShowSetup) { foreach ($line in ((Get-Snapshot $doc) -split "`n")) { Write-Host "  setup: $line" } }
}

# Adds a field the way the add-in's conversion adds a reference, at the end of the story's text (before its last
# paragraph mark); with -Parenthesized, between parentheses as \eqref.
function Add-ReferenceField($story, [string]$code, [switch]$Parenthesized) {
    $at = $story.Duplicate
    $end = $story.End
    if ($story.Characters.Last.Text -eq "`r") { $end-- }
    $at.SetRange($end, $end)
    if ($Parenthesized) {
        $at.InsertAfter('()')
        $at.SetRange($end + 1, $end + 1)
    }
    $field = $at.Fields.Add($at, -1, $code.Trim(), $false) # wdFieldEmpty
    $null = $field.Update()
    return $field
}

# The field's result with the characters just before and after the field (\eqref's parentheses).
function Get-ShownReference($field) {
    $range = $field.Code.Duplicate
    $range.SetRange($field.Code.Start - 2, $field.Code.Start - 1)
    $before = $range.Text
    $range.SetRange($field.Result.End + 1, $field.Result.End + 2)
    return "$before$($field.Result.Text)$($range.Text)"
}

function Get-Fields($doc, [string]$code) {
    $fields = @()
    foreach ($story in (Get-Stories $doc)) { foreach ($field in $story.Fields) { if ($field.Code.Text -eq $code) { $fields += $field } } }
    return , $fields
}

$labelA = '\begin{equation}x\label{eq:a}\end{equation}'
$oldName = 'CEq_eq_ca'
$newName = 'CEq_eq_cc'

# A2's document: eq:a and eq:ab, \eqref{eq:a} in the main text, a footnote, an endnote, a comment, a text box, the
# primary header and footer, and \ref{eq:ab} in the main text. Conversion is refused in comments, so the comment's
# reference is added as the conversion adds it (Fields.Add with the exact code, then an update).
function New-RenameDocument {
    $doc = New-Document @($labelA, '\begin{equation}y\label{eq:ab}\end{equation}', 'see \eqref{eq:a} and \ref{eq:ab} here', 'end')
    Convert-Paragraph $doc.Paragraphs.Item(1).Range
    Convert-Paragraph $doc.Paragraphs.Item(2).Range
    Convert-Text $doc.Paragraphs.Item(3).Range '\eqref{eq:a}'
    Convert-Text $doc.Paragraphs.Item(3).Range '\ref{eq:ab}'
    $end = $doc.Paragraphs.Item(4).Range.End - 1
    $null = $doc.Footnotes.Add($doc.Range($end, $end))
    $doc.Footnotes.Item(1).Range.Text = 'note \eqref{eq:a} here'
    Convert-Text $doc.Footnotes.Item(1).Range '\eqref{eq:a}'
    $end = $doc.Paragraphs.Item(4).Range.End - 1
    $null = $doc.Endnotes.Add($doc.Range($end, $end))
    $doc.Endnotes.Item(1).Range.Text = 'endnote \eqref{eq:a} here'
    Convert-Text $doc.Endnotes.Item(1).Range '\eqref{eq:a}'
    $comment = $doc.Comments.Add($doc.Range($doc.Paragraphs.Item(4).Range.Start, $doc.Paragraphs.Item(4).Range.Start + 3), 'comment ')
    $null = Add-ReferenceField $comment.Range (Get-ReferenceCode $oldName) -Parenthesized
    # Anchored in the last paragraph: with the default anchor, ReadRows did not list equation (1) here (2026-12-20).
    $shape = $doc.Shapes.AddTextbox(1, 100, 300, 300, 100, $doc.Paragraphs.Last.Range)
    $shape.TextFrame.TextRange.Text = 'box \eqref{eq:a} here'
    Convert-Text $shape.TextFrame.TextRange '\eqref{eq:a}'
    $doc.Sections.Item(1).Headers.Item(1).Range.Text = 'head \eqref{eq:a} here'
    Convert-Text $doc.Sections.Item(1).Headers.Item(1).Range '\eqref{eq:a}'
    $doc.Sections.Item(1).Footers.Item(1).Range.Text = 'foot \eqref{eq:a} here'
    Convert-Text $doc.Sections.Item(1).Footers.Item(1).Range '\eqref{eq:a}'
    $references = Get-Fields $doc (Get-ReferenceCode $oldName)
    if ($references.Count -ne 7) { throw "Setup: $($references.Count) references to eq:a, expected 7." }
    foreach ($field in $references) { if ((Get-ShownReference $field) -ne '(1)') { throw "Setup: a reference to eq:a shows [$(Get-ShownReference $field)]." } }
    Show-Setup $doc
    return $doc
}

# A document with eq:a and one \eqref{eq:a} in the main text; the setup block runs on it before the reference is
# converted (with the document and the reference's paragraph range), and returns nothing.
function New-ReferenceDocument([scriptblock]$beforeReference = {}, [scriptblock]$afterReference = {}, [switch]$TrackEquation) {
    $doc = New-Document @($labelA, 'see \eqref{eq:a} here', 'other words', 'end')
    $doc.TrackRevisions = [bool]$TrackEquation
    Convert-Paragraph $doc.Paragraphs.Item(1).Range
    $doc.TrackRevisions = $false
    & $beforeReference $doc
    Convert-Text $doc.Paragraphs.Item(2).Range '\eqref{eq:a}'
    $doc.TrackRevisions = $false
    & $afterReference $doc
    $doc.TrackRevisions = $false
    return $doc
}

function New-PageReferenceDocument {
    $doc = New-ReferenceDocument
    $doc.Paragraphs.Item(3).Range.InsertBefore('see \pageref{eq:a} and ')
    Convert-Text $doc.Paragraphs.Item(3).Range '\pageref{eq:a}'
    $fields = $doc.Paragraphs.Item(3).Range.Fields
    if ($fields.Count -ne 1 -or $fields.Item(1).Type -ne 37 -or
        $fields.Item(1).Code.Text -cne (Get-PageReferenceCode $oldName) -or $fields.Item(1).Result.Text -ne '1') {
        throw 'Setup: expected one PAGEREF field to eq:a showing 1.'
    }
    return $doc
}

# Spec 20261220-anchor-label-rows A10: a document with eq:a as paragraph 2 and \eqref{eq:a} in paragraph 3, both
# converted, then a text box reading "box" anchored in the equation's paragraph (issue #6).
function New-AnchorDocument {
    $doc = New-Document @('intro', $labelA, 'see \eqref{eq:a}')
    Convert-Paragraph $doc.Paragraphs.Item(2).Range
    Convert-Text $doc.Paragraphs.Item(3).Range '\eqref{eq:a}'
    $shape = $doc.Shapes.AddTextbox(1, 100, 300, 200, 50, $doc.Paragraphs.Item(2).Range)
    $shape.TextFrame.TextRange.Text = 'box'
    $types = (@($doc.Paragraphs.Item(2).Range.OMaths.Item(1).Functions) | ForEach-Object { $_.Type }) -join ','
    if ($types -ne '20,6') { throw "Setup: the equation's functions are $types, expected 20,6." }
    Show-Setup $doc
    return $doc
}

# The text box stays: one shape, its text "box", its anchor in paragraph 2.
function Test-BoxStays($doc, [string]$what) {
    Test-Equal $doc.Shapes.Count 1 "${what}: shapes"
    if ($doc.Shapes.Count -ne 1) { return }
    $shape = $doc.Shapes.Item(1)
    Test-Equal ($shape.TextFrame.TextRange.Text -replace "`r$", '') 'box' "${what}: text box text"
    $paragraph = $doc.Paragraphs.Item(2).Range
    $anchor = $shape.Anchor
    if ($anchor.Start -lt $paragraph.Start -or $anchor.End -gt $paragraph.End) {
        $script:failures += "${what}: anchor at $($anchor.Start)-$($anchor.End), outside paragraph 2 at $($paragraph.Start)-$($paragraph.End)"
    }
}

# Renames eq:a to eq:c and expects the message, with the document unchanged.
function Test-Refused($doc, [string]$expected, [string]$label = 'eq:c') {
    # Read once first: the text of a field whose code was set with Track Changes on (W5) changes from its result to
    # its codes when the document is first read after that (2026-12-20), without the add-in.
    $null = Get-Snapshot $doc
    Show-Setup $doc
    $before = Get-Snapshot $doc
    if ((Get-Snapshot $doc) -ne $before) { throw 'Setup: two snapshots in a row differ.' }
    $row = Get-RowWithLabel $doc.Paragraphs.Item(1).Range 'eq:a'
    Test-Equal (Rename-Label $row $label) $expected "RenameLabel [$label]"
    Test-Snapshot (Get-Snapshot $doc) $before "unchanged after [$label]"
}

$ellipsis = [string][char]0x2026
$trackedMessage = 'Cannot rename the label eq:a: the equation or a reference to it has tracked changes.'
$otherMessage = 'Cannot rename the label eq:a: a field that is not a CorrectEqn reference uses the bookmark CEq_eq_ca.'

$cases = [ordered]@{
    # A2: references in every kind of story are renamed; nothing else changes; an update keeps the results.
    Rename = {
        $doc = New-RenameDocument
        $before = Get-Snapshot $doc
        $row = Get-RowWithLabel $doc.Paragraphs.Item(1).Range 'eq:a'
        Test-Equal (Rename-Label $row 'eq:c') $null 'RenameLabel result'
        $expected = Get-RenamedSnapshot $before $oldName $newName
        Test-Snapshot (Get-Snapshot $doc) $expected 'after the rename'
        Test-Equal $doc.Bookmarks.Exists($oldName) $false "bookmark $oldName exists"
        $references = Get-Fields $doc (Get-ReferenceCode $newName)
        Test-Equal $references.Count 7 'references with the new code'
        foreach ($field in $references) { Test-Equal (Get-ShownReference $field) '(1)' "reference in story $($field.Code.StoryType)" }
        Test-Equal (Get-Fields $doc (Get-ReferenceCode 'CEq_eq_cab'))[0].Result.Text '2' 'the \ref{eq:ab} reference'
        Test-Equal (@((Get-Rows $doc.Paragraphs.Item(1).Range) | ForEach-Object { $_.Label }) -join ',') 'eq:c' 'labels of the first equation'
        Update-AllFields $doc
        Test-Snapshot (Get-Snapshot $doc) $expected 'after updating every field'
        return $doc
    }
    # Spec 20261223-pageref P8: the two references keep their field types and results.
    PageReference = {
        $doc = New-PageReferenceDocument
        Show-Setup $doc
        $before = Get-Snapshot $doc
        $expected = (Get-RenamedSnapshot $before $oldName $newName).Replace((Get-PageReferenceCode $oldName), (Get-PageReferenceCode $newName))
        $row = Get-RowWithLabel $doc.Paragraphs.Item(1).Range 'eq:a'
        Test-Equal (Rename-Label $row 'eq:c') $null 'RenameLabel result'
        Test-Equal $doc.Bookmarks.Exists($oldName) $false "bookmark $oldName exists"
        Test-Equal (Get-Fields $doc (Get-ReferenceCode $newName)).Count 1 'renamed REF fields'
        Test-Equal ((Get-Snapshot $doc) -ceq $expected) $true 'exact snapshot after the rename'
        Update-AllFields $doc
        Test-Equal ((Get-Snapshot $doc) -ceq $expected) $true 'exact snapshot after updating every field'
        return $doc
    }
    # A3: one undo restores the document.
    Undo = {
        $doc = New-RenameDocument
        $before = Get-Snapshot $doc
        $row = Get-RowWithLabel $doc.Paragraphs.Item(1).Range 'eq:a'
        Test-Equal (Rename-Label $row 'eq:c') $null 'RenameLabel result'
        $null = $doc.Undo(1)
        Test-Snapshot (Get-Snapshot $doc) $before 'after one undo'
        return $doc
    }
    # A4: the new bookmark and codes are saved.
    Reopen = {
        $doc = New-RenameDocument
        $before = Get-Snapshot $doc
        $row = Get-RowWithLabel $doc.Paragraphs.Item(1).Range 'eq:a'
        Test-Equal (Rename-Label $row 'eq:c') $null 'RenameLabel result'
        $expected = @((Get-RenamedSnapshot $before $oldName $newName) -split "`n" | Where-Object { $_ -match '^(  field|bookmark) ' })
        $reopened = Save-AndReopen $doc
        try {
            $actual = @((Get-Snapshot $reopened) -split "`n" | Where-Object { $_ -match '^(  field|bookmark) ' })
            Test-Snapshot ($actual -join "`n") ($expected -join "`n") 'fields and bookmarks after reopening'
        }
        finally { $reopened.Close([ref]0) }
        return $doc
    }
    # A5: refused labels.
    Invalid = {
        $doc = New-RenameDocument
        $long = 'a' * 37
        $refusals = [ordered]@{
            '' = 'Enter a label.'
            'a{b' = "This label cannot be referenced with \ref{$ellipsis}: a{b"
            $long = "Label is too long (maximum 36 encoded characters): $long"
            'eq:ab' = 'Label already used: eq:ab'
        }
        foreach ($label in $refusals.Keys) { Test-Refused $doc $refusals[$label] $label }
        return $doc
    }
    # A6: the same label changes nothing.
    Same = {
        $doc = New-RenameDocument
        Test-Refused $doc $null 'eq:a'
        return $doc
    }
    # A7: Track Changes on.
    Tracking = {
        $doc = New-RenameDocument
        $doc.TrackRevisions = $true
        Test-Refused $doc 'Labels cannot be renamed while changes are being tracked.'
        Test-Equal $doc.TrackRevisions $true 'Track Changes after the refusal'
        $doc.TrackRevisions = $false
        return $doc
    }
    # A8: tracked changes on the equation or a reference.
    Tracked = {
        $variants = [ordered]@{
            inserted = { New-ReferenceDocument -beforeReference { param($doc) $doc.TrackRevisions = $true } }
            deleted = { New-ReferenceDocument -afterReference { param($doc)
                    $doc.TrackRevisions = $true
                    $null = (Get-FieldRange (Get-Fields $doc (Get-ReferenceCode $oldName))[0]).Delete()
                } }
            bold = { New-ReferenceDocument -afterReference { param($doc)
                    $doc.TrackRevisions = $true
                    (Get-FieldRange (Get-Fields $doc (Get-ReferenceCode $oldName))[0]).Bold = $true
                } }
            pagebold = {
                $doc = New-PageReferenceDocument
                $doc.TrackRevisions = $true
                (Get-FieldRange $doc.Paragraphs.Item(3).Range.Fields.Item(1)).Bold = $true
                $doc.TrackRevisions = $false
                $doc
            }
            equation = { New-ReferenceDocument -TrackEquation }
            footnote = {
                $doc = New-Document @($labelA, 'other words', 'end')
                Convert-Paragraph $doc.Paragraphs.Item(1).Range
                $end = $doc.Paragraphs.Item(2).Range.End - 1
                $null = $doc.Footnotes.Add($doc.Range($end, $end))
                $doc.Footnotes.Item(1).Range.Text = 'note \eqref{eq:a} here'
                $doc.TrackRevisions = $true
                Convert-Text $doc.Footnotes.Item(1).Range '\eqref{eq:a}'
                $doc.TrackRevisions = $false
                $doc
            }
        }
        foreach ($name in $variants.Keys) {
            $doc = $null
            try {
                $doc = & $variants[$name]
                $count = 0
                foreach ($story in (Get-Stories $doc)) { $count += $story.Revisions.Count }
                if ($count -eq 0) { throw 'Setup: no tracked change.' }
                $failed = $script:failures.Count
                Test-Refused $doc $trackedMessage
                for ($i = $failed; $i -lt $script:failures.Count; $i++) { $script:failures[$i] = "${name}: $($script:failures[$i])" }
            }
            catch { $script:failures += "${name}: HARNESS ERROR: $($_.Exception.Message)" }
            finally { if ($null -ne $doc) { $doc.Close([ref]0) } }
        }
        return $null
    }
    # A9: a tracked change elsewhere does not stop the rename.
    TrackedElsewhere = {
        $doc = New-ReferenceDocument -afterReference { param($doc)
            $doc.TrackRevisions = $true
            $doc.Paragraphs.Item(3).Range.InsertBefore('typed ')
        }
        Show-Setup $doc
        $before = Get-Snapshot $doc
        if ($doc.Revisions.Count -ne 1) { throw "Setup: $($doc.Revisions.Count) revisions, expected 1." }
        $row = Get-RowWithLabel $doc.Paragraphs.Item(1).Range 'eq:a'
        Test-Equal (Rename-Label $row 'eq:c') $null 'RenameLabel result'
        Test-Snapshot (Get-Snapshot $doc) (Get-RenamedSnapshot $before $oldName $newName) 'after the rename'
        return $doc
    }
    # A10: another field that uses the bookmark.
    OtherFields = {
        $variants = [ordered]@{
            ref = { param($doc) $null = Add-ReferenceField $doc.Paragraphs.Item(3).Range " REF $oldName \h " }
            pageref = { param($doc) $null = Add-ReferenceField $doc.Paragraphs.Item(3).Range " PAGEREF $oldName \h " }
            recoded = { param($doc)
                $field = Add-ReferenceField $doc.Paragraphs.Item(3).Range (Get-ReferenceCode $oldName)
                $doc.TrackRevisions = $true
                $field.Code.Text = Get-ReferenceCode $oldName
                $doc.TrackRevisions = $false
                $codes = @(Get-Fields $doc (Get-ReferenceCode $oldName))
                if ($codes.Count -ne 1) { throw "Setup: $($codes.Count) fields with the exact code after recoding, expected 1." }
            }
        }
        foreach ($name in $variants.Keys) {
            $doc = $null
            try {
                $doc = New-ReferenceDocument -afterReference $variants[$name]
                if ($doc.Fields.Count -lt 3) { throw "Setup: $($doc.Fields.Count) fields." }
                $failed = $script:failures.Count
                Test-Refused $doc $otherMessage
                for ($i = $failed; $i -lt $script:failures.Count; $i++) { $script:failures[$i] = "${name}: $($script:failures[$i])" }
            }
            catch { $script:failures += "${name}: HARNESS ERROR: $($_.Exception.Message)" }
            finally { if ($null -ne $doc) { $doc.Close([ref]0) } }
        }
        return $null
    }
    # A11: tags, a row of an align, an equation in a footnote.
    Kinds = {
        $doc = New-Document @('x\tag{A}\label{eq:t}', '\begin{align}a\label{eq:p}\\b\label{eq:q}\end{align}',
            'see \eqref{eq:t}, \eqref{eq:p}, \eqref{eq:q} and \eqref{eq:f} here', 'end')
        Convert-Paragraph $doc.Paragraphs.Item(1).Range
        Convert-Paragraph $doc.Paragraphs.Item(2).Range
        $end = $doc.Paragraphs.Item(4).Range.End - 1
        $null = $doc.Footnotes.Add($doc.Range($end, $end))
        # Not the note's first paragraph: a display equation there is refused (it holds the note's reference mark).
        $doc.Footnotes.Item(1).Range.Text = "intro`r\[ y \tag{B}\label{eq:f} \]"
        Convert-Paragraph $doc.Footnotes.Item(1).Range.Paragraphs.Item(2).Range
        foreach ($label in 'eq:t', 'eq:p', 'eq:q', 'eq:f') { Convert-Text $doc.Paragraphs.Item(3).Range "\eqref{$label}" }
        Show-Setup $doc
        Test-Equal (Format-StoryText $doc.Paragraphs.Item(3).Range.Text) "see ($(Get-Italic 'A')), (1), (2) and ($(Get-Italic 'B')) here$([char]0x00B6)" 'references before'
        $expected = Get-Snapshot $doc
        $renames = @(
            @{ Range = $doc.Paragraphs.Item(1).Range; Old = 'eq:t'; New = 'eq:t2'; OldName = 'CEq_eq_ct'; NewName = 'CEq_eq_ct2' },
            @{ Range = $doc.Paragraphs.Item(2).Range; Old = 'eq:q'; New = 'eq:q2'; OldName = 'CEq_eq_cq'; NewName = 'CEq_eq_cq2' },
            @{ Range = $doc.Footnotes.Item(1).Range; Old = 'eq:f'; New = 'eq:f2'; OldName = 'CEq_eq_cf'; NewName = 'CEq_eq_cf2' })
        foreach ($rename in $renames) {
            $row = Get-RowWithLabel $rename.Range $rename.Old
            Test-Equal (Rename-Label $row $rename.New) $null "RenameLabel $($rename.Old)"
            $expected = Get-RenamedSnapshot $expected $rename.OldName $rename.NewName
            Test-Snapshot (Get-Snapshot $doc) $expected "after renaming $($rename.Old)"
        }
        Test-Equal (Format-StoryText $doc.Paragraphs.Item(3).Range.Text) "see ($(Get-Italic 'A')), (1), (2) and ($(Get-Italic 'B')) here$([char]0x00B6)" 'references after'
        return $doc
    }
    # Spec 20261220-anchor-label-rows A10: renaming the label of an anchored equation; undo; reopen.
    Anchor = {
        $doc = New-AnchorDocument
        $before = Get-Snapshot $doc
        $range = $doc.Bookmarks.Item($oldName).Range
        $oldRange = "$($range.Start)-$($range.End)"
        $row = Get-RowWithLabel $doc.Paragraphs.Item(2).Range 'eq:a'
        Test-Equal (Rename-Label $row 'eq:c') $null 'RenameLabel result'
        Test-Snapshot (Get-Snapshot $doc) (Get-RenamedSnapshot $before $oldName $newName) 'after the rename'
        Test-Equal $doc.Bookmarks.Exists($oldName) $false "bookmark $oldName exists"
        if ($doc.Bookmarks.Exists($newName)) {
            $range = $doc.Bookmarks.Item($newName).Range
            Test-Equal "$($range.Start)-$($range.End)" $oldRange "range of $newName"
        }
        else { $script:failures += "bookmark $newName missing" }
        Test-Equal (Get-Fields $doc (Get-ReferenceCode $newName)).Count 1 'references with the new code'
        $shown = "see (1)$([char]0x00B6)"
        Test-Equal (Format-StoryText $doc.Paragraphs.Item(3).Range.Text) $shown 'reference after the rename'
        Test-Equal (@((Get-Rows $doc.Paragraphs.Item(2).Range) | ForEach-Object { $_.Label }) -join ',') 'eq:c' 'labels after the rename'
        Test-BoxStays $doc 'after the rename'
        Update-AllFields $doc
        Test-Equal (Format-StoryText $doc.Paragraphs.Item(3).Range.Text) $shown 'reference after updating the fields'
        Test-BoxStays $doc 'after updating the fields'
        $reopened = Save-AndReopen $doc
        try {
            Test-Equal $reopened.Bookmarks.Exists($newName) $true "after reopening: bookmark $newName exists"
            Test-Equal (Get-Fields $reopened (Get-ReferenceCode $newName)).Count 1 'after reopening: references with the new code'
            Test-Equal (Format-StoryText $reopened.Paragraphs.Item(3).Range.Text) $shown 'after reopening: reference'
            Test-Equal (@((Get-Rows $reopened.Paragraphs.Item(2).Range) | ForEach-Object { $_.Label }) -join ',') 'eq:c' 'after reopening: labels'
            Test-BoxStays $reopened 'after reopening'
        }
        finally { $reopened.Close([ref]0) }
        $doc.Close([ref]0)

        $doc = New-AnchorDocument
        $before = Get-Snapshot $doc
        $row = Get-RowWithLabel $doc.Paragraphs.Item(2).Range 'eq:a'
        Test-Equal (Rename-Label $row 'eq:c') $null 'RenameLabel result (undo document)'
        $null = $doc.Undo(1)
        Test-Snapshot (Get-Snapshot $doc) $before 'after one undo'
        Test-BoxStays $doc 'after one undo'
        return $doc
    }
}

# powershell -File passes "-Case A,B" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$persistFolder = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqnRenameCheck'
$null = New-Item -ItemType Directory -Force $persistFolder
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $view = $addin.GetType('CorrectEqn.Numbering.EquationLabelView')
    $ReadRows = $view.GetMethod('ReadRows', $flags)
    $RenameLabel = $view.GetMethod('RenameLabel', $flags)
    if ($null -eq $ReadRows) { throw 'EquationLabelView.ReadRows not found in the built add-in.' }
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        $doc = $null
        try { $doc = & $cases[$name] }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally {
            if ($null -ne $doc) { $doc.Close([ref]0) }
            Remove-Item (Join-Path $persistFolder '*.docx') -ErrorAction SilentlyContinue
        }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
