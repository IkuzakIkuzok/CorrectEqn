<#
.SYNOPSIS
Converts LaTeX next to floating-shape anchors with the built add-in and checks the results against spec
20261213-caret-shape-anchor (section 7).

.DESCRIPTION
Each case is one paragraph written with marks: `@` puts a text box anchor at that place (Shapes.AddTextbox, see
docs/WORD-BEHAVIOR.md "Shapes and their anchors"), `|` puts the cursor there, and `[` ... `]` selects text instead.
For each case the script builds a new document in a hidden Word, converts with the add-in's real code
(tools/harness/ConversionHarness.ps1) and checks the messages, the equation and the text around it, that every text box is
still there and anchored in the paragraph, and that one undo restores the text. Each deviation is printed as a FAIL
line; the last line counts them, and the exit code is 1 when there is any.
Word must not be running.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-CaretShapeAnchors.ps1 -Configuration Debug
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-CaretShapeAnchors.ps1 -Case InsideMath
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$noMath = 'Refused:No equation to convert was found at the cursor'
$textOnly = 'Refused:Select text only'
$wholeParagraph = 'Refused:Select the whole paragraph'
$anchorParagraph = "Refused:A display equation cannot be placed in a paragraph that holds a shape's anchor"
# Expect: Inline:<the LaTeX that becomes the equation>, Display (the paragraph becomes a display equation), or
# Refused:<message part>. Story: Main (default) or Header.
$cases = [ordered]@{
    First           = @{ Text = '@x $E=mc^|2$ y'; Expect = 'Inline:$E=mc^2$' }
    BetweenAfter    = @{ Text = 'x $a$ @y $b|$'; Expect = 'Inline:$b$' }
    BetweenBefore   = @{ Text = 'x $a|$ @y $b$'; Expect = 'Inline:$a$' }
    Last            = @{ Text = '$c|$ end@'; Expect = 'Inline:$c$' }
    AfterCloser     = @{ Text = '$a$|@ z'; Expect = 'Inline:$a$' }
    AfterAnchor     = @{ Text = '$a$@| z'; Expect = $noMath }
    BeforeOpener    = @{ Text = 'z @$a|$'; Expect = 'Inline:$a$' }
    BetweenAnchorOpener = @{ Text = 'z @|$a$'; Expect = $noMath }
    Two             = @{ Text = '@@x $a|$ @'; Expect = 'Inline:$a$' }
    InsideMath      = @{ Text = '$a+@b|$'; Expect = $noMath }
    InsideMathFirst = @{ Text = '$a|+@b$'; Expect = $noMath }
    NoAnchor        = @{ Text = 'x $a|$ y'; Expect = 'Inline:$a$' }
    DisplayCaret    = @{ Text = '@$$x|$$'; Expect = $anchorParagraph }
    DisplayCaretText = @{ Text = '@y $$x|$$'; Expect = $wholeParagraph }
    DisplaySelection = @{ Text = '[@$$x$$]'; Expect = $textOnly }
    DisplaySelectionText = @{ Text = '@[$$x$$]'; Expect = $anchorParagraph }
    DisplayEnvironment = @{ Text = '[\begin{equation*}x\end{equation*}]@'; Expect = $anchorParagraph }
    DisplayNoAnchor = @{ Text = '$$x|$$'; Expect = 'Display' }
    Header          = @{ Text = '@h $d|$'; Expect = 'Inline:$d$'; Story = 'Header' }
    SelectionOutside = @{ Text = '@x [$a$] y'; Expect = 'Inline:$a$' }
    SelectionInside = @{ Text = 'x [$a+@b$]'; Expect = $textOnly }
}
if (-not $Case) { $Case = @($cases.Keys) }

# Splits a marked text into the plain text, the anchor positions (document offsets from the paragraph start, each
# anchor taking one position) and the target offsets.
function Read-MarkedText([string]$marked) {
    $plain = New-Object Text.StringBuilder
    $anchors = @()
    $start = -1; $end = -1
    $position = 0
    foreach ($c in $marked.ToCharArray()) {
        switch ($c) {
            '@' { $anchors += $position; $position++ }
            '|' { $start = $position; $end = $position }
            '[' { $start = $position }
            ']' { $end = $position }
            default { [void]$plain.Append($c); $position++ }
        }
    }
    return @{ Plain = $plain.ToString(); Anchors = $anchors; Start = $start; End = $end }
}

function Get-Container($doc, [string]$story) {
    if ($story -eq 'Header') { return $doc.Sections.Item(1).Headers.Item(1) }
    return $doc
}

