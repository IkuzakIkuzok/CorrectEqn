<#
.SYNOPSIS
Checks that white space selected around LaTeX survives conversion in hidden Word (T1-T32).

.DESCRIPTION
Checks text, equations, the selection and Undo, including tracked changes and hidden text.
Close Word first and use a test automation build. The harness answers message boxes automatically.
Failures print FAIL lines and set exit code 1.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-SelectedSpace.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/word-checks/Test-SelectedSpace.ps1 -Case T1,T2
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

function Test-Equal($actual, $expected, [string]$what) {
    if (-not [object]::Equals($actual, $expected)) {
        $script:failures += "$what expected [$(Format-StoryText $expected)], got [$(Format-StoryText $actual)]"
    }
}

function Test-Conversion($range, [string]$message = '') {
    $messages = @(Invoke-Conversion $range)
    Test-Equal $messages.Count ([int][bool]$message) 'message count'
    Test-Equal ($messages -join ' | ') $message 'conversion messages'
}

function Test-Selection([string]$expected) {
    $selected = $script:HarnessWord.Selection
    Test-Equal "$($selected.Start)-$($selected.End)" $expected 'selection'
}

function Test-Revisions([string]$expected, [string]$accepted) {
    $items = foreach ($revision in $doc.Revisions) {
        $part = $revision.Range
        "$([int]$revision.Type)@$($part.Start)-$($part.End)[$($part.Text)]"
    }
    Test-Equal ($items -join ',') $expected 'revisions'
    $doc.Revisions.AcceptAll()
    Test-Equal $doc.Content.Text $accepted 'text after accepting revisions'
    $null = $doc.Undo(1)
}

function Test-Result($range, [string]$text, [string]$equation, [string]$selection,
    [int]$paragraphs, [scriptblock]$check, [string]$revisions, [string]$accepted, [int]$undoRevisions) {
    $before = $doc.Content.Text
    Test-Conversion $range
    Test-Equal $doc.Content.Text $text 'text'
    if ($paragraphs) { Test-Equal $doc.Paragraphs.Count $paragraphs 'paragraphs' }
    if ($equation) {
        Test-Equal $doc.OMaths.Count 1 'equations'
        if ($doc.OMaths.Count -eq 1) {
            $math = $doc.OMaths.Item(1)
            Test-Equal "$([int]$math.Type)@$($math.Range.Start)-$($math.Range.End)" $equation 'equation'
        }
    }
    else { Test-Equal $doc.OMaths.Count 0 'equations' }
    Test-Selection $selection
    if ($check) { & $check }
    if ($revisions) { Test-Revisions $revisions $accepted }
    $null = $doc.Undo(1)
    Test-Equal $doc.Content.Text $before 'text after one Undo'
    if ($revisions) { Test-Equal $doc.Revisions.Count $undoRevisions 'revisions after one Undo' }
}

function Test-Refusal($range, [string]$message) {
    $before = $doc.Content.Text
    $selection = "$($range.Start)-$($range.End)"
    Test-Conversion $range $message
    Test-Equal $doc.Content.Text $before 'unchanged text'
    Test-Equal $doc.OMaths.Count 0 'equations'
    Test-Selection $selection
}

function Test-Hidden([int]$position, [int]$end, [string]$text, [string]$equation, [string]$selection, [string]$shownText) {
    $view = $script:HarnessWord.ActiveWindow.View
    $showHidden = $view.ShowHiddenText
    $showAll = $view.ShowAll
    try {
        $view.ShowHiddenText = $false
        $view.ShowAll = $false
        $hidden = $doc.Range($position, $position + 1)
        $hidden.Font.Hidden = $true
        Test-Equal ([string]$hidden.Text) '' 'hidden character before conversion'
        Test-Result $doc.Range(4, $end) $text $equation $selection -Check {
            $view.ShowHiddenText = $true
            try { Test-Equal $doc.Content.Text $shownText 'text with hidden characters shown' }
            finally { $view.ShowHiddenText = $false }
        }
    }
    finally {
        $view.ShowHiddenText = $showHidden
        $view.ShowAll = $showAll
    }
}

