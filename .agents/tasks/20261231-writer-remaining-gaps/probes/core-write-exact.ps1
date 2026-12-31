<#
Reads each line as core-write.ps1 of task 20261231-writer-roundtrip-gaps does, converts it and prints the written text
exactly, with each line break as \n (the writer's own check has converted it again). Uses the given Core.
#>
param([string]$Dll, [string]$CasesFile)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text -or $text.StartsWith('#')) { continue }
    try {
        $input = [CorrectEqn.Core.LatexInputReader]::Read($text, $true)
        $om = @([CorrectEqn.Core.OmmlConverter]::Convert($input).Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "ERR [$text] $($e.Kind) at $($e.Position)"; continue }
    try { "OK [$text] -> [" + ([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, $input.Mode) -replace "`n", '\n') + ']' }
    catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "WRITE FAIL [$text] $($e.Message)" }
}
[Environment]::Exit(0)
