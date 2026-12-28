# Approximate conversion with no user macros: the input against the same input with the % escaped.
param([string]$Dll)
Add-Type -Path $Dll
function Convert-Case([string]$Source, [string]$Mode) {
    try {
        $r = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately([CorrectEqn.Core.LatexInput]::new($Source, [CorrectEqn.Core.MathMode]$Mode), [CorrectEqn.Core.Latex.LatexMacros]::Empty)
        $list = ($r.Approximations | ForEach-Object { "$($_.Original) -> $($_.Replacement)" }) -join '; '
        return @($r.Paragraph.ToString(), $list)
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; return @("error $($e.Kind) at $($e.Position) $($e.Detail)", '') }
}
foreach ($c in @(@('Inline', '\text{a%b}\lhd', '\text{a\%b}\lhd'), @('Display', '\tag{a%b}\lhd', '\tag{a\%b}\lhd'))) {
    $a = Convert-Case $c[1] $c[0]; $b = Convert-Case $c[2] $c[0]
    $short = if ($a[0].StartsWith('error')) { $a[0] } else { 'converted' }
    "$($c[0]) $($c[1]) => $short [$($a[1])]; $($c[2]) => " + $(if ($a[0] -ceq $b[0] -and $a[1] -ceq $b[1]) { 'same' } else { "DIFFERENT [$($b[1])]" })
}
