# Probe for 20270102-amsmath-alignments: the OMML an alignat-like array would have. Converts each source (strict),
# removes every U+2003 run text directly before an "&" in the runs of the m:eqArr rows (the gap align adds between
# column pairs), and prints the writer's read-back (OmmlLatexWriter.Write) of the result with a copied Core (-Dll).
# Lines: source <TAB> mode (inline when empty).
param([string]$Dll, [string]$In)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
function Err($e) { while ($e.InnerException) { $e = $e.InnerException }; if ($e.Kind) { "ERR $($e.Kind)@$($e.Position) $($e.Detail)" } else { "ERR $($e.GetType().Name) $($e.Message)" } }
foreach ($line in Get-Content -LiteralPath $In -Encoding UTF8) {
  if (!$line -or $line.StartsWith('#')) { continue }
  $f = $line -split "`t"; $mode = if ($f.Count -gt 1 -and $f[1] -eq 'display') { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }
  try {
    $math = @(([CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($f[0], $mode))).Descendants($m + 'oMath'))[0]
    foreach ($t in @($math.Descendants($m + 't'))) { if ($t.Value.Contains([string][char]0x2003 + '&')) { $t.Value = $t.Value.Replace([string][char]0x2003 + '&', '&') } }
    foreach ($t in @($math.Descendants($m + 't'))) { if ($t.Value -eq [string][char]0x2003) { $t.Parent.Remove() } }
    $w = try { [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $mode) -replace "`r?`n", '\n' } catch { Err $_.Exception }
    "$($f[0])`t" + ($math.ToString([Xml.Linq.SaveOptions]::DisableFormatting) -replace ' xmlns:\w+="[^"]*"', '' -replace 'm:', '') + "`tW=$w"
  } catch { "$($f[0])`t" + (Err $_.Exception) }
}
