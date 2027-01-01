# Reads back the equations of result-word-typed-stack-omml.txt (word-typed-stack.ps1) with a copied Core (-Dll).
param([string]$Dll)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
foreach ($line in Get-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-word-typed-stack-omml.txt')) {
    $name, $xml = $line -split "`t", 2
    $x = [Xml.Linq.XElement]::Parse($xml)
    $kinds = (@($x.Descendants()) | Where-Object { $_.Name.LocalName -in 'f', 'd', 'type', 'begChr', 'endChr' } | ForEach-Object {
        $v = $_.Attribute($m + 'val'); if ($v) { "$($_.Name.LocalName)=$(($v.Value.ToCharArray() | ForEach-Object { 'U+{0:X4}' -f [int]$_ }) -join '')" } else { $_.Name.LocalName } }) -join ' '
    try { $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($x, [CorrectEqn.Core.MathMode]::Inline) } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; $w = "ERR $($e.GetType().Name) $($e.Message)" }
    "$name`t$kinds`t$w"
}
