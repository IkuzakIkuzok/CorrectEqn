# Writes hand-built OMML with a copied Core (-Dll): stacks without a rule, bare and in m:d, and a linear fraction.
param([string]$Dll)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$ns = 'xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"'
$cases = [ordered]@{
  'noBar bare' = "<m:oMath $ns><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:oMath>"
  'noBar in []' = "<m:oMath $ns><m:d><m:dPr><m:begChr m:val=`"[`"/><m:endChr m:val=`"]`"/></m:dPr><m:e><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:e></m:d></m:oMath>"
  'linear frac' = "<m:oMath $ns><m:f><m:fPr><m:type m:val=`"lin`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:oMath>"
  'noBar in default d' = "<m:oMath $ns><m:d><m:dPr></m:dPr><m:e><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:e></m:d></m:oMath>"
  'noBar in ()' = "<m:oMath $ns><m:d><m:dPr><m:begChr m:val=`"(`"/><m:endChr m:val=`")`"/></m:dPr><m:e><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:e></m:d></m:oMath>"
  'noBar in {}' = "<m:oMath $ns><m:d><m:dPr><m:begChr m:val=`"{`"/><m:endChr m:val=`"}`"/></m:dPr><m:e><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:e></m:d></m:oMath>"
  'noBar in langle' = "<m:oMath $ns><m:d><m:dPr><m:begChr m:val=`"$([char]0x27E8)`"/><m:endChr m:val=`"$([char]0x27E9)`"/></m:dPr><m:e><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:e></m:d></m:oMath>"
  'noBar in empty chars' = "<m:oMath $ns><m:d><m:dPr><m:begChr m:val=`"`"/><m:endChr m:val=`"`"/></m:dPr><m:e><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:e></m:d></m:oMath>"
  'noBar in [ only' = "<m:oMath $ns><m:d><m:dPr><m:begChr m:val=`"[`"/><m:endChr m:val=`"`"/></m:dPr><m:e><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:e></m:d></m:oMath>"
  'noBar in d with extra' = "<m:oMath $ns><m:d><m:dPr><m:begChr m:val=`"[`"/><m:endChr m:val=`"]`"/></m:dPr><m:e><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f><m:r><m:t>c</m:t></m:r></m:e></m:d></m:oMath>"
  'noBar in | |' = "<m:oMath $ns><m:d><m:dPr><m:begChr m:val=`"|`"/><m:endChr m:val=`"|`"/></m:dPr><m:e><m:f><m:fPr><m:type m:val=`"noBar`"/></m:fPr><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:e></m:d></m:oMath>"
  'bar in []' = "<m:oMath $ns><m:d><m:dPr><m:begChr m:val=`"[`"/><m:endChr m:val=`"]`"/></m:dPr><m:e><m:f><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:e></m:d></m:oMath>"
}
foreach ($k in $cases.Keys) {
  $x = [Xml.Linq.XElement]::Parse($cases[$k])
  try { "$k`t" + [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($x, [CorrectEqn.Core.MathMode]::Inline) } catch { $e=$_.Exception; while($e.InnerException){$e=$e.InnerException}; "$k`tERR $($e.GetType().Name) $($e.Message)" }
}
