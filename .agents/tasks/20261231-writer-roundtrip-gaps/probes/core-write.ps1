# For each case: read with LatexInputReader.Read(text, true), convert, write back with OmmlLatexWriter,
# and convert the written text again. Prints one line: OK with the written text and whether the OMML is the same,
# WRITE FAIL with the writer's construct, or ERR with the conversion error. "same" compares the raw OMML of the two
# conversions; it can be False when the writer succeeded, since the writer itself compares after its normalization.
param([string]$Dll, [string]$CasesFile)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
function First-Math($p) { @($p.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0] }
function Inner($e) { while ($e.InnerException) { $e = $e.InnerException }; $e }
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text -or $text.StartsWith('#')) { continue }
    try {
        $input = [CorrectEqn.Core.LatexInputReader]::Read($text, $true)
        $om = First-Math ([CorrectEqn.Core.OmmlConverter]::Convert($input))
    } catch { $e = Inner $_.Exception; "ERR [$text] $($e.Kind) at $($e.Position)"; continue }
    try {
        $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, $input.Mode)
        $again = First-Math ([CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($back, $input.Mode)))
        $same = [Xml.Linq.XNode]::DeepEquals($om, $again)
        "OK [$text] -> [$($back -replace "`r?`n", ' ')] same=$same"
    } catch { "WRITE FAIL [$text] $((Inner $_.Exception).Message)" }
}
[Environment]::Exit(0)
