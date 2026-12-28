# Converts each line of -InputFile with main's Core (-Base) and reads the OMML back with the prototype's writer (-Proto),
# then converts the read-back again with the prototype: equations already in documents must stay readable or be
# refused, never read wrongly. Prints mode, input, read-back (LF for newlines) and whether the reconversion gives the
# same math. 20261228-hash-in-rows (issue #47); result in result-legacy.txt.
param([string]$Base, [string]$Proto, [string]$InputFile)
Add-Type -AssemblyName System.Xml.Linq
$lines = @(Get-Content -LiteralPath $InputFile -Encoding UTF8 | Where-Object { $_ -and -not $_.StartsWith('#') })
$job = Start-Job -ArgumentList $Base, $lines -ScriptBlock { param($dll, $lines) Add-Type -AssemblyName System.Xml.Linq; Add-Type -Path $dll
  foreach ($b in $lines) { foreach ($mode in 'Inline', 'Display') {
    try { $p = [CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($b, [CorrectEqn.Core.MathMode]$mode)))
      "$mode`t$b`t" + @($p.Descendants([Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math' + 'oMath'))[0].ToString([Xml.Linq.SaveOptions]::DisableFormatting) }
    catch { "$mode`t$b`t" } } } }
$rows = Receive-Job -Wait $job
Add-Type -Path $Proto
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
foreach ($row in $rows) {
  $mode, $b, $xml = $row -split "`t", 3
  if (-not $xml) { "$mode`t$b`tmain refuses"; continue }
  $math = [Xml.Linq.XElement]::Parse($xml)
  $math.DescendantsAndSelf().Attributes() | Where-Object { $_.IsNamespaceDeclaration } | ForEach-Object { $_.Remove() }
  try { $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, [CorrectEqn.Core.MathMode]$mode) }
  catch { "$mode`t$b`trefused: " + $_.Exception.InnerException.Message; continue }
  $again = @([CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($w, [CorrectEqn.Core.MathMode]$mode))).Descendants($m + 'oMath'))[0]
  $same = if ([Xml.Linq.XNode]::DeepEquals($math, $again)) { 'same' } else { 'DIFFERENT' }
  "$mode`t$b`t-> " + $w.Replace("`n", ' LF ') + "`t$same"
}
