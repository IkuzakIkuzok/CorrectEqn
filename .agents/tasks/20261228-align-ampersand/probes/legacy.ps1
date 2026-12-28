# Converts \& cases with main (Base) and reads the OMML back with the prototype writer (Proto): equations already in
# documents must stay readable. Result: result-legacy.txt.
param([string]$Base, [string]$Proto)
Add-Type -AssemblyName System.Xml.Linq
# Load main under a separate context: read the OMML strings first.
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
$job = Start-Job -ArgumentList $Base -ScriptBlock { param($dll) Add-Type -AssemblyName System.Xml.Linq; Add-Type -Path $dll
  foreach ($b in @('a\&b', '\&', 'x^{a\&b}', '\frac{\&}{2}', '\begin{cases}a\&b&c\end{cases}', 'a\;\&\;b')) { foreach ($mode in 'Inline','Display') {
    $p = [CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($b, [CorrectEqn.Core.MathMode]$mode)))
    "$mode`t$b`t" + @($p.Descendants([Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math' + 'oMath'))[0].ToString([Xml.Linq.SaveOptions]::DisableFormatting) } } }
$rows = Receive-Job -Wait $job
Add-Type -Path $Proto
foreach ($row in $rows) { $mode, $b, $xml = $row -split "`t", 3
  $math = [Xml.Linq.XElement]::Parse($xml)
  $w = try { [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, [CorrectEqn.Core.MathMode]$mode) } catch { 'refused: ' + $_.Exception.InnerException.Message }
  "$mode`t$b`t-> $w" }
