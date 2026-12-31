<#
Writes back each m:oMath saved by word-readback.ps1 with the given Core and converts the result again.
#>
param([string]$Dll, [string]$CasesFile, [string]$Out)
Add-Type -Path $Dll
$i = 0
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text) { continue }; $i++
    $om = [Xml.Linq.XElement]::Parse([IO.File]::ReadAllText("$Out\word-$i.xml"), [Xml.Linq.LoadOptions]::PreserveWhitespace)
    try {
        $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, 'Display')
        $again = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($back, $true))
        "[$text] -> [$($back -replace "`r?`n", ' ')] converts again: $($again.Name.LocalName)"
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "[$text] -> FAIL $($e.Kind) $($e.Message)" }
}
[Environment]::Exit(0)
