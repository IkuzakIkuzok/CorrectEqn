# Shows, for each case, the converter's OMML, the writer's result, and the writer's first two renderings
# (compact, then grouped) with what reconverting each gives. Non-ASCII characters are shown as {U+XXXX}.
param([string]$Dll, [string]$CasesFile)
Add-Type -Path $Dll
$asm = [Reflection.Assembly]::LoadFrom($Dll)
$w = $asm.GetType('CorrectEqn.Core.Writing.OmmlLatexWriter')
$bf = [Reflection.BindingFlags]'NonPublic,Static,Public,Instance'
$normalize = $w.GetMethod('Normalize', $bf)
$gType = $w.GetNestedType('Grouping', $bf); $sType = $w.GetNestedType('Style', $bf)
$seq = $w.GetMethods($bf) | Where-Object { $_.Name -eq 'Sequence' -and $_.GetParameters()[0].ParameterType -eq [Xml.Linq.XElement] }
$diff = $w.GetMethod('Difference', $bf)
$m = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
function Show-Text([string]$s) { [regex]::Replace($s, '[^\x20-\x7e]', { param($c) '{U+' + ([int][char]$c.Value).ToString('X4') + '}' }) }
function Show-Node($e) {
    if ($null -eq $e) { return '' }
    $s = $e.ToString([Xml.Linq.SaveOptions]::DisableFormatting)
    $s = $s -replace ' xmlns(:\w+)?="[^"]*"', '' -replace ' \w+:val=', ' v=' -replace '<(\w+):', '<' -replace '</(\w+):', '</'
    Show-Text $s
}
function First-Math($p) { @($p.Descendants([Xml.Linq.XName]::Get('oMath', $m)))[0] }
function Inner($e) { while ($e.InnerException) { $e = $e.InnerException }; $e }
foreach ($text in [IO.File]::ReadAllLines($CasesFile)) {
    if (-not $text) { continue }
    "== [$text]"
    $input = [CorrectEqn.Core.LatexInputReader]::Read($text, $true)
    $mode = $input.Mode
    $om = First-Math ([CorrectEqn.Core.OmmlConverter]::Convert($input))
    $math = $normalize.Invoke($null, @($om, $mode))
    '  normalized: ' + (Show-Node $math)
    try { '  write: [' + (Show-Text ([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($om, $mode))) + ']' } catch { '  write FAILS: ' + (Inner $_.Exception).Message }
    $g = [Activator]::CreateInstance($gType, $true)
    $style = [Activator]::CreateInstance($sType, @($g, ($mode -eq 'Display'), ($mode -eq 'Display'), 0, ''))
    foreach ($pass in 'compact', 'grouped') {
        $gType.GetMethod('Reset', $bf).Invoke($g, $null)
        try { $r = $seq.Invoke($null, @($math, $style)) } catch { "  $pass render FAILS: " + (Inner $_.Exception).Message; continue }
        "  $pass render: [" + (Show-Text $r) + ']'
        try {
            $an = $normalize.Invoke($null, @((First-Math ([CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($r, $mode)))), $mode))
            if ([Xml.Linq.XNode]::DeepEquals($math, $an)) { '    same' } else {
                '    differs at: ' + (Show-Node ($diff.Invoke($null, @($math, $an))))
                '    reconverted: ' + (Show-Node $an)
            }
        } catch { $e = Inner $_.Exception; "    reconvert error: $($e.Kind) at $($e.Position) $($e.Detail)" }
    }
}
[Environment]::Exit(0)
