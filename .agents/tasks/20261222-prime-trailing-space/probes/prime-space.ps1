# Probe (build with -p:EnableTestAutomation=true; close Word first): the text around an inline equation after its
# conversion, for sources that end with a prime and others, in the main text (with and without Track Changes), a
# footnote (one paragraph, so the conversion adds and removes a temporary paragraph) and a table cell (-Places comment:
# conversion is refused in comments); and
# the text after one Undo. Converts the selected "$...$" of "see $...$ here" through the harness, and in the main
# text also inserts through the editor (InsertFromEditor, no macros) between the two spaces of "see  here".
# Spaces are shown as '_', paragraph marks as <P>, other characters above U+007E as <U+XXXX>.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string]$ResultFile = 'result-prime-space.txt', [string[]]$Places = @('main', 'main tracked', 'editor', 'footnote', 'cell'))
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Show([string]$s) { ($s.ToCharArray() | ForEach-Object { if ($_ -eq ' ') { '_' } elseif ($_ -eq "`r") { '<P>' } elseif ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $ctor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    foreach ($source in "f'", "f''", "x^{-1}+f'", 'f', 'f,', "f'b") {
        foreach ($where in $Places) {
            $doc = $script:HarnessWord.Documents.Add()
            try {
                $text = "see `$$source`$ here"
                switch ($where) {
                    { $_ -in 'main', 'main tracked' } { $doc.Content.Text = "$text`rend"; $story = $doc.Content; $target = $doc.Range(4, 6 + $source.Length) }
                    'editor' { $doc.Content.Text = "see  here`rend"; $story = $doc.Content; $target = $null }
                    'footnote' { $doc.Content.Text = "body`rend"; $note = $doc.Footnotes.Add($doc.Range(4, 4)); $note.Range.Text = $text; $story = $note.Range; $target = $doc.StoryRanges.Item(2).Duplicate; $target.SetRange($note.Range.Start + 4, $note.Range.Start + 6 + $source.Length) }
                    'comment' { $doc.Content.Text = "body`rend"; $comment = $doc.Comments.Add($doc.Range(0, 4), $text); $story = $comment.Range; $target = $comment.Range.Duplicate; $target.SetRange($comment.Range.Start + 4, $comment.Range.Start + 6 + $source.Length) }
                    'cell' { $doc.Content.Text = "end"; $table = $doc.Tables.Add($doc.Range(0, 0), 1, 2); $table.Cell(1, 1).Range.Text = $text; $story = $table.Cell(1, 1).Range; $target = $doc.Range($story.Start + 4, $story.Start + 6 + $source.Length) }
                }
                if ($where -eq 'main tracked') { $doc.TrackRevisions = $true }
                $before = $story.Text
                if ($where -eq 'editor') {
                    $doc.Range(4, 4).Select(); $null = [CorrectEqnHarness.DialogWatcher]::Take()
                    $result = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, "`$$source`$", $false, $ctor.Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))))
                    $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(3000)
                    $result = "$result $(@([CorrectEqnHarness.DialogWatcher]::Take()) -join ' / ')".Trim()
                } else { $result = (@(Invoke-Conversion $target) -join ' / ') }
                $story = switch ($where) { 'footnote' { $doc.Footnotes.Item(1).Range } 'comment' { $comment.Range } 'cell' { $doc.Tables.Item(1).Cell(1, 1).Range } default { $doc.Content } }
                $after = $story.Text
                $revisions = $doc.Revisions.Count
                $doc.TrackRevisions = $false
                $null = $doc.Undo(1)
                $undone = switch ($where) { 'footnote' { $doc.Footnotes.Item(1).Range.Text } 'comment' { $comment.Range.Text } 'cell' { $doc.Tables.Item(1).Cell(1, 1).Range.Text } default { $doc.Content.Text } }
                Note "[$source] $where | result [$result] | after [$(Show $after)] | revisions $revisions | after one Undo [$(Show $undone)] | Undo restores $($undone -eq $before)"
            }
            catch { Note "[$source] $where | ERROR $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
            finally { $doc.Close([ref]0) }
        }
    }
}
finally { Stop-ConversionHarness }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
