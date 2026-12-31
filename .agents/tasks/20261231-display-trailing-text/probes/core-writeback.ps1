param([string]$Dll, [string]$CasesFile, [string]$Out)
Add-Type -Path $Dll
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
$i = 0
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text) { continue }; $i++
    $p = [Xml.Linq.XElement]::Parse([IO.File]::ReadAllText("$Out\$i.xml"), [Xml.Linq.LoadOptions]::PreserveWhitespace)
    $om = @($p.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0]
    try {
        $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, 'Display')
        $again = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($back, $true))
        "[$text] -> [$($back -replace "`r?`n", ' ')] same=$($p.ToString([Xml.Linq.SaveOptions]::DisableFormatting) -ceq $again.ToString([Xml.Linq.SaveOptions]::DisableFormatting))"
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "[$text] -> FAIL $($e.Message)" }
}
[Environment]::Exit(0)
