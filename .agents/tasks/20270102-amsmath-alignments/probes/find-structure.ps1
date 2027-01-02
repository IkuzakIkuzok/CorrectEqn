# (Copied from 20270102-amsmath-fractions through 20270102-amsmath-stacks.)
# Structure-mode find (and, with a third column, ReplaceAll) with a copied Core (-Dll): text <TAB> find <TAB> replacement.
param([string]$Dll, [string]$In)
[Console]::OutputEncoding = [Text.Encoding]::UTF8 # added in 20270102-amsmath-stacks: keep "…" in redirected output
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$opt = [CorrectEqn.Core.Editor.LatexFindOptions]::new([CorrectEqn.Core.Editor.LatexFindMode]::Structure, $true, $false, [CorrectEqn.Core.Latex.LatexMacros]::Empty)
foreach ($line in Get-Content -LiteralPath $In -Encoding UTF8) {
  if (!$line -or $line.StartsWith('#')) { continue }
  $f = $line -split "`t"
  $r = [CorrectEqn.Core.Editor.LatexFind]::Find($f[0], $f[1], $opt)
  $out = "$($f[0])`tfind $($f[1]):"
  if ($r.Failure) { $out += " FAIL $($r.Failure)@$($r.FailurePosition)" } else { $out += ' ' + (($r.Matches | ForEach-Object { $f[0].Substring($_.Start, $_.Length) + "@$($_.Start)" }) -join ',') }
  if ($f.Count -gt 2) {
    $x = [CorrectEqn.Core.Editor.LatexFind]::ReplaceAll($f[0], $f[1], $f[2], $opt)
    $err = if ($x.Error) { " error=$($x.Error.Kind)@$($x.Error.Position)" } else { '' }
    $out += "`treplace->$($f[2]): replaced=$($x.Replaced) skipped=$($x.Skipped) failure=$($x.Failure)@$($x.FailurePosition)$err text=[$(if ($x.Replaced) { $f[0].Substring(0, $x.Edit.Start) + $x.EditText + $f[0].Substring($x.Edit.Start + $x.Edit.Length) })]"
  }
  $out
}
