<#
.SYNOPSIS
Checks adding a label to a converted numbered equation (spec 20261212-label-addition, section 7, A2-A11, and
spec 20261220-anchor-label-rows, A1-A7 and A9 in the case Anchors) with the built add-in in a hidden Word.

.DESCRIPTION
Builds documents, converts LaTeX with the add-in's real code (tools/harness/ConversionHarness.ps1), and calls the add-in's
EquationLabelView.ReadRows and EquationLabelView.AddLabel by reflection, as the Labels window does. Prints one block
per case with a FAIL line for each deviation from the expected result; the last line counts the failed cases, and
the exit code is 1 when there is any.
Word must not be running. Message boxes the add-in shows are answered automatically and may flash on screen.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-LabelAddition.ps1 -Configuration Debug
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-LabelAddition.ps1 -Case Tags,Stories
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

# Math italic letters in legacy numbers and math within tags. Windows PowerShell 5.1 reads a script without a
# BOM as ANSI.
function Get-Italic([char]$letter) { [char]::ConvertFromUtf32(0x1D434 + [int]$letter - [int][char]'A') }

$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'

function Get-RowValue($row, [string]$name) { $row.GetType().GetProperty($name, $script:flags).GetValue($row) }

# The add-in's numbered rows of the equations in the range, as plain objects.
function Get-Rows($range) {
    $rows = $script:ReadRows.Invoke($null, [object[]]@($range))
    $result = @()
    foreach ($row in $rows) {
        $number = Get-RowValue $row 'NumberRange'
        $result += [pscustomobject]@{
            Row = $row; Number = [string](Get-RowValue $row 'Number'); Label = Get-RowValue $row 'Label'
            Start = $number.Start; End = $number.End; StoryType = $number.StoryType
        }
    }
    return , $result
}

function Add-Label($row, [string]$label) {
    $result = $script:AddLabel.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $row.Row, $label))
    return $result
}

# Converts the whole paragraph (without its mark) of the given range's first paragraph.
function Convert-Paragraph($paragraph) {
    $range = $paragraph.Duplicate
    $range.SetRange($paragraph.Start, $paragraph.End - 1)
    $messages = Invoke-Conversion $range
    if ($messages) { throw "Conversion messages: $($messages -join ' | ')" }
}

# Converts the first occurrence of the text in the range's story.
function Convert-Text($story, [string]$text) {
    $range = $story.Duplicate
    if (-not $range.Find.Execute($text.Replace('^', '^^'))) { throw "Not found: $text" }
    $messages = Invoke-Conversion $range
    if ($messages) { throw "Conversion messages for ${text}: $($messages -join ' | ')" }
}

function New-Document([string[]]$lines) {
    $doc = $script:HarnessWord.Documents.Add()
    $doc.ActiveWindow.View.Type = 3 # print layout, so headers, footers and comments can take a selection
    $doc.Content.Text = $lines -join "`r"
    return $doc
}

# Every story's text, the bookmarks (name, story and range) and REF fields (code and result) of the document.
function Get-Snapshot($doc) {
    $parts = @()
    foreach ($story in $doc.StoryRanges) {
        $current = $story
        while ($null -ne $current) {
            $parts += "story $($current.StoryType) [$(Format-StoryText $current.Text)]"
            foreach ($field in $current.Fields) { if ($field.Type -eq 3) { $parts += "ref $($field.Code.Text)=$($field.Result.Text)" } }
            $current = $current.NextStoryRange
        }
    }
    foreach ($bookmark in $doc.Bookmarks) { $parts += "bookmark $($bookmark.Name) $($bookmark.Range.StoryType) $($bookmark.Range.Start)-$($bookmark.Range.End)" }
    return ($parts -join "`n")
}

function Get-Bookmark($doc, [string]$name) {
    if (-not $doc.Bookmarks.Exists($name)) { return $null }
    return $doc.Bookmarks.Item($name)
}

# Range from a field's begin character to just after its end character: what a converted \label covers.
function Get-FieldExtent($field) { return "$($field.Code.Start - 1)-$($field.Result.End + 1)" }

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

