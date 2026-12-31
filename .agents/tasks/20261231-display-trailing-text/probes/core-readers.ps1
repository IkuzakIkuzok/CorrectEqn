<#
Other readers of the parser for task 20261231-display-trailing-text: strict style errors against the new rule,
correction offers, structure-mode find, and the writer on a numbered array with a sibling run.
#>
param([string]$Dll)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
$empty = [CorrectEqn.Core.Latex.LatexMacros]::Empty
function Inner($e) { while ($e.InnerException) { $e = $e.InnerException }; $e }
'-- strict conversion (LatexInputReader.Read(text, true), Convert)'
foreach ($text in '\begin{equation}\textstyle\sum_i a\end{equation}.', '\textstyle\sum_i a\begin{equation}b\end{equation}', '\begin{equation}a\end{equation}\hfill', '\begin{equation}\textstyle\sum_i a\end{equation}\hfill') {
    try { [void][CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($text, $true)); "OK  [$text]" }
    catch { $e = Inner $_.Exception; "ERR [$text] $($e.Kind) at $($e.Position)" }
}
'-- EquationSource.Read(text, () => true, Empty): kind, error, suggestions, correction'
$covers = [Func[bool]] { $true }
foreach ($text in '\begin{equation}\alhpa\end{equation}.', '\begin{equaton}x\end{equaton}.', '\begin{equation}a\end{equation}\alhpa', '\begin{equation}\alhpa\end{equation}') {
    $r = [CorrectEqn.Core.EquationSource]::Read($text, $covers, $empty)
    $failure = if ($r.Error) { " error=$($r.Error.Kind) at $($r.Error.Position)" } else { '' }
    $c = $r.Correction
    $fix = if ($c) { "$($c.Original) -> $($c.Replacement)" } else { 'null' }
    "[$text] kind=$($r.Kind)$failure suggestions=[$($r.Suggestions -join ',')] correction=$fix"
}
'-- LatexFind.Find(text, find, Structure, matchCase, whole paragraphs, Empty)'
$options = [CorrectEqn.Core.Editor.LatexFindOptions]::new('Structure', $true, $true, $empty)
foreach ($pair in @(@('\begin{equation}x=1\end{equation}.', 'x'), @('\begin{equation}x=1\end{equation}', '\begin{equation}x=1\end{equation}.'), @('\begin{equation}x=1\end{equation}', 'x'))) {
    $f = [CorrectEqn.Core.Editor.LatexFind]::Find($pair[0], $pair[1], $options)
    $kind = if ($f.Error) { " error=$($f.Error.Kind)" } else { '' }
    "[$($pair[0])] find [$($pair[1])] failure=$($f.Failure) at $($f.FailurePosition)$kind matches=$($f.Matches.Count)"
}
'-- writer on a numbered array with a sibling run <m:r><m:t>.</m:t></m:r>'
foreach ($text in '\begin{equation}x=1\end{equation}', '\begin{equation}a\tag{A}\end{equation}') {
    $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($text, $true))
    $om = @($p.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
    $om.Add([Xml.Linq.XElement]::new([Xml.Linq.XName]::Get('r', $m), [Xml.Linq.XElement]::new([Xml.Linq.XName]::Get('t', $m), '.')))
    try { "[$text]+. -> $([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, 'Display'))" }
    catch { $e = Inner $_.Exception; "[$text]+. -> $($e.GetType().Name) Construct=$($e.Construct)" }
}
[Environment]::Exit(0)
