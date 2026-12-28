# Structure-mode find with macros: matches (start, length) or the failure.
param([string]$Dll, [string]$Cases)
Add-Type -Path $Dll
foreach ($line in Get-Content -LiteralPath $Cases -Encoding UTF8) {
    if (!$line) { continue }
    $id, $defs, $text, $find = $line -split "`t"
    $text = $text.Replace('<LF>', "`n")
    $macros = if ($defs) { [CorrectEqn.Core.Latex.LatexMacros]::Parse($defs) } else { [CorrectEqn.Core.Latex.LatexMacros]::Empty }
    $options = [CorrectEqn.Core.Editor.LatexFindOptions]::new([CorrectEqn.Core.Editor.LatexFindMode]::Structure, $true, $false, $macros)
    $r = [CorrectEqn.Core.Editor.LatexFind]::Find($text, $find, $options)
    $m = ($r.Matches | ForEach-Object { "($($_.Start),$($_.Length))" }) -join ' '
    $err = if ($r.Error) { " $($r.Error.Kind) at $($r.Error.Position) [$($r.Error.Detail)]" } else { '' }
    "$id | $text | find $find => failure $($r.Failure) at $($r.FailurePosition)$err; matches $m"
}
