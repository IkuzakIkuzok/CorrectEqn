param([string]$Dll, [string]$CasesFile)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text) { continue }
    try {
        $input = [CorrectEqn.Core.LatexInputReader]::Read($text, $true)
        $p = [CorrectEqn.Core.OmmlConverter]::Convert($input)
        $om = @($p.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
        try {
            $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, $input.Mode)
            $again = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($back, $true))
            $same = [Xml.Linq.XNode]::DeepEquals($p, $again)
            "OK [$text] -> [$($back -replace "`r?`n", ' ')] same=$same"
        } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "OK [$text] -> WRITE/RECONVERT FAIL $($e.Message)" }
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "ERR [$text] $($e.Kind) at $($e.Position)" }
}
[Environment]::Exit(0)
