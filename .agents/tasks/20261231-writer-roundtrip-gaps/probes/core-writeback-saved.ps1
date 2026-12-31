<#
Writes back each m:oMath saved by word-roundtrip.ps1 with the given Core (in the mode saved with it) and converts the
result again. Prints the case, then the written text or the writer's failure.
#>
param([string]$Dll, [string]$CasesFile, [string]$Out)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -Path $Dll
$lines = @([IO.File]::ReadAllLines($CasesFile) | Where-Object { $_ -and -not $_.StartsWith('#') })
for ($i = 1; $i -le $lines.Count; $i++) {
    $case = $lines[$i - 1] -replace "`t", ' '
    $mode = [CorrectEqn.Core.MathMode][IO.File]::ReadAllText("$Out\mode-$i.txt")
    $om = [Xml.Linq.XElement]::Parse([IO.File]::ReadAllText("$Out\word-$i.xml"), [Xml.Linq.LoadOptions]::PreserveWhitespace)
    try {
        $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, $mode)
        [void][CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($back, $mode))
        "[$case] -> [$($back -replace "`r?`n", ' ')]"
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "[$case] -> FAIL $($e.Message)" }
}
[Environment]::Exit(0)
