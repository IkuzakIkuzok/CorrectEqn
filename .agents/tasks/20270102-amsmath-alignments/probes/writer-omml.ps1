# Probe for 20270102-amsmath-alignments: reads hand-built OMML back with OmmlLatexWriter.Write of a copied Core (-Dll).
# Lines: id <TAB> mode (Inline/Display) <TAB> m:oMath content (prefix m: for math, w: for WordprocessingML).
# After the read-back, "again" is the read-back of the read-back's strict conversion ("same" when it is unchanged).
param([string]$Dll, [string]$In)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
function Err($e) { while ($e.InnerException) { $e = $e.InnerException }; if ($e.Kind) { "ERR $($e.Kind)@$($e.Position) $($e.Detail)" } else { "ERR $($e.GetType().Name) $($e.Message)" } }
foreach ($line in Get-Content -LiteralPath $In -Encoding UTF8) {
  if (!$line -or $line.StartsWith('#')) { continue }
  $id, $mode, $content = $line.Split("`t", 3)
  $xml = '<m:oMath xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math" xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">' + $content + '</m:oMath>'
  $math = [Xml.Linq.XElement]::Parse($xml)
  $again = ''
  $out = try {
    $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, [CorrectEqn.Core.MathMode]$mode)
    $again = try {
      $c = @(([CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($w, [CorrectEqn.Core.MathMode]$mode))).Descendants($math.Name))[0]
      $w2 = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($c, [CorrectEqn.Core.MathMode]$mode)
      if ($w2 -eq $w) { "`tagain: same" } else { "`tagain: " + ($w2 -replace "`r?`n", '\n') }
    } catch { "`tagain: " + (Err $_.Exception) }
    $w -replace "`r?`n", '\n'
  } catch { Err $_.Exception }
  "$id`t$out$again"
}