# The top-level functions of the equation: "type start-end text" each, the text null shown as <null>.
function Get-Functions($equation) {
    $parts = @()
    foreach ($function in $equation.Functions) {
        $text = $function.Range.Text
        if ($null -eq $text) { $text = '<null>' }
        $parts += "$($function.Type) $($function.Range.Start)-$($function.Range.End) [$text]"
    }
    return ($parts -join ' | ')
}

function Get-FunctionTypes($equation) { return ((@($equation.Functions) | ForEach-Object { $_.Type }) -join ',') }

# The rows as "number label start-end", positions relative to the start of the equation's equation array.
function Format-Rows($rows, $equation) {
    $array = @($equation.Functions | Where-Object { $_.Type -eq 6 })
    $origin = if ($array.Count -eq 1) { $array[0].Range.Start } else { 0 }
    $label = { param($row) if ($null -eq $row.Label) { '-' } else { $row.Label } }
    return ((@($rows) | ForEach-Object { "$($_.Number) $(& $label $_) $($_.Start - $origin)-$($_.End - $origin)" }) -join ', ')
}

# Adds a text box reading "box" to the shapes collection, anchored at the range.
function Add-Box($shapes, $anchor) {
    $shape = $shapes.AddTextbox(1, 100, 300, 200, 50, $anchor)
    $shape.TextFrame.TextRange.Text = 'box'
    return $shape
}

# Spec 20261220-anchor-label-rows: the text box stays (count, text, anchor in the paragraph).
function Test-BoxStays($shapes, [int]$count, $paragraph, [string]$what) {
    Test-Equal $shapes.Count $count "${what}: shapes"
    foreach ($shape in $shapes) {
        Test-Equal ($shape.TextFrame.TextRange.Text -replace "`r$", '') 'box' "${what}: text box text"
        $anchor = $shape.Anchor
        if ($anchor.Start -lt $paragraph.Start -or $anchor.End -gt $paragraph.End) {
            $script:failures += "${what}: anchor at $($anchor.Start)-$($anchor.End), outside the paragraph $($paragraph.Start)-$($paragraph.End)"
        }
    }
}

$equation = '\begin{equation} y \end{equation}'
$mark = [string][char]0x00B6 # paragraph mark, as Format-StoryText shows it

