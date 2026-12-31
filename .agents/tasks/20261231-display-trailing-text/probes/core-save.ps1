param([string]$Dll, [string]$CasesFile, [string]$Out)
Add-Type -Path $Dll
$i = 0
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text) { continue }; $i++
    $p = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInputReader]::Read($text, $true))
    [IO.File]::WriteAllText("$Out\$i.xml", $p.ToString([Xml.Linq.SaveOptions]::DisableFormatting))
}
[Environment]::Exit(0)