$latex = '$x$'
$x = [char]::ConvertFromUtf32(0x1D465)
$ideographic = [char]0x3000
$nbsp = [char]0x00A0
$inline = "see $x here`r"
$tracked = "see $x$latex here`r"
$changes = "1@4-6[$x],2@6-9[$latex]"
$cases = [ordered]@{
    T1 = {
        $doc.Content.Text = 'see $x$ here'
        Test-Result $doc.Range(4, 8) $inline '1@4-6' '6-6'
    }
    T2 = {
        $doc.Content.Text = 'see $x$ here'
        Test-Result $doc.Range(3, 7) $inline '1@4-6' '6-6'
    }
    T3 = {
        $doc.Content.Text = 'see $x$ here'
        Test-Result $doc.Range(3, 8) $inline '1@4-6' '6-6'
    }
    T4 = {
        $doc.Content.Text = 'see  $x$  here'
        Test-Result $doc.Range(3, 10) "see  $x  here`r" '1@5-7' '7-7'
    }
    T5 = {
        $doc.Content.Text = "see`t$latex`there"
        Test-Result $doc.Range(3, 8) "see`t$x`there`r" '1@4-6' '6-6'
    }
    T6 = {
        $doc.Content.Text = "see$ideographic$latex$($ideographic)here"
        Test-Result $doc.Range(3, 8) "see$ideographic$x$($ideographic)here`r" '1@4-6' '6-6'
    }
    T7 = {
        $doc.Content.Text = "see$nbsp$latex$($nbsp)here"
        Test-Result $doc.Range(3, 8) "see$nbsp$x$($nbsp)here`r" '1@4-6' '6-6'
    }
    T8 = {
        $doc.Content.Text = "see $latex`vhere"
        Test-Result $doc.Range(4, 8) "see $x`vhere`r" '1@4-6' '6-6'
    }
    T9 = {
        $doc.Content.Text = "see $latex`rnext"
        Test-Result $doc.Range(4, 8) "see $x`rnext`r" '1@4-6' '6-6' -Paragraphs 2
    }
    T10 = {
        $doc.Content.Text = "first`r$latex next"
        Test-Result $doc.Range(5, 9) "first`r$x next`r" '1@6-8' '8-8' -Paragraphs 2
    }
    T11 = {
        $doc.Content.Text = 'see x here'
        Test-Result $doc.Range(4, 6) $inline '1@4-6' '6-6'
    }
    T12 = {
        $doc.Content.Text = "a`r$latex `rb"
        Test-Result $doc.Range(2, 6) "a`r$x `rb`r" '1@2-4' '4-4' -Paragraphs 3
    }
    T13 = {
        $doc.Content.Text = "a`r$latex `rb"
        Test-Result $doc.Range(2, 7) "a`r$x `rb`r" '1@2-4' '4-4' -Paragraphs 3
    }
    T14 = {
        $doc.Content.Text = 'see \TeX here'
        Test-Result $doc.Range(4, 9) "see TEX here`r" '' '7-7'
    }
    T15 = {
        $doc.Content.Text = "\begin{equation}\label{a}x\end{equation}`rsee \ref{a} here"
        Test-Conversion $doc.Paragraphs.Item(1).Range
        $at = $doc.Paragraphs.Item(2).Range.Start + 4
        Test-Conversion $doc.Range($at, $at + 8)
        Test-Equal ($doc.Content.Text.EndsWith("`rsee 1 here`r", [StringComparison]::Ordinal)) $true 'reference suffix'
        Test-Equal $doc.OMaths.Count 1 'equations'
        Test-Equal ([int]$doc.OMaths.Item(1).Type) 0 'equation type'
        Test-Selection '73-73'
        $null = $doc.Undo(1)
        Test-Equal ($doc.Content.Text.EndsWith("`rsee \ref{a} here`r", [StringComparison]::Ordinal)) $true 'restored suffix'
    }
    T16 = {
        $doc.Content.Text = 'see $x$ here'
        $doc.TrackRevisions = $true
        Test-Result $doc.Range(4, 8) $tracked '1@4-6' '6-6' -Revisions $changes -Accepted $inline -UndoRevisions 0
    }
    T17 = {
        $doc.Content.Text = 'see $x$ zhere'
        $doc.TrackRevisions = $true
        $null = $doc.Range(8, 9).Delete()
        Test-Result $doc.Range(4, 9) "see $x$latex zhere`r" '1@4-6' '6-6' `
            -Revisions "$changes,2@10-11[z]" -Accepted $inline -UndoRevisions 1
    }
    T18 = {
        $doc.Content.Text = 'see $x$here'
        $doc.TrackRevisions = $true
        $doc.Range(7, 7).InsertAfter(' ')
        Test-Result $doc.Range(4, 8) $tracked '1@4-6' '6-6' `
            -Revisions "$changes,1@9-10[ ]" -Accepted $inline -UndoRevisions 1
    }
    T19 = {
        $table = $doc.Tables.Add($doc.Range(0, 0), 1, 2)
        $table.Cell(1, 1).Range.Text = ' $x$ '
        Test-Result $table.Cell(1, 1).Range " $x `r`a`r`a`r`a`r" '1@1-3' '3-3'
    }
    T20 = {
        $doc.Content.Text = 'body'
        $note = $doc.Footnotes.Add($doc.Range(4, 4))
        $note.Range.Text = 'see $x$ here'
        $range = $note.Range.Duplicate
        $range.SetRange($note.Range.Start + 4, $note.Range.Start + 8)
        $before = $note.Range.Text
        Test-Conversion $range
        Test-Equal $note.Range.Text "see $x here" 'footnote text'
        Test-Equal $note.Range.OMaths.Count 1 'footnote equations'
        Test-Selection '8-8'
        $null = $doc.Undo(1)
        Test-Equal $doc.Footnotes.Item(1).Range.Text $before 'footnote text after one Undo'
    }
    T21 = {
        $doc.Content.Text = 'see $x^^$ here'
        Test-Refusal $doc.Range(4, 10) "CorrectEqn: Missing argument: ^ / x^$([char]0x27E8)here$([char]0x27E9)^"
    }
    T22 = {
        $doc.Content.Text = "a`r  \[x\]  `rb"
        Test-Result $doc.Range(2, 12) "a`r$x`rb`r" '0@2-4' '5-5'
    }
    T23 = {
        $doc.Content.Text = "a`r\[x\] `rb"
        Test-Result $doc.Range(2, 8) "a`r$x`rb`r" '0@2-4' '5-5'
    }
    T24 = {
        $doc.Content.Text = "a`rx `rb"
        Test-Result $doc.Range(2, 4) "a`r$x`rb`r" '0@2-4' '5-5'
    }
    T25 = {
        $doc.Content.Text = 'see $x$z here'
        $doc.TrackRevisions = $true
        $null = $doc.Range(7, 8).Delete()
        Test-Result $doc.Range(4, 9) "see $x$($latex)z here`r" '1@4-6' '6-6' `
            -Revisions "1@4-6[$x],2@6-10[$($latex)z]" -Accepted $inline -UndoRevisions 1
    }
    T26 = {
        $doc.Content.Text = 'see z$x$ here'
        $doc.TrackRevisions = $true
        $null = $doc.Range(4, 5).Delete()
        Test-Result $doc.Range(4, 8) "see z$x$latex here`r" '1@5-7' '7-7' `
            -Revisions "2@4-5[z],1@5-7[$x],2@7-10[$latex]" -Accepted $inline -UndoRevisions 1
    }
    T27 = {
        $doc.Content.Text = 'see $x$ here'
        $doc.Range(7, 8).Font.Bold = $true
        Test-Result $doc.Range(4, 8) $inline '1@4-6' '6-6' -Check {
            $space = $doc.Range(6, 7)
            Test-Equal $space.Text ' ' 'trailing space'
            Test-Equal ([int]$space.Font.Bold) (-1) 'bold trailing space'
        }
    }
    T28 = {
        $doc.Content.Text = 'see \ref{zz} here'
        Test-Refusal $doc.Range(4, 13) 'CorrectEqn: Label not found: zz'
    }
    T29 = {
        $doc.Content.Text = "first`r$latex next"
        $doc.TrackRevisions = $true
        Test-Result $doc.Range(5, 9) "first`r$x$latex next`r" '1@6-8' '8-8' -Paragraphs 2 `
            -Revisions "1@6-8[$x],2@8-11[$latex]" -Accepted "first`r$x next`r" -UndoRevisions 0
    }
    T30 = {
        $doc.Content.Text = 'see  h $x$ here'
        Test-Hidden 5 10 "see   $x here`r" '1@7-9' '9-9' "see  h $x here`r"
    }
    T31 = {
        $doc.Content.Text = 'see $x$ h here'
        Test-Hidden 8 10 "see $x  here`r" '1@4-6' '6-6' "see $x h here`r"
    }
    T32 = {
        $doc.Content.Text = 'see h$x$ here'
        Test-Hidden 4 8 $inline '1@5-7' '7-7' "see h$x here`r"
    }
}

# powershell -File passes "-Case T1,T2" as one string.
$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name. Cases: $($cases.Keys -join ', ')" } }
$failedCases = @()
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($name in $Case) {
        Write-Output "== $name"
        $script:failures = @()
        $doc = $script:HarnessWord.Documents.Add()
        try { & $cases[$name] }
        catch { $script:failures += "HARNESS ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
        finally { $doc.Close([ref]0) }
        foreach ($failure in $script:failures) { Write-Output "  FAIL: $failure" }
        if ($script:failures) { $failedCases += $name }
    }
}
finally { Stop-ConversionHarness }
Write-Output "== $($Case.Count) cases, $($failedCases.Count) failed$(if ($failedCases) { ': ' + ($failedCases -join ', ') })"
if ($failedCases) { exit 1 }
