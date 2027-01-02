# Probe for 20270102-amsmath-alignments: the editor's completion vocabulary (LatexVocabulary.Build with no macros) of a
# copied Core (-Dll): the number of commands and the environment names, then every command name, one per line.
param([string]$Dll)
Add-Type -Path $Dll
$v = [CorrectEqn.Core.Editor.LatexVocabulary]::Build([CorrectEqn.Core.Latex.LatexMacros]::Empty)
"commands: $($v.Commands.Count)"
"environments: $($v.Environments -join ' ')"
$v.Commands
