param([string]$Dll, [string]$Cases)
Add-Type -Path $Dll
$ns = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
foreach ($line in Get-Content -LiteralPath $Cases -Encoding UTF8) {
    if (!$line) { continue }
    $parts = $line -split "`t"
    $defs = $parts[0].Replace('<LF>', "`n"); $src = $parts[1].Replace('<LF>', "`n")
    $macros = [CorrectEqn.Core.Latex.LatexMacros]::Parse($defs)
    try {
        $x = [CorrectEqn.Core.OmmlConverter]::Convert([CorrectEqn.Core.LatexInput]::new($src, [CorrectEqn.Core.MathMode]::Inline), $macros)
        $runs = @($x.Descendants([System.Xml.Linq.XName]::Get('r', $ns)) | ForEach-Object {
            $t = ($_.Descendants([System.Xml.Linq.XName]::Get('t', $ns)) | ForEach-Object { $_.Value }) -join ''
            $nor = if (@($_.Descendants([System.Xml.Linq.XName]::Get('nor', $ns))).Count -gt 0) { 'N' } else { 'M' }
            "$nor[$t]" })
        $back = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write(@($x.DescendantsAndSelf([System.Xml.Linq.XName]::Get("oMath", $ns)))[0], [CorrectEqn.Core.MathMode]::Inline, $macros)
        "$($parts[0]) | $($parts[1]) => $($runs -join ' ') ; back: $back"
    } catch { "$($parts[0]) | $($parts[1]) => error $($e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "$($e.Kind) at $($e.Position) $($e.Detail) $($e.GetType().Name): $($e.Message)")" }
}
