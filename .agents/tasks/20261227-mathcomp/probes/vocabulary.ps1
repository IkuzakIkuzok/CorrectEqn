# Prototype: the completion vocabulary with the seven new strict names known (user macros stand in for the built-ins).
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll')
$names = 'tcohm', 'tcmu', 'tcperthousand', 'tcpertenthousand', 'tccelsius', 'tccentigrade', 'tcdegree'
$macros = [CorrectEqn.Core.Latex.LatexMacros]::Parse((($names | ForEach-Object { "\newcommand\$_{x}" }) -join "`n"))
$base = [CorrectEqn.Core.Editor.LatexVocabulary]::Build([CorrectEqn.Core.Latex.LatexMacros]::Empty)
$v = [CorrectEqn.Core.Editor.LatexVocabulary]::Build($macros)
"commands: main $($base.Commands.Count), with the names $($v.Commands.Count)"
$c = [CorrectEqn.Core.Editor.LatexCompletion]::Find('\tc', 3, 0, $v)
"\tc: $($c.Names -join ' ')"
foreach ($p in '\math', '\t') { $a = [CorrectEqn.Core.Editor.LatexCompletion]::Find($p, $p.Length, 0, $base); $b = [CorrectEqn.Core.Editor.LatexCompletion]::Find($p, $p.Length, 0, $v); "$p : $($a.Names.Count) -> $($b.Names.Count); first 8 same: $((($a.Names | Select -First 8) -join ',') -eq (($b.Names | Select -First 8) -join ','))" }
foreach ($t in '\tcdigitoldstyle{12}', '\tcohm') { $r = [CorrectEqn.Core.EquationSource]::Read($t, [Func[bool]]{ $false }, [CorrectEqn.Core.Latex.LatexMacros]::Empty); "$t on main: $($r.Kind) $($r.Error.Kind) $($r.ErrorPosition) $($r.Error.Detail)" }