function Get-ParagraphRange($doc, [string]$story) {
    if ($story -eq 'Header') { return $doc.Sections.Item(1).Headers.Item(1).Range.Paragraphs.Item(1).Range }
    return $doc.Paragraphs.Item(1).Range
}

function Get-OuterText($paragraph, $math) {
    $before = $paragraph.Duplicate; $before.SetRange($paragraph.Start, $math.Range.Start)
    $after = $paragraph.Duplicate; $after.SetRange($math.Range.End, $paragraph.End - 1)
    return @([string]$before.Text, [string]$after.Text)
}

$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($name in $Case) {
        $spec = $cases[$name]
        $story = if ($spec.Story) { $spec.Story } else { 'Main' }
        Write-Output "== $name [$($spec.Text)] ($story)"
        $failures = @()
        $parsed = Read-MarkedText $spec.Text
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $container = Get-Container $doc $story
            if ($story -eq 'Header') { $container.Range.Text = $parsed.Plain } else { $doc.Content.Text = $parsed.Plain }
            $paragraph = Get-ParagraphRange $doc $story
            $top = 60
            foreach ($offset in $parsed.Anchors) {
                $at = $paragraph.Duplicate; $at.SetRange($paragraph.Start + $offset, $paragraph.Start + $offset)
                [void]$container.Shapes.AddTextbox(1, 300, $top, 80, 30, $at)
                $top += 40
            }
            $paragraph = Get-ParagraphRange $doc $story
            $shapes = $container.Shapes.Count
            $target = $paragraph.Duplicate
            $target.SetRange($paragraph.Start + $parsed.Start, $paragraph.Start + $parsed.End)

            $messages = @(Invoke-Conversion $target)
            Write-Output "  messages:  $(if ($messages) { $messages -join ' | ' } else { '(none)' })"

            $paragraph = Get-ParagraphRange $doc $story
            $maths = $paragraph.OMaths.Count
            Write-Output "  paragraph: [$($paragraph.Text)] equations $maths, shapes $($container.Shapes.Count)"
            if ($container.Shapes.Count -ne $shapes) { $failures += "shapes $($container.Shapes.Count), expected $shapes" }
            foreach ($shape in @($container.Shapes)) {
                if (-not $shape.Anchor.InRange($paragraph)) { $failures += "anchor of '$($shape.Name)' left the paragraph" }
            }
            if ($spec.Expect -eq 'Display') {
                if ($messages) { $failures += 'unexpected message' }
                if ($maths -ne 1) { $failures += "equations $maths, expected 1" }
                elseif ($paragraph.OMaths.Item(1).Type -ne 0) { $failures += 'equation is not display' }
            }
            elseif ($spec.Expect -like 'Inline:*') {
                $latex = $spec.Expect.Substring(7)
                if ($messages) { $failures += 'unexpected message' }
                if ($maths -ne 1) { $failures += "equations $maths, expected 1" }
                else {
                    $math = $paragraph.OMaths.Item(1)
                    if ($math.Type -ne 1) { $failures += 'equation is not inline' }
                    $index = $parsed.Plain.IndexOf($latex)
                    $expected = @($parsed.Plain.Substring(0, $index), $parsed.Plain.Substring($index + $latex.Length))
                    $actual = Get-OuterText $paragraph $math
                    if ($actual[0] -ne $expected[0] -or $actual[1] -ne $expected[1]) {
                        $failures += "text around the equation [$($actual[0])]/[$($actual[1])], expected [$($expected[0])]/[$($expected[1])]"
                    }
                }
            }
            if ($spec.Expect -notlike 'Refused:*') {
                if ($maths -ne 0) {
                    [void]$doc.Undo()
                    $paragraph = Get-ParagraphRange $doc $story
                    if ($paragraph.OMaths.Count -ne 0 -or ([string]$paragraph.Text).TrimEnd("`r") -ne $parsed.Plain) {
                        $failures += "after one undo: [$($paragraph.Text)] equations $($paragraph.OMaths.Count)"
                    }
                    if ($container.Shapes.Count -ne $shapes) { $failures += "after undo: shapes $($container.Shapes.Count)" }
                }
            }
            else {
                $part = $spec.Expect.Substring(8)
                if (-not ($messages | Where-Object { $_ -like "*$part*" })) { $failures += "expected a message with '$part'" }
                if ($maths -ne 0 -or ([string]$paragraph.Text).TrimEnd("`r") -ne $parsed.Plain) { $failures += 'document changed' }
            }
        }
        catch { $failures += "THROWN: $($_.Exception.Message)" }
        finally { $doc.Close([ref]0) }
        foreach ($failure in $failures) { Write-Output "  FAIL: $failure" }
        if ($failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }

Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
