# Prototype check for 20261227-amsmath-names: the completion vocabulary of -Core (main, or the scratch prototype)
# and the names it offers for a few prefixes.
param([string]$Core = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll'))
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Core
$v = [CorrectEqn.Core.Editor.LatexVocabulary]::Build([CorrectEqn.Core.Latex.LatexMacros]::Empty)
"commands: $($v.Commands.Count)"
foreach ($p in '\inj', '\proj', '\varinj', '\co', '\operatornamew', '\H', '\V', '\hd', '\math') {
    $c = [CorrectEqn.Core.Editor.LatexCompletion]::Find($p, $p.Length, 0, $v)
    "{0,-15} {1,2}: {2}" -f $p, @($c.Names | Where-Object { $_ }).Count, (@($c.Names) -join ' ')
}
