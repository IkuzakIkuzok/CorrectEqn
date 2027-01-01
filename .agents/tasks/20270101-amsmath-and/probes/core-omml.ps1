# Convert each line (source<TAB>kind) with a copied Core and print the math's runs and the read-back.
# kind: inline (default), display, approx, macros (the macros of -Macros). With -Xml, the third column is the
# oMath element's XML (unformatted) instead of the compact form.
param([string]$Dll, [string]$In, [string]$Out, [string]$Macros = '', [switch]$Xml)
$ErrorActionPreference = 'Stop'
Add-Type -Path $Dll
$M = [System.Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$defs = if ($Macros) { [CorrectEqn.Core.Latex.LatexMacros]::Parse($Macros) } else { [CorrectEqn.Core.Latex.LatexMacros]::Empty }
function Show-Node($node) {
    # Compact form: m:t text in quotes, other m: elements by local name with children in brackets.
    if ($node.Name -eq ($M + 't')) { return '"' + (($node.Value.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or [int]$_ -lt 33) { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join ' ') + '"' }
    $children = @($node.Elements() | Where-Object { $_.Name.Namespace -eq $M -and $_.Name.LocalName -notlike '*Pr' } | ForEach-Object { Show-Node $_ })
    $name = $node.Name.LocalName
    if ($name -eq 'r') { return ($children -join '') }
    if ($name -eq 'e' -and $children.Count -eq 1) { return $children[0] }
    return "$name[" + ($children -join ' ') + ']'
}
$res = New-Object System.Collections.Generic.List[string]
foreach ($line in [IO.File]::ReadAllLines($In, [Text.Encoding]::UTF8)) {
    if ($line -eq '' -or $line.StartsWith('#')) { continue }
    $parts = $line.Split("`t"); $src = $parts[0].Replace('<NL>', "`n"); $kind = if ($parts.Count -gt 1) { $parts[1] } else { 'inline' }
    $mode = if ($kind -eq 'display') { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }
    $inp = New-Object CorrectEqn.Core.LatexInput($src, $mode)
    try {
        if ($kind -eq 'approx') { $r = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($inp, $defs); $p = $r.Paragraph; $extra = ' approx=' + (@($r.Approximations | ForEach-Object { $_.ToString() }) -join ',') }
        else { $p = [CorrectEqn.Core.OmmlConverter]::Convert($inp, $defs); $extra = '' }
        $math = $p.Descendants($M + 'oMath') | Select-Object -First 1
        $shown = if ($Xml) { $math.ToString([System.Xml.Linq.SaveOptions]::DisableFormatting) } else { (@($math.Elements() | ForEach-Object { Show-Node $_ }) -join ' ') }
        try { $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $mode) } catch { $w = 'WRITE-ERR ' + $_.Exception.InnerException.Message }
        $res.Add("$line`t$shown$extra`t$w")
    }
    catch {
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        $res.Add("$line`tERR " + $e.GetType().Name + ': ' + $e.Message)
    }
}
[IO.File]::WriteAllLines($Out, $res, (New-Object Text.UTF8Encoding($false)))
