param($Dll)
Add-Type -Path $Dll
$t = '\text{a%b}x'
foreach ($caret in 5, 6) { $p = [CorrectEqn.Core.Editor.BracketMatch]::Find($t, $caret); "caret $caret -> " + $(if ($p) { "$($p.Open) $($p.Close)" } else { 'none' }) }
$t2 = '\text{ab}x'
$p = [CorrectEqn.Core.Editor.BracketMatch]::Find($t2, 6); "no percent, caret 6 -> " + $(if ($p) { "$($p.Open) $($p.Close)" } else { 'none' })
[CorrectEqn.Core.Editor.LatexHighlight]::Scan($t) | ForEach-Object { "$($_.Kind) $($_.Start) $($_.Length)" }
