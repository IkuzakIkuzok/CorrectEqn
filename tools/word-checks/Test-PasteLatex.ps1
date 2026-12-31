<#
.SYNOPSIS
Checks Paste against section 7 of 20261218-paste-latex in a separate hidden Word.
Close Word first. The harness supplies text directly and never accesses the clipboard.
.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-PasteLatex.ps1 -Configuration Release -Case A13
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

# The harness runs outside VSTO, so UiStrings falls back to English.
$marker = "$([char]0x27E8)here$([char]0x27E9)"
$correctionIntro = 'CorrectEqn: This cannot be converted as written, but it can after correcting this name: /  / '
$correctionEnd = ' / Nothing else is changed. / Correct it and convert?'
$alphaQuestion = $correctionIntro + "\alhpa $([char]0x2192) \alpha" + $correctionEnd
$matrixQuestion = $correctionIntro + "matrx $([char]0x2192) matrix (2 places)" + $correctionEnd
$inside = 'Cannot paste inside an equation or a field.'
$unavailable = 'Conversion is not available while a comment is being written, in Read Mode, or in a document whose editing is restricted to filling in forms.'
$numbered = "\begin{equation}`r`na=1\label{eq:p}`r`n\end{equation}"
$middle = "p1`r|`rp3"
# A single bar marks a caret, two bars enclose a selection. Special stories are built in New-Target.
$cases = [ordered]@{
    A1 = @{ At = 'ab |cd'; Text = '$x^2$'; Compare = 1 }
    A2 = @{ At = 'ab |cd'; Text = 'x^2'; Compare = 1 }
    A3 = @{ At = $middle; Text = '\frac{a}{b}'; Display = 1; Compare = 1 }
    A4 = @{ At = "p1`r|"; Text = '$$a$$'; Display = 1; Compare = 1 }
    A5 = @{ At = "p1`r  |  `rp3"; Text = '\frac{a}{b}'; Display = 1; Compare = 1 }
    A6 = @{ At = 'ab |cd'; Text = '$$a$$'; Error = 'To paste a display equation, place the cursor in an empty paragraph or select the whole paragraph. / $$' + $marker + 'a$$' }
    A7 = @{ At = 'ab |XY| cd'; Text = '$y$'; Compare = 1 }
    A8 = @{ At = "p1`r|XY|`rp3"; Text = 'a+b'; Display = 1 }
    A9 = @{ Text = '$y$'; Error = 'Conversion is not available in comments.' }
    A10 = @{ Text = '$z$'; Error = $inside }
    A11 = @{ Text = '$z$'; Error = $inside }
    A12 = @{ Text = '$z$'; Error = $inside }
    A13 = @{ Text = '$y$'; Compare = 1; Variants = 'After','Before','LeftByConversion' }
    A14 = @{ At = 'ab |cd'; Text = '$\foo$'; Error = 'Unsupported command: \foo / ' + $marker + '\foo' }
    A15 = @{ At = 'ab |cd'; Text = '$a\shortmid b$'; Error = 'Unsupported command: \shortmid / a' + $marker + '\shortmid b' }
    A16 = @{ At = $middle; Text = $numbered; Display = 1 }
    PageReference = @{ At = $middle; Text = $numbered; Display = 1 }
    A17 = @{ At = 'see | here'; Text = '\eqref{eq:none}'; Error = 'Label not found: eq:none' }
    A18 = @{ Text = '\[ y \tag{B}\label{eq:p} \]'; Error = 'Label already used: eq:p' }
    A19 = @{ Text = '$$y$$'; Display = 1; Compare = 1 }
    A20 = @{ Text = 'y'; Save = 1 }
    A21 = @{ Text = '\begin{equation} y \end{equation}'; Error = 'Automatic equation numbers can only be used in the main text. Use \tag{...} for a number, or a starred environment for none.'.Replace('...', [string][char]0x2026) }
    A22 = @{ Text = '$$a$$'; Display = 1; Compare = 1 }
    A23 = @{ Text = '$y$' }
    A24 = @{ At = 'ab |cd'; Text = '$x^2$' }
    A25 = @{ At = $middle; Text = '$$a$$'; Display = 1 }
    A26 = @{ Text = '$y$'; Error = 'The LaTeX has tracked changes, and converting it now would accept them. Turn on Track Changes, or accept or reject the changes first.' }
    A27 = @{ At = 'ab |cd'; Text = '$y$'; Error = 'Track Changes is on and the Original view is shown, where the converted equation would not be visible. Switch to a view that shows the changes (for example Simple Markup) and convert again.' }
    A28 = @{ At = $middle; Text = '\[a\]'; Error = "A display equation cannot be placed in a paragraph that holds a shape's anchor. Anchor the shape to another paragraph first." }
    A29 = @{ At = 'ab |cd'; Text = '   '; Error = 'There is no LaTeX to paste. /    ' + $marker }
    A30 = @{ At = $middle; Text = "\begin{align*}`r`na&=1\\`r`nb&=2`r`n\end{align*}"; Display = 1 }
    A31 = @{ Variants = 'A1','A3'; Save = 1 }
    A37 = @{ At = 'ab |cd'; Text = '$y$'; Error = $unavailable; Variants = 'Forms','ReadMode' }
    A38 = @{ At = 'ab |cd'; Text = '$\alhpa$'; Error = 'Unsupported command: \alhpa (did you mean \alpha?) / ' + $marker + '\alhpa' }
    A39 = @{ At = 'ab |cd'; Text = '$\alhpa$'; Corrected = '$\alpha$'; Question = $alphaQuestion }
    A40 = @{ At = '|'; Text = '$\begin{matrx}a\end{matrx}$'; Corrected = '$\begin{matrix}a\end{matrix}$'; Question = $matrixQuestion }
    A41 = @{ At = 'ab |cd'; Text = '$\alhpa + \bteta$'; Error = 'Unsupported command: \alhpa (did you mean \alpha?) / ' + $marker + '\alhpa + \bteta' }
    W1 = @{ At = $middle; Text = '\begin{equation}x=1\end{equation}.'; Error = 'A display environment (equation, align, gather, multline) must be the whole equation, with no other math before or after it. Write a period or comma inside it, before \end{...}.'.Replace('...', [string][char]0x2026) + ' / on}x=1\end{equation}' + $marker + '.' }
    W2 = @{ At = $middle; Text = 'a\begin{equation}x=1\end{equation}'; Error = 'A display environment (equation, align, gather, multline) must be the whole equation, with no other math before or after it. Write a period or comma inside it, before \end{...}.'.Replace('...', [string][char]0x2026) + ' / a' + $marker + '\begin{equation}x=1\' }
}
if (-not $Case) { $Case = @($cases.Keys) }

function Check-Equal($actual, $expected, $what) {
    if ($actual -cne $expected) {
        $script:failed++
        Write-Host "  FAIL: $what expected [$(Format-StoryText $expected)], got [$(Format-StoryText $actual)]"
    }
}

function Invoke-CheckedConversion($range) {
    $messages = @(Invoke-Conversion $range | Where-Object { $_ })
    if ($messages.Count) { throw "Conversion failed: $messages" }
}

# Return each Word range as one object. PowerShell otherwise enumerates its characters.
function New-Target($doc, $id, $variant, $spec, [switch]$Typed) {
    $doc.ActiveWindow.View.Type = 3
    $doc.TrackRevisions = $false
    $insert = if ($Typed) { $spec.Text } else { '' }
    switch ($id) {
        A9 {
            $doc.Content.Text = 'body'
            $r = $doc.Comments.Add($doc.Range(0,4), 'note').Range
            $r.SetRange($r.Start + 2, $r.Start + 2)
            return , $r
        }
        A10 {
            $doc.Content.Text = 'see $x+y$ end'
            Invoke-CheckedConversion $doc.Range(4,9)
            $p = $doc.OMaths.Item(1).Range.Start + 1
            return , $doc.Range($p,$p)
        }
        A11 {
            $doc.Content.Text = 'a  b'
            $field = $doc.Fields.Add($doc.Range(2,2), -1, 'QUOTE "xyz"', $false)
            $p = $field.Result.Start + 1
            return , $doc.Range($p,$p)
        }
        { $_ -in 'A12','A22' } {
            $table = $doc.Tables.Add($doc.Range(0,0), 1, 2)
            if ($id -eq 'A12') {
                $p = $table.Range.End - 1
                return , $doc.Range($p,$p)
            }
            if ($Typed) { $table.Cell(1,1).Range.Text = $insert }
            $r = $table.Cell(1,1).Range
            return , $doc.Range($r.Start, $r.End - 1)
        }
        A13 {
            $before = $variant -eq 'Before'
            if ($before) { $doc.Content.Text = 'see ' + $insert + '$x$ end'; $p = 4 + $insert.Length }
            else { $doc.Content.Text = 'see $x$' + $insert + ' end'; $p = 4 }
            Invoke-CheckedConversion $doc.Range($p, $p + 3)
            $math = $doc.OMaths.Item(1).Range
            if ($before) { return , $doc.Range($math.Start - $insert.Length, $math.Start) }
            if (!$Typed -and $variant -eq 'LeftByConversion') { return , $script:HarnessWord.Selection.Range }
            return , $doc.Range($math.End, $math.End + $insert.Length)
        }
        A18 {
            $doc.Content.Text = "p1`r`rp3`rp1`r`rp3"
            $messages = @(Invoke-Paste $doc.Range(3,3) $numbered | Where-Object { $_ })
            Check-Equal $script:HarnessPasteResult $true 'paste result'
            if ($messages.Count -or !$doc.Bookmarks.Exists('CEq_eq_cp')) { throw "Label setup failed: $messages" }
            $p = $doc.Paragraphs.Item(5).Range.Start
            return , $doc.Range($p,$p)
        }
        { $_ -in 'A19','A20','A21' } {
            $doc.Content.Text = 'body'
            $note = $doc.Footnotes.Add($doc.Range(4,4))
            if ($id -eq 'A20') {
                $note.Range.Text = 'note'
                $r = $note.Range
                $r.SetRange($r.End,$r.End)
            }
            else {
                $note.Range.Text = "note`r$insert"
                $r = $doc.StoryRanges.Item(2).Paragraphs.Item(2).Range
                $r.End = $r.End - 1
            }
            return , $r
        }
        A23 {
            $doc.Content.Text = 'body'
            $header = $doc.Sections.Item(1).Headers.Item(1)
            $header.Range.Text = 'hd'
            $r = $header.Range
            $r.SetRange(1,1)
            return , $r
        }
        A26 {
            $doc.Content.Text = 'ab  cd'
            $doc.TrackRevisions = $true
            $doc.Range(3,3).Text = 'XY'
            $doc.TrackRevisions = $false
            return , $doc.Range(3,5)
        }
    }
    $parts = $spec.At.Split('|')
    if (!$Typed -and $parts.Count -eq 3) { $insert = $parts[1] }
    $doc.Content.Text = $parts[0] + $insert + $parts[-1]
    $p = $parts[0].Length
    $r = $doc.Range($p, $p + $insert.Length)
    if ($Typed -and $id -eq 'A5') { return , $doc.Range($p - 2, $r.End + 2) }
    if ($id -in 'A24','A25','A27') {
        $doc.TrackRevisions = $true
        $doc.ActiveWindow.View.RevisionsFilter.View = [int]($id -eq 'A27')
    }
    if ($id -eq 'A28') {
        [void]$doc.Shapes.AddTextbox(1, 300, 60, 80, 30, $r)
        $p = $doc.Paragraphs.Item(2).Range.End - 1
        return , $doc.Range($p,$p)
    }
    if ($id -eq 'A37') {
        $r.Select()
        if ($variant -eq 'Forms') { $doc.Protect(2) }
        else { $doc.ActiveWindow.View.ReadingLayout = $true }
    }
    return , $r
}

function Get-State($story) {
    $selection = $script:HarnessWord.Selection
    $types = for ($i = 1; $i -le $story.OMaths.Count; $i++) { [int]$story.OMaths.Item($i).Type }
    return @{
        Text = [string]$story.Text
        Types = $types -join ','
        Paragraphs = $story.Paragraphs.Count
        Caret = "$($selection.StoryType):$($selection.Start)-$($selection.End)"
    }
}

function Check-Caret($story, $position) {
    $s = $script:HarnessWord.Selection
    Check-Equal $s.StoryType $story.StoryType 'caret story'
    Check-Equal $s.Start $position 'caret start'
    Check-Equal $s.End $position 'caret end'
}

function Check-Refusal($doc, $id, $spec, $messages, $story, $before) {
    $expected = @("CorrectEqn: $($spec.Error)")
    if ($id -eq 'A15') {
        $question = "CorrectEqn: This cannot be converted as written, but it can be with these replacements: /  / \shortmid $([char]0x2192) \mid / Replace and convert? [answered No]"
        $expected = @($question) + $expected
    }
    if ($id -eq 'A38') {
        $expected = @("$alphaQuestion [answered No]") + $expected
        Check-Equal ([CorrectEqnHarness.DialogWatcher]::TakeDefaults() -join ',') 'No' 'default button'
    }
    Check-Equal ($messages -join ' | ') ($expected -join ' | ') 'refusal messages'
    Check-Equal $story.Text $before.Text 'story on refusal'
    Check-Equal (Get-State $story).Types $before.Types 'equations on refusal'
    if ($id -eq 'A12') {
        Check-Equal $doc.Tables.Count 1 'tables'
        Check-Equal $doc.Tables.Item(1).Range.Cells.Count 2 'cells'
    }
}

function Check-Equation($doc, $id, $variant, $spec, $story, $before) {
    Check-Equal $story.OMaths.Count 1 'equations'
    $math = $story.OMaths.Item(1)
    Check-Equal $math.Type ([int]!$spec.Display) 'equation type'
    if ($id -in 'A24','A25') {
        $insertions = @($doc.Revisions | Where-Object { $_.Type -eq 1 })
        $deletions = @($doc.Revisions | Where-Object { $_.Type -eq 2 })
        Check-Equal $insertions.Count 1 'insertions'
        Check-Equal $deletions.Count ([int]$spec.Display) 'deletions'
        Check-Equal $doc.Revisions.Count (1 + [int]$spec.Display) 'total revisions'
        if ($id -eq 'A25') { Check-Equal $deletions[0].Range.Text "`r" 'deleted mark' }
        return
    }
    if ($id -eq 'A13') {
        $x = [char]::ConvertFromUtf32(0x1D465)
        $y = [char]::ConvertFromUtf32(0x1D466)
        $joined = if ($variant -eq 'Before') { $y + $x } else { $x + $y }
        Check-Equal $math.Range.Text $joined 'joined equation'
        return
    }
    if ($id -eq 'A22') {
        $cell = $doc.Tables.Item(1).Cell(1,1).Range
        Check-Equal $cell.OMaths.Count 1 'equation in first cell'
        Check-Equal $cell.Paragraphs.Count 2 'paragraphs in first cell'
        Check-Caret $story ($cell.End - 1)
        return
    }
    if ($id -in 'A19','A20') {
        Check-Equal $doc.Footnotes.Count 1 'notes'
        Check-Equal $story.StoryType 2 'footnote story'
        Check-Equal $story.Text.StartsWith($before.Text.Substring(0, $before.Text.Length - 1)) $true 'note prefix'
    }
    if ($spec.Display) {
        Check-Equal $story.Paragraphs.Count 3 'paragraphs'
        $second = $story.Paragraphs.Item(2).Range
        Check-Equal $second.OMaths.Count 1 'equation in second paragraph'
        if ($id -eq 'A5') { Check-Equal $second.Text.Contains(' ') $false 'no surrounding spaces' }
        if ($id -eq 'A16') {
            Check-Equal $second.Fields.Count 1 'number fields'
            $seq = $second.Fields.Item(1)
            Check-Equal $seq.Code.Text.Trim() 'SEQ Equation \* ARABIC' 'number code'
            Check-Equal $seq.Result.Text '1' 'number result'
            Check-Equal $second.Text.Contains('(1)') $true 'parenthesized number'
        }
        $last = $story.Paragraphs.Item(3).Range
        $tail = if ($id -in 'A4','A19') { "`r" } else { "p3`r" }
        Check-Equal $last.Text $tail 'following paragraph'
        Check-Caret $story $last.Start
    }
    else {
        Check-Equal $story.Paragraphs.Count 1 'paragraphs'
        Check-Caret $story $math.Range.End
        if ($id -ne 'A20') {
            $parts = if ($id -eq 'A23') { 'h','d' } else { $spec.At.Split('|') }
            Check-Equal $story.Text ($parts[0] + $math.Range.Text + $parts[-1] + "`r") 'inline placement'
        }
    }
}

function Check-Reference($doc) {
    $doc.Range($doc.Content.End - 1, $doc.Content.End - 1).Text = "`rsee  here"
    $p = $doc.Paragraphs.Last.Range.Start + 4
    $before = $doc.Content.Text
    $messages = @(Invoke-Paste $doc.Range($p,$p) '\eqref{eq:p}' | Where-Object { $_ })
    Check-Equal $script:HarnessPasteResult $true 'paste result'
    Check-Equal ($messages -join ' | ') '' 'reference messages'
    $last = $doc.Paragraphs.Last.Range
    Check-Equal $last.Text "see (1) here`r" 'reference text'
    Check-Equal $last.Fields.Count 1 'reference fields'
    Check-Equal $last.Fields.Item(1).Code.Text.Trim() 'REF CEq_eq_cp \h \* CHARFORMAT' 'reference code'
    Check-Caret $last ($last.End - 6)
    [void]$doc.Undo(1)
    Check-Equal $doc.Content.Text $before 'reference undo'
}

function Get-Snapshot($doc) {
    $parts = @()
    foreach ($first in $doc.StoryRanges) {
        for ($story = $first; $null -ne $story; $story = $story.NextStoryRange) {
            $parts += "story $($story.StoryType) [$(Format-StoryText $story.Text)]"
            foreach ($revision in $story.Revisions) { $parts += "  revision $($revision.Type) [$(Format-StoryText $revision.Range.Text)]" }
            foreach ($field in $story.Fields) { $parts += "  field $($field.Type) [$($field.Code.Text)]=[$(Format-StoryText $field.Result.Text)]" }
        }
    }
    $bookmarks = foreach ($bookmark in $doc.Bookmarks) {
        "bookmark $($bookmark.Name) $($bookmark.Range.StoryType) $($bookmark.Range.Start)-$($bookmark.Range.End)"
    }
    return ($parts + @($bookmarks | Sort-Object)) -join "`n"
}

# Spec 20261223-pageref P12: paste in body text after the labeled equation.
function Check-PageReference($doc) {
    $doc.Range($doc.Content.End - 1, $doc.Content.End - 1).Text = "`rsee  here"
    $p = $doc.Paragraphs.Last.Range.Start + 4
    $messages = @(Invoke-Paste $doc.Range($p,$p) '\pageref{eq:p}' | Where-Object { $_ })
    Check-Equal $script:HarnessPasteResult $true 'page reference paste result'
    Check-Equal ($messages -join ' | ') '' 'page reference messages'
    $last = $doc.Paragraphs.Last.Range
    Check-Equal $last.Text "see 1 here`r" 'page reference text'
    Check-Equal $last.Fields.Count 1 'page reference fields'
    $field = $last.Fields.Item(1)
    Check-Equal $field.Type 37 'page reference type'
    Check-Equal $field.Code.Text ' PAGEREF CEq_eq_cp \h \* CHARFORMAT ' 'page reference code'
    Check-Equal $field.Result.Text '1' 'page reference result'
    Check-Caret $last ($last.End - 6)

    $before = Get-Snapshot $doc
    $p = $last.End - 1
    $messages = @(Invoke-Paste $doc.Range($p,$p) '\pageref{eq:none}' | Where-Object { $_ })
    Check-Equal $script:HarnessPasteResult $false 'undefined page reference paste result'
    Check-Equal ($messages -join ' | ') 'CorrectEqn: Label not found: eq:none' 'undefined page reference messages'
    Check-Equal (Get-Snapshot $doc) $before 'document after refused paste'
}

function Get-EquationText($doc) {
    Check-Equal $doc.OMaths.Count 1 'equations'
    $xml = [xml]$doc.OMaths.Item(1).Range.WordOpenXML
    $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
    $ns.AddNamespace('m', 'http://schemas.openxmlformats.org/officeDocument/2006/math')
    $runs = $xml.SelectNodes('//m:oMath//m:t', $ns)
    if (!$runs.Count) { throw 'Expected equation text' }
    return ($runs | ForEach-Object { $_.InnerText }) -join ''
}

function Test-AcceptedCorrection($doc, $id, $spec) {
    $convert = $id -eq 'A40'
    $range = New-Target $doc $id 'Default' $spec -Typed:$convert
    $before = $doc.Content.Text
    [CorrectEqnHarness.DialogWatcher]::AnswerYesNext()
    if ($convert) {
        $messages = @(Invoke-Conversion $range)
    }
    else {
        $messages = @(Invoke-Paste $range $spec.Text)
        Check-Equal $script:HarnessPasteResult $true 'corrected paste result'
        Check-Equal $doc.OMaths.Item(1).Range.Start 3 'paste position'
    }
    Check-Equal ($messages -join ' | ') "$($spec.Question) [answered Yes]" 'correction question'
    $actual = Get-EquationText $doc
    [void]$doc.Undo(1)
    Check-Equal $doc.Content.Text $before 'one undo'
    Check-Equal $doc.OMaths.Count 0 'equations after undo'

    $control = @{ At = $spec.At; Text = $spec.Corrected }
    $range = New-Target $doc $id 'Default' $control -Typed:$convert
    if ($convert) { Invoke-CheckedConversion $range }
    else {
        $messages = @(Invoke-Paste $range $control.Text)
        Check-Equal $script:HarnessPasteResult $true 'control paste result'
        Check-Equal ($messages -join ' | ') '' 'control paste messages'
    }
    Check-Equal $actual (Get-EquationText $doc) 'corrected OMML text'
}

function Test-PasteCase($id, $variant) {
    $path = $null
    $save = $cases[$id].Save
    if ($id -eq 'A31') { $id = $variant }
    $spec = $cases[$id]
    $doc = $script:HarnessWord.Documents.Add()
    try {
        [void][CorrectEqnHarness.DialogWatcher]::TakeDefaults()
        if ($spec.Corrected) {
            Test-AcceptedCorrection $doc $id $spec
            return
        }
        $range = New-Target $doc $id $variant $spec
        $type = $range.StoryType
        $main = $doc.Content.Text
        $before = Get-State $doc.StoryRanges.Item($type)
        $messages = @(Invoke-Paste -Range $range -Text $spec.Text | Where-Object { $_ })
        Check-Equal $script:HarnessPasteResult (!$spec.Error) 'paste result'
        $story = $doc.StoryRanges.Item($type)
        if ($type -ne 1) { Check-Equal $doc.Content.Text $main 'main text' }
        if ($spec.Error) {
            Check-Refusal $doc $id $spec $messages $story $before
            return
        }
        Check-Equal ($messages -join ' | ') '' 'paste messages'
        $after = Get-State $story
        Check-Equation $doc $id $variant $spec $story $before
        [void]$doc.Undo(1)
        Check-Equal $doc.StoryRanges.Item($type).Text $before.Text 'one undo'
        if ($id -in 'A24','A25') { Check-Equal $doc.Revisions.Count 0 'revisions after undo' }
        if ($save -or $id -in 'A16','PageReference') {
            [void]$doc.Redo(1)
            if ($id -eq 'A16') { Check-Reference $doc }
            elseif ($id -eq 'PageReference') { Check-PageReference $doc }
            else {
                $path = [string](Join-Path $env:TEMP "CorrectEqn-$([guid]::NewGuid()).docx")
                $doc.SaveAs2([ref]$path, [ref]16)
                $doc.Close([ref]0)
                $doc = $null
                $doc = $script:HarnessWord.Documents.Open($path)
                $reopened = Get-State $doc.StoryRanges.Item($type)
                Check-Equal $reopened.Text $after.Text 'reopened text'
                Check-Equal $reopened.Types $after.Types 'reopened equation types'
                if ($id -eq 'A20') { Check-Equal $doc.Footnotes.Item(1).Range.OMaths.Count 1 'reopened note equation' }
            }
        }
    }
    finally {
        if ($doc) { Close-HarnessDocument $doc }
        if ($path -and (Test-Path -LiteralPath $path)) { Remove-Item -LiteralPath $path }
    }
    if ($spec.Compare) {
        $other = $script:HarnessWord.Documents.Add()
        try {
            $target = New-Target $other $id $variant $spec -Typed
            Invoke-CheckedConversion $target
            $converted = Get-State $other.StoryRanges.Item($type)
            foreach ($key in $after.Keys) { Check-Equal $after[$key] $converted[$key] "conversion $key" }
        }
        finally { $other.Close([ref]0) }
    }
}

$failed = 0
$count = 0
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($id in $Case) {
        if (!$cases.Contains($id)) { throw "Unknown case $id" }
        $variants = $cases[$id].Variants
        if (!$variants) { $variants = @('Default') }
        foreach ($variant in $variants) {
            Write-Output "== $id $variant"
            $count++
            try { Test-PasteCase $id $variant }
            catch {
                $failed++
                Write-Output "  FAIL: line $($_.InvocationInfo.ScriptLineNumber) $($_.Exception.Message)"
            }
        }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $count cases, $failed failures"
if ($failed) { exit 1 }
