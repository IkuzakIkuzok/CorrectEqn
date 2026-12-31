param([string]$Dll)
Add-Type -Path $Dll
function T($body, $defs) {
    $macros = if ($defs) { [CorrectEqn.Core.Latex.LatexMacros]::Parse($defs) } else { [CorrectEqn.Core.Latex.LatexMacros]::Empty }
    try { [void][CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($body, 'Display'), $macros); "OK  [$($body -replace "`n",'\n')]" }
    catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "ERR [$($body -replace "`n",'\n')] $($e.Kind) at $($e.Position)" }
}
T "%c`n\begin{equation}a\end{equation}" $null
T "\begin{equation}a\end{equation}%c`n." $null
T '\eq{a}.' '\newcommand\eq[1]{\begin{equation}#1\end{equation}}'
T 'x\eq{a}' '\newcommand\eq[1]{\begin{equation}#1\end{equation}}'
T '\eq{a}' '\newcommand\eq[1]{\begin{equation}#1\end{equation}}'
T '\red\begin{equation}a\end{equation}' '\newcommand\red{\color{red}}'
T '\begin{equation}a\end{equation}\empty' '\newcommand\empty{}'
$r = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately([CorrectEqn.Core.LatexInput]::new('\begin{multline}a\\b\end{multline}', 'Display'), [CorrectEqn.Core.Latex.LatexMacros]::Empty); "approx OK $($r.Approximations.Count)"
foreach ($b in 'x\begin{multline}a\end{multline}', '\begin{multline}a\end{multline}x', '\frac{\begin{multline}a\end{multline}}{2}', '\frac{\begin{multline}a\end{multline}}{\begin{multline}b\end{multline}}') {
    try { [void][CorrectEqn.Core.OmmlConverter]::ConvertApproximately([CorrectEqn.Core.LatexInput]::new($b, 'Display'), [CorrectEqn.Core.Latex.LatexMacros]::Empty); "approx OK [$b]" }
    catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "approx ERR [$b] $($e.Kind) at $($e.Position)" }
}
foreach ($b in 'x\begin{multline}a\end{multline}') {
    try { [void][CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($b, 'Display')); "strict OK" } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "strict ERR [$b] $($e.Kind) at $($e.Position)" }
}
foreach ($b in 'x\begin{equation}a\end{equation}') {
    try { [void][CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($b, 'Inline')); "inline OK" } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "inline ERR [$b] $($e.Kind) at $($e.Position)" }
}
[Environment]::Exit(0)
