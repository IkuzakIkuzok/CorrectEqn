<#
Writes back the converter's OMML of each case with the given Core and prints the LaTeX with escaped line breaks,
then whether converting that LaTeX gives the same OMML (serialized text compared).
#>
param([string]$Dll, [string]$CasesFile)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text) { continue }
    $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($text, $true))
    $om = @($p.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
    try {
        $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, 'Display')
        $again = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($back, $true))
        $same = $p.ToString([Xml.Linq.SaveOptions]::DisableFormatting) -ceq $again.ToString([Xml.Linq.SaveOptions]::DisableFormatting)
        "[$text] -> `"$($back -replace "`r", '\r' -replace "`n", '\n')`" same=$same"
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "[$text] -> FAIL $($e.Message)" }
}
[Environment]::Exit(0)
