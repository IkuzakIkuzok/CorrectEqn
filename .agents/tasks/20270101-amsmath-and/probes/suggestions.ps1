# Suggestions and corrections for unknown commands near the new names (Q4), with a copied Core.
param([string]$Dll)
Add-Type -Path $Dll
$never = [Func[bool]]{ $false }
foreach ($t in '$\and$','$\Aand$','$\Anf$','$\Andd$','$\DOTS$','$\DOTSb$','$\DOTXB$','$\DOTSBB$') {
  $r = [CorrectEqn.Core.EquationSource]::Read($t, $never, [CorrectEqn.Core.Latex.LatexMacros]::Empty)
  $c = $r.Correction
  "$t`t[" + (($r.Suggestions | ForEach-Object { $_ }) -join ' ') + "]`tcorrection=" + $(if ($c) { $c.Text } else { '' })
}
