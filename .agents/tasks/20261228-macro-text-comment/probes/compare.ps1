# Compares the conversion with macros to the conversion of the hand-expanded input without macros.
param([string]$Dll, [string]$Cases)
Add-Type -Path $Dll
function Convert-Case([string]$Source, [string]$Mode, $Macros) {
    try {
        $input = [CorrectEqn.Core.LatexInput]::new($Source, [CorrectEqn.Core.MathMode]$Mode)
        return [CorrectEqn.Core.OmmlConverter]::Convert($input, $Macros).ToString()
    } catch {
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        return "error $($e.Kind) at $($e.Position) $($e.Detail)"
    }
}
foreach ($line in Get-Content -LiteralPath $Cases -Encoding UTF8) {
    if (!$line) { continue }
    $id, $mode, $defs, $src, $plain = $line -split "`t"
    $src = $src.Replace('<LF>', "`n"); $plain = $plain.Replace('<LF>', "`n")
    $with = Convert-Case $src $mode ([CorrectEqn.Core.Latex.LatexMacros]::Parse($defs))
    $without = Convert-Case $plain $mode ([CorrectEqn.Core.Latex.LatexMacros]::Empty)
    $same = if ($with -ceq $without) { 'same' } else { 'DIFFERENT' }
    $short = if ($with.StartsWith('error')) { $with } else { 'converted' }
    "$id $mode | $($line.Split("`t")[3]) => $short; without macros: $($line.Split("`t")[4]) => $same"
}
