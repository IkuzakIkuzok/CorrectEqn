# Runs the editor's scanners on the cases of cases.tsv against a CorrectEqn.Core.dll.
# Columns: id, scanner, text, argument, argument2, macro definitions (optional; used by find, replace and correct).
# "<LF>" is a line feed; "|" in text marks the caret and is removed.
param($Dll, $Cases)
Add-Type -Path $Dll
$empty = [CorrectEqn.Core.Latex.LatexMacros]::Empty
$vocabulary = [CorrectEqn.Core.Editor.LatexVocabulary]::Build($empty)
function Show-Text($s) { if ($null -eq $s) { return 'null' } return $s.Replace("`r", '<CR>').Replace("`n", '<LF>') }
foreach ($line in Get-Content $Cases) {
    if ($line -eq '' -or $line.StartsWith('#')) { continue }
    $f = $line.Split("`t")
    $id = $f[0]; $kind = $f[1]
    $raw = $f[2].Replace('<LF>', "`n")
    $caret = $raw.IndexOf('|')
    $text = $raw.Replace('|', '')
    $a = if ($f.Count -gt 3) { $f[3].Replace('<LF>', "`n") } else { $null }
    $b = if ($f.Count -gt 4) { $f[4].Replace('<LF>', "`n") } else { $null }
    $macros = if ($f.Count -gt 5 -and $f[5] -ne '') { [CorrectEqn.Core.Latex.LatexMacros]::Parse($f[5]) } else { $empty }
    $out = switch ($kind) {
        'highlight' { (@([CorrectEqn.Core.Editor.LatexHighlight]::Scan($text)) | ForEach-Object { "$($_.Kind) $($_.Start)+$($_.Length)" }) -join ', ' }
        'bracket' { $p = [CorrectEqn.Core.Editor.BracketMatch]::Find($text, $caret); if ($p) { "pair $($p.OpenStart)+$($p.OpenLength) $($p.CloseStart)+$($p.CloseLength)" } else { 'none' } }
        'brace' { $e = [CorrectEqn.Core.Editor.BraceCompletion]::Apply($text, $caret, 0, [char]$a); if ($e) { "edit $($e.ReplaceStart)+$($e.ReplaceLength) '$(Show-Text $e.Replacement)' caret $($e.SelectionStart)" } else { 'none' } }
        'enter' { $e = [CorrectEqn.Core.Editor.EditorIndent]::Enter($text, $caret, 0); "edit $($e.ReplaceStart)+$($e.ReplaceLength) '$(Show-Text $e.Replacement)' caret $($e.SelectionStart)" }
        'complete' { $c = [CorrectEqn.Core.Editor.LatexCompletion]::Find($text, $caret, 0, $vocabulary); if ($c) { "list at $($c.Start) prefix '$($c.Prefix)' $(@($c.Names).Count) names" } else { 'none' } }
        'find' {
            $o = New-Object CorrectEqn.Core.Editor.LatexFindOptions([CorrectEqn.Core.Editor.LatexFindMode]::Structure, $true, $false, $macros)
            $r = [CorrectEqn.Core.Editor.LatexFind]::Find($text, $a, $o)
            "failure $($r.Failure); matches " + ((@($r.Matches) | ForEach-Object { "($($_.Start),$($_.Length))" }) -join ' ')
        }
        'replace' {
            $o = New-Object CorrectEqn.Core.Editor.LatexFindOptions([CorrectEqn.Core.Editor.LatexFindMode]::Structure, $true, $false, $macros)
            $r = [CorrectEqn.Core.Editor.LatexFind]::ReplaceAll($text, $a, $b, $o)
            "failure $($r.Failure); replaced $($r.Replaced) skipped $($r.Skipped); edit $($r.Edit.Start)+$($r.Edit.Length) '$(Show-Text $r.EditText)'"
        }
        'correct' {
            $r = [CorrectEqn.Core.EquationSource]::Read($text, [Func[bool]] { $false }, $macros)
            $c = $r.Correction
            if ($c) { "correction '$($c.Original)' -> '$($c.Replacement)' at $(@($c.Positions) -join ',') text '$(Show-Text $c.Text)'" } else { "no correction; reading $($r.Kind) $($r.Error.Kind) at $($r.ErrorPosition)" }
        }
    }
    "$id $kind | $(Show-Text $raw) | $(Show-Text $a) $(Show-Text $b)$(if ($f.Count -gt 5) { ' | ' + $f[5] }) => $out"
}
