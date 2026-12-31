<#
Converts each case (LatexInputReader.Read(text, true), then OmmlConverter.Convert, LatexMacros.Empty) with the given
Core and prints one line per case: the text, then the serialized OMML or the error. Comparing the output of two
builds line by line shows whether they give the same OMML.
#>
param([string]$Dll, [string]$CasesFile)
Add-Type -Path $Dll
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text) { continue }
    try {
        $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($text, $true))
        "[$text]`t$($p.ToString([Xml.Linq.SaveOptions]::DisableFormatting))"
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "[$text]`tERR $($e.Kind) at $($e.Position)" }
}
[Environment]::Exit(0)
