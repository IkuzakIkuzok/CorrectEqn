# (Copied from 20270102-amsmath-stacks with 20270102-amsmath-alignments' names; -Environments reads each variant as an
# environment name in \begin{…}\end{…}.) Suggestions and corrections for unknown commands one edit away from the new names, with a copied Core (-Dll).
# Every deletion, transposition, substitution and insertion of an ASCII letter is tried; the script prints each
# variant with its suggestions and correction. Compare the output of main's Core with the candidate's.
# -From and -To select a range of the sorted variants, so that several runs can share the work.
param([string]$Dll, [int]$From = 0, [int]$To = [int]::MaxValue, [switch]$Environments)
Add-Type -Path $Dll
$never = [Func[bool]]{ $false }
$letters = [char[]]'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'
$names = if ($Environments) { @('alignat','alignedat','xalignat','xxalignat','flalign') } else { @('hdotsfor','displaybreak','raisetag','shoveleft','shoveright') }
$variants = New-Object System.Collections.Generic.SortedSet[string] ([StringComparer]::Ordinal)
foreach ($n in $names) {
  for ($i = 0; $i -le $n.Length; $i++) {
    foreach ($c in $letters) { [void]$variants.Add($n.Substring(0, $i) + $c + $n.Substring($i)) }
    if ($i -eq $n.Length) { continue }
    [void]$variants.Add($n.Remove($i, 1))
    if ($i + 1 -lt $n.Length) { [void]$variants.Add($n.Substring(0, $i) + $n[$i + 1] + $n[$i] + $n.Substring($i + 2)) }
    foreach ($c in $letters) { if ($c -cne $n[$i]) { [void]$variants.Add($n.Substring(0, $i) + $c + $n.Substring($i + 1)) } }
  }
}
$index = -1
foreach ($v in $variants) {
  $index++
  if ($index -lt $From -or $index -ge $To) { continue }
  if ($v.Length -eq 0) { continue }
  $t = if ($Environments) { '$\begin{' + $v + '}{c}a\end{' + $v + '}$' } else { '$\' + $v + '$' }
  $r = [CorrectEqn.Core.EquationSource]::Read($t, $never, [CorrectEqn.Core.Latex.LatexMacros]::Empty)
  $c = $r.Correction
  "$t`t$($r.Kind)`t[" + (($r.Suggestions | ForEach-Object { $_ }) -join ' ') + "]`tcorrection=" + $(if ($c) { $c.Text } else { '' })
}
