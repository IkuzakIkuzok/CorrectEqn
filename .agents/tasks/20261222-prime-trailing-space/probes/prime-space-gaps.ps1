# Probe (build with -p:EnableTestAutomation=true; close Word first): the text after an inline equation when the
# LaTeX is followed by no space, one space or two spaces, by conversion of the selected "$...$" and by the editor's
# insertion (InsertFromEditor, no macros), in the main text and in a one-paragraph footnote; then one Undo.
# Conversion: "see $<src>$<gap>here". Editor: "see <gap>here" with the caret at 4 (after "see "), so the equation
# lands before the gap. Prints Options.SmartCutPaste first (read only). Spaces '_', paragraph marks <P>, other
# characters above U+007E as <U+XXXX>.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string]$ResultFile = 'result-prime-space-gaps.txt')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Show([string]$s) { ($s.ToCharArray() | ForEach-Object { if ($_ -eq ' ') { '_' } elseif ($_ -eq "`r") { '<P>' } elseif ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
Start-ConversionHarness -Configuration $Configuration
try {
    Note "Options.SmartCutPaste $($script:HarnessWord.Options.SmartCutPaste)"
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $ctor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    foreach ($source in "f'", 'f') {
        foreach ($place in 'main', 'footnote') {
            foreach ($how in 'conversion', 'editor') {
                foreach ($gap in '', ' ', '  ') {
                    $doc = $script:HarnessWord.Documents.Add()
                    try {
                        $text = if ($how -eq 'conversion') { "see `$$source`$$($gap)here" } else { "see $($gap)here" }
                        if ($place -eq 'main') { $doc.Content.Text = "$text`rend"; $base = 0 }
                        else { $doc.Content.Text = "body`rend"; $note = $doc.Footnotes.Add($doc.Range(4, 4)); $note.Range.Text = $text; $base = $note.Range.Start }
                        $range = if ($place -eq 'main') { $doc.Content } else { $doc.Footnotes.Item(1).Range }
                        $before = $range.Text
                        $target = $range.Duplicate
                        if ($how -eq 'conversion') {
                            $target.SetRange($base + 4, $base + 6 + $source.Length)
                            $result = (@(Invoke-Conversion $target) -join ' / ')
                        } else {
                            $target.SetRange($base + 4, $base + 4); $target.Select(); $null = [CorrectEqnHarness.DialogWatcher]::Take()
                            $result = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, "`$$source`$", $false, $ctor.Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))))
                            $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(3000)
                            $result = "$result $(@([CorrectEqnHarness.DialogWatcher]::Take()) -join ' / ')".Trim()
                        }
                        $after = if ($place -eq 'main') { $doc.Content.Text } else { $doc.Footnotes.Item(1).Range.Text }
                        $null = $doc.Undo(1)
                        $undone = if ($place -eq 'main') { $doc.Content.Text } else { $doc.Footnotes.Item(1).Range.Text }
                        Note "[$source] $place $how gap $($gap.Length) | result [$result] | before [$(Show $before)] | after [$(Show $after)] | Undo restores $($undone -eq $before)"
                    }
                    catch { Note "[$source] $place $how gap $($gap.Length) | ERROR $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
                    finally { $doc.Close([ref]0) }
                }
            }
        }
    }
}
finally { Stop-ConversionHarness }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
