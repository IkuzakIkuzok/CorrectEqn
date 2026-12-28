# Reads each line written by save.ps1 and prints the LaTeX and the read-back (OmmlLatexWriter.Write) of its m:oMath
# with the given CorrectEqn.Core.dll (display). Used for result-legacy.txt (20261228-text-escapes).
param([string]$Dll, [string]$In)
Add-Type -Path $Dll
foreach ($line in Get-Content -LiteralPath $In -Encoding UTF8) {
    $latex, $xml = $line -split "`t", 2
    $back = try { [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write([Xml.Linq.XElement]::Parse($xml), 'Display') } catch { 'REFUSED ' + $_.Exception.InnerException.Message }
    "$latex`t" + ($back -replace "`n", ' LF ')
}
