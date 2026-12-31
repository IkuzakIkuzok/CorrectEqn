<#
Reads each case with EquationSource.Read(text, () => true, LatexMacros.Empty), as the add-in does for a whole
paragraph, and prints the reading's kind and error.
#>
param([string]$Dll, [string]$CasesFile)
Add-Type -Path $Dll
$covers = [Func[bool]] { $true }
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text) { continue }
    $r = [CorrectEqn.Core.EquationSource]::Read($text, $covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty)
    $failure = if ($r.Error) { " error=$($r.Error.Kind) at $($r.Error.Position)" } else { '' }
    "[$text] kind=$($r.Kind)$failure"
}
[Environment]::Exit(0)