$cases = [ordered]@{
    # A2, A4: automatic number, reference, renumbering, saving.
    Automatic = {
        $doc = New-Document @($equation, 'see \eqref{eq:y} here', 'end')
        Convert-Paragraph $doc.Paragraphs.Item(1).Range
        $rows = Get-Rows $doc.Paragraphs.Item(1).Range
        Test-Equal $rows.Count 1 'rows'
        Test-Equal $rows[0].Number '1' 'number'
        Test-Equal $rows[0].Label $null 'label before'
        Test-Equal (Add-Label $rows[0] 'eq:y') $null 'AddLabel result'
        $bookmark = Get-Bookmark $doc 'CEq_eq_cy'
        $field = $doc.Paragraphs.Item(1).Range.Fields.Item(1)
        if ($null -eq $bookmark) { $script:failures += 'bookmark CEq_eq_cy missing' }
        else { Test-Equal "$($bookmark.Range.Start)-$($bookmark.Range.End)" (Get-FieldExtent $field) 'bookmark range' }
        Test-Equal (Get-Rows $doc.Paragraphs.Item(1).Range)[0].Label 'eq:y' 'label after'
        Convert-Text $doc.Paragraphs.Item(2).Range '\eqref{eq:y}'
        Test-Equal (Format-StoryText $doc.Paragraphs.Item(2).Range.Text) "see (1) here$mark" 'reference'
        # A new numbered equation first: inserting at position 0 would go into the equation.
        $doc.Paragraphs.Item(1).Range.InsertParagraphBefore()
        $doc.Range(0, 0).InsertBefore('\begin{equation} n \end{equation}')
        Convert-Paragraph $doc.Paragraphs.Item(1).Range
        Test-Equal (Format-StoryText $doc.Paragraphs.Item(3).Range.Text) "see (2) here$mark" 'reference after renumbering'
        $reopened = Save-AndReopen $doc
        try {
            $kept = Get-Bookmark $reopened 'CEq_eq_cy'
            if ($null -eq $kept) { $script:failures += 'after reopening: bookmark missing' }
            else { Test-Equal $kept.Range.Text '2' 'after reopening: bookmark text' }
            Test-Equal (Format-StoryText $reopened.Paragraphs.Item(3).Range.Text) "see (2) here$mark" 'after reopening: reference'
        }
        finally { $reopened.Close([ref]0) }
        return $doc
    }
    # A3: one undo removes the bookmark only; redo restores it.
    Undo = {
        $doc = New-Document @($equation, 'end')
        Convert-Paragraph $doc.Paragraphs.Item(1).Range
        $before = Get-Snapshot $doc
        $rows = Get-Rows $doc.Paragraphs.Item(1).Range
        Test-Equal (Add-Label $rows[0] 'eq:y') $null 'AddLabel result'
        $added = Get-Snapshot $doc
        if ($added -eq $before) { $script:failures += 'nothing added' }
        $null = $doc.Undo(1)
        if ((Get-Snapshot $doc) -ne $before) { $script:failures += "one undo did not restore the document: $(Get-Snapshot $doc)" }
        if ($doc.Paragraphs.Item(1).Range.Fields.Count -ne 1) { $script:failures += 'equation number lost by the undo' }
        $null = $doc.Redo(1)
        if ((Get-Snapshot $doc) -ne $added) { $script:failures += 'redo did not restore the label' }
        return $doc
    }
    # A5: rows of an align; only the chosen row gets the label.
    Align = {
        $doc = New-Document @('\begin{align}a\label{x}\\b\notag\\c\\d\end{align}', 'end')
        Convert-Paragraph $doc.Paragraphs.Item(1).Range
        $rows = Get-Rows $doc.Paragraphs.Item(1).Range
        Test-Equal (($rows | ForEach-Object { if ($null -eq $_.Label) { '-' } else { $_.Label } }) -join ',') 'x,-,-' 'labels'
        Test-Equal (($rows | ForEach-Object { $_.Number }) -join ',') '1,2,3' 'numbers'
        Test-Equal (Add-Label $rows[2] 'eq:d') $null 'AddLabel result'
        $fields = $doc.Paragraphs.Item(1).Range.Fields
        $bookmark = Get-Bookmark $doc 'CEq_eq_cd'
        if ($null -eq $bookmark) { $script:failures += 'bookmark CEq_eq_cd missing' }
        else { Test-Equal "$($bookmark.Range.Start)-$($bookmark.Range.End)" (Get-FieldExtent $fields.Item($fields.Count)) 'bookmark range' }
        $after = Get-Rows $doc.Paragraphs.Item(1).Range
        Test-Equal (($after | ForEach-Object { if ($null -eq $_.Label) { '-' } else { $_.Label } }) -join ',') 'x,-,eq:d' 'labels after'
        return $doc
    }
    # A6: tag, tag* and tag* with parentheses inside the bookmark.
    Tags = {
        $doc = New-Document @('\[ w \tag{C} \]', '\[ v \tag*{E} \]', '\[ u \tag*{(F)} \]', 'see \eqref{eq:w} and \ref{eq:u} here', 'end')
        for ($i = 1; $i -le 3; $i++) { Convert-Paragraph $doc.Paragraphs.Item($i).Range }
        $expected = @(
            @{ Label = 'eq:w'; Name = 'CEq_eq_cw'; Text = 'C'; Before = '(' },
            @{ Label = 'eq:e'; Name = 'CEq_eq_ce'; Text = 'E'; Before = '#' },
            @{ Label = 'eq:u'; Name = 'CEq_eq_cu'; Text = '(F)'; Before = '#' })
        for ($i = 0; $i -lt 3; $i++) {
            $rows = Get-Rows $doc.Paragraphs.Item($i + 1).Range
            Test-Equal $rows.Count 1 "rows of paragraph $($i + 1)"
            Test-Equal $rows[0].Number $expected[$i].Text "number of paragraph $($i + 1)"
            Test-Equal (Add-Label $rows[0] $expected[$i].Label) $null "AddLabel $($expected[$i].Label)"
            $bookmark = Get-Bookmark $doc $expected[$i].Name
            if ($null -eq $bookmark) { $script:failures += "bookmark $($expected[$i].Name) missing"; continue }
            Test-Equal $bookmark.Range.Text $expected[$i].Text "text of $($expected[$i].Name)"
            Test-Equal $doc.Range($bookmark.Range.Start - 1, $bookmark.Range.Start).Text $expected[$i].Before "character before $($expected[$i].Name)"
        }
        $line = $doc.Paragraphs.Item(4).Range
        Convert-Text $line '\eqref{eq:w}'
        Convert-Text $doc.Paragraphs.Item(4).Range '\ref{eq:u}'
        Test-Equal (Format-StoryText $doc.Paragraphs.Item(4).Range.Text) "see (C) and (F) here$mark" 'references'
        return $doc
    }
    # G3 (20261228-tag-escapes): number text, label placement and read-back in separate documents.
    TagText = {
        . (Join-Path $PSScriptRoot '..\harness\FlatOpc.ps1')
        $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
        $coversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
        $readEquation = $addin.GetType('CorrectEqn.Commands.LatexEditorCommand').GetMethod('ReadEquation', $flags)
        $forget = $addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $flags)
        $mixed = 'a' + [char]::ConvertFromUtf32(0x1D6FC) + 'b'
        $samples = @(
            @{ Source = 'x\tag{A}'; Numbers = @('A'); AddLabel = $true },
            @{ Source = 'x\tag{1}'; Numbers = @('1') },
            @{ Source = 'x\tag{1.2}'; Numbers = @('1.2') },
            @{ Source = 'x\tag{AB}\label{e}'; Numbers = @('AB'); Label = 'e' },
            @{ Source = 'x\tag*{B}'; Numbers = @('B') },
            @{ Source = 'x\tag*{(F)}'; Numbers = @('(F)'); AddLabel = $true },
            @{ Source = 'x\tag{a$\alpha$b}'; Numbers = @($mixed); AddLabel = $true },
            @{ Source = 'x\tag{$A$}'; Numbers = @(Get-Italic 'A') },
            @{ Source = 'x\tag{a\&b}'; Numbers = @('a&b') },
            @{ Source = 'x\tag{\#1}'; Numbers = @('#1') },
            @{ Source = 'x\tag{a#b}'; Numbers = @('a#b') },
            @{ Source = 'x\tag{\&}'; Numbers = @() },
            @{ Source = '\begin{equation}x\label{f}\end{equation}'; Numbers = @('1'); Label = 'f' },
            @{ Source = '\begin{align}a&=b\tag{x\&y}\\c&=d\end{align}'; Numbers = @('x&y', '1') },
            @{ Source = 'x\#y\tag{1}'; Numbers = @('1'); AddLabel = $true },
            @{ Legacy = 'x#(A)'; Numbers = @(Get-Italic 'A') },
            @{ Legacy = 'x#(a\&b)'; Numbers = @() },
            @{ Legacy = 'x#(\#1)'; Numbers = @() },
            @{ Legacy = 'x#y#(1)'; Numbers = @() }
        )
        foreach ($sample in $samples) {
            $source = if ($sample.Legacy) { $sample.Legacy } else { $sample.Source }
            $doc = $script:HarnessWord.Documents.Add()
            try {
                if ($sample.Legacy) {
                    $escaped = [Security.SecurityElement]::Escape($source)
                    $body = '<w:p><m:oMathPara><m:oMath><m:eqArr><m:eqArrPr><m:maxDist m:val="1"/></m:eqArrPr>' +
                        '<m:e><m:r><m:t xml:space="preserve">' + $escaped + '</m:t></m:r></m:e></m:eqArr></m:oMath></m:oMathPara></w:p>'
                    $doc.Content.InsertXML((New-FlatOpcPackage $body))
                }
                else {
                    $text = "\[$source\]"
                    if ($sample.AddLabel) { $text += "`rsee \eqref{eq:a} here`rend" }
                    $doc.Content.Text = $text
                    Convert-Paragraph $doc.Paragraphs.Item(1).Range
                }
                Test-Equal $doc.OMaths.Count 1 "$source equations"
                $rows = Get-Rows $doc.Paragraphs.Item(1).Range
                Test-Equal $rows.Count $sample.Numbers.Count "$source rows"
                if ($rows.Count -ne $sample.Numbers.Count) { continue }
                for ($i = 0; $i -lt $rows.Count; $i++) {
                    Test-Equal $rows[$i].Number $sample.Numbers[$i] "$source number $i"
                    Test-Equal $rows[$i].Label $sample.Label "$source label $i"
                }
                if (-not $sample.AddLabel) { continue }
                $number = $sample.Numbers[0]
                $result = Add-Label $rows[0] 'eq:a'
                if ($null -ne $result) { $script:failures += "$source AddLabel returned [$result]" }
                $bookmark = Get-Bookmark $doc 'CEq_eq_ca'
                Test-Equal $bookmark.Range.Text $number "$source bookmark"
                Convert-Text $doc.Paragraphs.Item(2).Range '\eqref{eq:a}'
                Test-Equal $doc.Paragraphs.Item(2).Range.Text "see ($number) here`r" "$source reference"

                $math = $doc.OMaths.Item(1)
                $math.Range.Select()
                $covers = $coversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
                $conditions = $conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
                $arguments = [object[]]@($math, $conditions, $null, $false)
                $null = $forget.Invoke($null, @())
                $refusal = $readEquation.Invoke($null, $arguments)
                Test-Equal $refusal $null "$source ReadEquation refusal"
                Test-Equal $arguments[2] ($source + '\label{eq:a}') "$source initial text"
            }
            catch { $script:failures += "$source HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
            finally { $doc.Close([ref]0) }
        }
        return $null
    }
    # A7: equations without numbered rows.
    Unnumbered = {
        $doc = New-Document @('\[ u \]', '\begin{equation*} u \end{equation*}', 'see $u$ here', '\[ \begin{aligned} a &= b \\ c &= d \end{aligned} \]', 'end')
        for ($i = 1; $i -le 4; $i++) {
            if ($i -eq 3) { Convert-Text $doc.Paragraphs.Item(3).Range '$u$' } else { Convert-Paragraph $doc.Paragraphs.Item($i).Range }
        }
        for ($i = 1; $i -le 4; $i++) {
            if ($doc.Paragraphs.Item($i).Range.OMaths.Count -ne 1) { $script:failures += "paragraph ${i}: not converted" }
            Test-Equal (Get-Rows $doc.Paragraphs.Item($i).Range).Count 0 "rows of paragraph $i"
        }
        return $doc
    }
    # A8: refused labels leave the document unchanged.
    Errors = {
        $doc = New-Document @('\begin{equation}\label{eq:m} z \end{equation}', $equation, 'end')
        Convert-Paragraph $doc.Paragraphs.Item(1).Range
        Convert-Paragraph $doc.Paragraphs.Item(2).Range
        $end = $doc.Content.End - 1
        $null = $doc.Footnotes.Add($doc.Range($end, $end))
        # Not the note's first paragraph: a display equation there is refused (it holds the note's reference mark).
        $doc.Footnotes.Item(1).Range.Text = "intro`r\[ f \tag{F}\label{eq:f} \]"
        $note = $doc.Footnotes.Item(1).Range
        Convert-Paragraph $note.Paragraphs.Item(2).Range
        $before = Get-Snapshot $doc
        $rows = Get-Rows $doc.Paragraphs.Item(2).Range
        $long = 'a' * 37
        $refusals = [ordered]@{ '' = 'Enter a label.'; 'a{b' = 'cannot be referenced'; $long = 'Label is too long'; 'eq:m' = 'Label already used: eq:m'; 'eq:f' = 'Label already used: eq:f' }
        foreach ($label in $refusals.Keys) {
            $message = Add-Label $rows[0] $label
            if (-not "$message".Contains($refusals[$label])) { $script:failures += "label [$label]: message [$message], expected [$($refusals[$label])]" }
            if ((Get-Snapshot $doc) -ne $before) { $script:failures += "label [$label]: the document changed" }
        }
        return $doc
    }
    # A9: other stories; references from the main text; saving.
    Stories = {
        foreach ($kind in 'Footnote', 'Endnote', 'TextBox', 'Header', 'Footer') {
            $doc = New-Document @('Body text.', 'see \eqref{eq:t} here', 'end')
            # The equation in the second paragraph: in a note's first paragraph a display equation is refused.
            $text = "intro`r\[ y \tag{A} \]"
            $end = $doc.Paragraphs.Item(1).Range.End - 1
            $storyType = 0
            switch ($kind) {
                'Footnote' { $null = $doc.Footnotes.Add($doc.Range($end, $end)); $doc.Footnotes.Item(1).Range.Text = $text; $story = $doc.Footnotes.Item(1).Range; $storyType = 2 }
                'Endnote' { $null = $doc.Endnotes.Add($doc.Range($end, $end)); $doc.Endnotes.Item(1).Range.Text = $text; $story = $doc.Endnotes.Item(1).Range; $storyType = 3 }
                'TextBox' { $shape = $doc.Shapes.AddTextbox(1, 100, 100, 300, 100); $shape.TextFrame.TextRange.Text = $text; $story = $shape.TextFrame.TextRange; $storyType = 5 }
                'Header' { $doc.Sections.Item(1).Headers.Item(1).Range.Text = $text; $story = $doc.Sections.Item(1).Headers.Item(1).Range; $storyType = 7 }
                'Footer' { $doc.Sections.Item(1).Footers.Item(1).Range.Text = $text; $story = $doc.Sections.Item(1).Footers.Item(1).Range; $storyType = 9 }
            }
            try {
                Convert-Paragraph $story.Paragraphs.Item(2).Range
                $whole = $story.Duplicate; $null = $whole.Expand(6) # wdStory
                $rows = Get-Rows $whole
                Test-Equal $rows.Count 1 "${kind}: rows"
                if ($rows.Count -ne 1) { continue }
                Test-Equal (Add-Label $rows[0] 'eq:t') $null "${kind}: AddLabel result"
                Convert-Text $doc.Paragraphs.Item(2).Range '\eqref{eq:t}'
                Test-Equal (Format-StoryText $doc.Paragraphs.Item(2).Range.Text) "see (A) here$mark" "${kind}: reference"
                $reopened = Save-AndReopen $doc
                try {
                    $kept = Get-Bookmark $reopened 'CEq_eq_ct'
                    if ($null -eq $kept) { $script:failures += "${kind}: after reopening: bookmark missing" }
                    else {
                        Test-Equal $kept.Range.StoryType $storyType "${kind}: after reopening: story of the bookmark"
                        Test-Equal $kept.Range.Text 'A' "${kind}: after reopening: bookmark text"
                    }
                    Test-Equal (Format-StoryText $reopened.Paragraphs.Item(2).Range.Text) "see (A) here$mark" "${kind}: after reopening: reference"
                }
                finally { $reopened.Close([ref]0) }
            }
            catch { $script:failures += "${kind}: HARNESS ERROR: $($_.Exception.Message)" }
            finally { $doc.Close([ref]0) }
        }
        return $null
    }
    # A10: a number Word made in a comment is listed, but no label is added there.
    Comment = {
        $doc = New-Document @('Body text.', 'end')
        $comment = $doc.Comments.Add($doc.Range(0, 4), 'x#1')
        $range = $comment.Range.Duplicate
        $null = $range.OMaths.Add($range)
        $null = $comment.Range.OMaths.Item(1).BuildUp()
        $before = Get-Snapshot $doc
        $rows = Get-Rows $comment.Range
        Test-Equal $rows.Count 1 'rows'
        if ($rows.Count -eq 1) {
            Test-Equal $rows[0].Number '1' 'number'
            Test-Equal (Add-Label $rows[0] 'eq:c') 'Labels cannot be added to equations in comments.' 'AddLabel result'
        }
        if ((Get-Snapshot $doc) -ne $before) { $script:failures += 'the document changed' }
        return $doc
    }
    # A10b: a number Word made in parentheses is a delimiter object: not listed.
    WordParenthesized = {
        $doc = New-Document @('x#(1)', 'end')
        $null = $doc.Paragraphs.Item(1).Range.OMaths.Add($doc.Range(0, 5))
        $null = $doc.OMaths.Item(1).BuildUp()
        if ($doc.OMaths.Item(1).Functions.Item(1).Type -ne 6) { $script:failures += 'setup: no equation array' }
        Test-Equal (Get-Rows $doc.Paragraphs.Item(1).Range).Count 0 'rows'
        return $doc
    }
    # A11: a selection over several equations lists their rows in document order.
    Several = {
        $doc = New-Document @('\begin{align}a\label{x}\\b\notag\\c\\d\end{align}', '\[ w \tag{C} \]', '\[ v \tag*{E} \]', '\[ u \tag*{(F)} \]', 'end')
        for ($i = 1; $i -le 4; $i++) { Convert-Paragraph $doc.Paragraphs.Item($i).Range }
        $rows = Get-Rows $doc.Range($doc.Paragraphs.Item(1).Range.Start, $doc.Paragraphs.Item(4).Range.End)
        Test-Equal (($rows | ForEach-Object { $_.Number }) -join ',') "1,2,3,C,E,(F)" 'numbers'
        $starts = @($rows | ForEach-Object { $_.Start })
        Test-Equal ($starts -join ',') (($starts | Sort-Object) -join ',') 'document order'
        return $doc
    }
    # Spec 20261220-anchor-label-rows A1-A7, A9: a shape anchored in the equation's paragraph (issue #6).
    Anchors = {
        $layouts = @(
            @{ Id = 'A1'; Latex = '\begin{equation}x\label{eq:a}\end{equation}'; Anchors = @('Paragraph'); Types = '20,6'; Rows = '1 eq:a' },
            @{ Id = 'A2'; Latex = '\[ x \tag{A} \]'; Anchors = @('Paragraph'); Types = '20,6'; Rows = "A -" },
            @{ Id = 'A3'; Latex = '\begin{align}a\label{x}\\b\end{align}'; Anchors = @('Paragraph'); Types = '20,6'; Rows = '1 x, 2 -' },
            @{ Id = 'A4'; Latex = '\begin{equation}x\label{eq:a}\end{equation}'; Anchors = @('Start', 'End'); Types = '20,6,20'; Rows = '1 eq:a' },
            @{ Id = 'A5'; Latex = '\begin{equation}x\label{eq:a}\end{equation}'; Anchors = @('Start', 'Start'); Types = '20,6'; Rows = '1 eq:a' })
        foreach ($layout in $layouts) {
            $id = $layout.Id
            $doc = New-Document @('intro', $layout.Latex, 'end')
            try {
                Convert-Paragraph $doc.Paragraphs.Item(2).Range
                $equation = $doc.Paragraphs.Item(2).Range.OMaths.Item(1)
                Test-Equal (Get-FunctionTypes $equation) '6' "${id}: setup: functions before the anchor"
                $before = Format-Rows (Get-Rows $doc.Content) $equation
                foreach ($where in $layout.Anchors) {
                    $math = $doc.Paragraphs.Item(2).Range.OMaths.Item(1).Range
                    $anchor = $math.Duplicate
                    switch ($where) {
                        'Paragraph' { $anchor = $doc.Paragraphs.Item(2).Range }
                        'Start' { $anchor.SetRange($math.Start, $math.Start) }
                        'End' { $anchor.SetRange($math.End, $math.End) }
                    }
                    $null = Add-Box $doc.Shapes $anchor
                }
                $equation = $doc.Paragraphs.Item(2).Range.OMaths.Item(1)
                Test-Equal (Get-FunctionTypes $equation) $layout.Types "${id}: setup: functions after the anchor ($(Get-Functions $equation))"
                if ($id -eq 'A5') { Test-Equal ($equation.Functions.Item(1).Range.End - $equation.Functions.Item(1).Range.Start) 2 "${id}: setup: positions of the anchors' function" }
                $rows = Get-Rows $doc.Content
                Test-Equal ((@($rows) | ForEach-Object { "$($_.Number) $(if ($null -eq $_.Label) { '-' } else { $_.Label })" }) -join ', ') $layout.Rows "${id}: rows of the document"
                Test-Equal (Format-Rows $rows $equation) $before "${id}: the same rows"
                Test-Equal (Format-Rows (Get-Rows $equation.Range) $equation) $before "${id}: the same rows on the equation's range"
                foreach ($row in $rows) {
                    $range = Get-RowValue $row.Row 'EquationRange'
                    Test-Equal "$($range.Start)-$($range.End)" "$($equation.Range.Start)-$($equation.Range.End)" "${id}: equation range"
                }
            }
            catch { $script:failures += "${id}: HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
            finally { $doc.Close([ref]0) }
        }

        # A6: a label added to an anchored equation.
        $doc = New-Document @('intro', '\begin{equation}x\end{equation}', 'end')
        try {
            Convert-Paragraph $doc.Paragraphs.Item(2).Range
            $null = Add-Box $doc.Shapes $doc.Paragraphs.Item(2).Range
            $equation = $doc.Paragraphs.Item(2).Range.OMaths.Item(1)
            Test-Equal (Get-FunctionTypes $equation) '20,6' 'A6: setup: functions'
            $rows = Get-Rows $doc.Content
            Test-Equal $rows.Count 1 'A6: rows'
            if ($rows.Count -eq 1) {
                Test-Equal (Add-Label $rows[0] 'eq:n') $null 'A6: AddLabel result'
                $bookmark = Get-Bookmark $doc 'CEq_eq_cn'
                $field = $doc.Paragraphs.Item(2).Range.Fields.Item(1)
                if ($null -eq $bookmark) { $script:failures += 'A6: bookmark CEq_eq_cn missing' }
                else { Test-Equal "$($bookmark.Range.Start)-$($bookmark.Range.End)" (Get-FieldExtent $field) 'A6: bookmark range' }
                $doc.Paragraphs.Item(3).Range.InsertBefore('\eqref{eq:n} ')
                Convert-Text $doc.Paragraphs.Item(3).Range '\eqref{eq:n}'
                Test-Equal (Format-StoryText $doc.Paragraphs.Item(3).Range.Text) "(1) end$mark" 'A6: reference'
                Test-BoxStays $doc.Shapes 1 $doc.Paragraphs.Item(2).Range 'A6'
                Test-Equal ((Get-Rows $doc.Content) | ForEach-Object { $_.Label }) 'eq:n' 'A6: label after'
            }
        }
        catch { $script:failures += "A6: HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { $doc.Close([ref]0) }

        # A7: a letter typed into the math zone is part of the equation: not listed.
        $doc = New-Document @('intro', '\begin{equation}x\label{eq:a}\end{equation}', 'end')
        try {
            Convert-Paragraph $doc.Paragraphs.Item(2).Range
            $math = $doc.Paragraphs.Item(2).Range.OMaths.Item(1).Range
            $start = $math.Duplicate
            $start.SetRange($math.Start, $math.Start)
            $start.InsertBefore('q')
            $equation = $doc.Paragraphs.Item(2).Range.OMaths.Item(1)
            Test-Equal (Get-FunctionTypes $equation) '20,6' "A7: setup: functions ($(Get-Functions $equation))"
            # Word makes the letter math italic (U+1D45E).
            Test-Equal $equation.Functions.Item(1).Range.Text ([char]::ConvertFromUtf32(0x1D45E)) 'A7: setup: text of the first function'
            Test-Equal (Get-Rows $doc.Content).Count 0 'A7: rows'
        }
        catch { $script:failures += "A7: HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { $doc.Close([ref]0) }

        # A9: the same in the primary header.
        $doc = New-Document @('Body text.')
        try {
            $header = $doc.Sections.Item(1).Headers.Item(1)
            $header.Range.Text = "intro`r\[ x \tag{H} \]`rend"
            Convert-Paragraph $header.Range.Paragraphs.Item(2).Range
            $null = Add-Box $header.Shapes $header.Range.Paragraphs.Item(2).Range
            $equation = $header.Range.Paragraphs.Item(2).Range.OMaths.Item(1)
            Test-Equal (Get-FunctionTypes $equation) '20,6' "A9: setup: functions ($(Get-Functions $equation))"
            $rows = Get-Rows $header.Range
            Test-Equal ((@($rows) | ForEach-Object { "$($_.Number) $(if ($null -eq $_.Label) { '-' } else { $_.Label })" }) -join ', ') "H -" 'A9: rows'
        }
        catch { $script:failures += "A9: HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { $doc.Close([ref]0) }
        return $null
    }
}

if (-not $Case) { $Case = @($cases.Keys) }
$persistFolder = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqnLabelCheck'
$null = New-Item -ItemType Directory -Force $persistFolder
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $view = $addin.GetType('CorrectEqn.Numbering.EquationLabelView')
    $ReadRows = $view.GetMethod('ReadRows', $flags)
    $AddLabel = $view.GetMethod('AddLabel', $flags)
    if ($null -eq $ReadRows -or $null -eq $AddLabel) { throw 'EquationLabelView.ReadRows or AddLabel not found in the built add-in.' }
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
