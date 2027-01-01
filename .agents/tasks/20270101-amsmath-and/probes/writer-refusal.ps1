# Writes a:box(&z):b and a:box(U+2004 &z U+2004):b with a copied Core; prints the exception (C6).
param([string]$Dll)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$ns = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
foreach ($text in '&z', ([string][char]0x2004 + '&z' + [char]0x2004)) {
  $xml = "<m:oMath xmlns:m='$ns'><m:r><m:t>a</m:t></m:r><m:box><m:e><m:r><m:t xml:space='preserve'>$([Security.SecurityElement]::Escape($text))</m:t></m:r></m:e></m:box><m:r><m:t>b</m:t></m:r></m:oMath>"
  try { [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write([Xml.Linq.XElement]::Parse($xml), [CorrectEqn.Core.MathMode]::Inline) }
  catch { $e = $_.Exception.InnerException; "$($text.Length) chars: $($e.GetType().FullName): $($e.Message)" }
}
