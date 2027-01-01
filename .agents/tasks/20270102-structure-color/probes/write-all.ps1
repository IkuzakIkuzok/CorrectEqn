<#
For task 20270102-structure-color: converts every input of the compare tool's inputs.json (strict, Inline and
Display, no macros) with the given Core, writes each result back with OmmlLatexWriter and prints one line per case:
"<mode>`t<input>`t<written text>", with "WRITE FAIL <construct>" when the writer refuses. Inputs that do not convert
are skipped. Run once per build and compare the two outputs (write-compare.py).
#>
param([Parameter(Mandatory = $true)][string]$Dll, [Parameter(Mandatory = $true)][string]$Inputs,
    [Parameter(Mandatory = $true)][string]$Out)
Add-Type -AssemblyName System.Xml.Linq
Add-Type -Path $Dll
$m = [Xml.Linq.XNamespace]'http://schemas.openxmlformats.org/officeDocument/2006/math'
$list = [IO.File]::ReadAllText($Inputs) | ConvertFrom-Json
$lines = New-Object System.Collections.Generic.List[string]
foreach ($source in $list) {
    foreach ($mode in 'Inline', 'Display') {
        try {
            $p = [CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($source, [CorrectEqn.Core.MathMode]$mode)))
        } catch { continue }
        $math = @($p.Descendants($m + 'oMath'))[0]
        if ($null -eq $math) { continue }
        try { $text = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, [CorrectEqn.Core.MathMode]$mode) }
        catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; $text = "WRITE FAIL " + $e.Message }
        $key = ($source -replace "`r?`n", '\n') -replace "`t", '\t'
        $lines.Add("$mode`t$key`t$($text -replace "`r?`n", '\n')")
    }
}
[IO.File]::WriteAllLines($Out, $lines, (New-Object Text.UTF8Encoding($false)))
"$($lines.Count) cases"
