<#
.SYNOPSIS
Writes LaTeX inputs that exercise the bracket lookahead after functions and large operators, one per line, for
tools/compare/Compare-ConversionOutputs.ps1 -InputList.

.DESCRIPTION
Two kinds of input:
- Random sequences (seeded) of functions, large operators, brackets of every kind the lookahead knows, braces, style
  switches, colors, scripts, fractions, \left ... \right, environments and other terminators.
- Deep nestings near the nesting limit: a run of braces around a run of \sin( or \sum( around another run of braces,
  with and without the closing brackets, in the sizes where the limit is reached by the probe or by the real parse.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/compare/New-BracketInputs.ps1 -OutFile $env:TEMP\bracket-inputs.txt
#>
param(
    [Parameter(Mandatory = $true)][string]$OutFile,
    [int]$Count = 20000,
    [int]$Seed = 20261217
)

$ErrorActionPreference = 'Stop'

$tokens = @(
    '\sin', '\sin', '\log', '\sin^2', '\lim_{x}', '\operatorname{f}', '\sum', '\int',
    '(', '(', '(', ')', ')', ')', '[', ']', '\{', '\}', '\langle', '\rangle', '\lfloor', '\rfloor',
    '|', '\|', '\lvert', '\rvert', '\vert', '\Vert', '\big(', '\big)', '\bigm|', '\Bigl[', '\Bigr]',
    '{', '{', '}', '}', 'x', 'x', '1', '+', '=', ',', ' ',
    '\displaystyle', '\textstyle', '\scriptstyle', '\color{red}', '\frac{a}{', '^', '_',
    '\left(', '\right)', '\middle|', '&', '\\', '\begin{matrix}', '\end{matrix}', '\text{t}', '\tag{1}', '\!'
)
$random = [System.Random]::new($Seed)
$lines = [System.Collections.Generic.List[string]]::new()
for ($n = 0; $n -lt $Count; $n++) {
    $length = $random.Next(1, 41)
    $text = [System.Text.StringBuilder]::new()
    for ($i = 0; $i -lt $length; $i++) { [void]$text.Append($tokens[$random.Next($tokens.Count)]) }
    $lines.Add($text.ToString())
}
foreach ($function in '\sin(', '\sum(') {
    foreach ($outer in 0, 100, 200, 240, 250) {
        foreach ($functions in 1, 2, 5, 50, 122, 123, 130) {
            foreach ($inner in 0, 10, 50, 54, 55, 100) {
                foreach ($closed in $false, $true) {
                    $lines.Add(('{' * $outer) + ($function * $functions) + ('{' * $inner) + 'x' + ('}' * $inner) +
                        ($(if ($closed) { ')' * $functions } else { '' })) + ('}' * $outer))
                }
            }
        }
    }
}
[System.IO.File]::WriteAllLines($OutFile, $lines, [System.Text.UTF8Encoding]::new($false))
"$($lines.Count) inputs written to $OutFile"
