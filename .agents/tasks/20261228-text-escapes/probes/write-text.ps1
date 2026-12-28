# Reads back an m:oMath holding a math run x and one normal-text run (m:nor) with each text below, as Word stores
# text typed in an equation's normal-text mode, with the given CorrectEqn.Core.dll (display). 20261228-text-escapes.
param([string]$Dll)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
foreach ($t in @('50%', 'a&b', '$5', '{x}', 'a{b', 'a}b', 'a_b', '#1', 'a^b', 'a~b', 'dir\temp', '\alpha', 'a\&b', '\&', 'x % y', '\')) {
    $xml = "<m:oMath xmlns:m='$m'><m:r><m:t>x</m:t></m:r><m:r><m:rPr><m:nor/></m:rPr><m:t xml:space='preserve'>" + [Security.SecurityElement]::Escape($t) + "</m:t></m:r></m:oMath>"
    $math = [Xml.Linq.XElement]::Parse($xml)
    $back = try { [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, 'Display') } catch { 'REFUSED ' + $_.Exception.InnerException.GetType().Name + ': ' + $_.Exception.InnerException.Message }
    "$t`t$back"
}
