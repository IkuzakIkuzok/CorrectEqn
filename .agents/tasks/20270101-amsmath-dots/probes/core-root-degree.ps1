param([string]$Dll)
Add-Type -Path $Dll
foreach ($src in @('\sqrt[\dots\leftroot{2}+]{x}', '\sqrt[\dots\uproot{2}\leftroot{1}=]{x}', '\sqrt[\leftroot{2}\dots+]{x}')) {
  $r = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately((New-Object CorrectEqn.Core.LatexInput($src, [CorrectEqn.Core.MathMode]::Inline)), [CorrectEqn.Core.Latex.LatexMacros]::Empty)
  $M = [System.Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
  $t = ($r.Paragraph.Descendants($M + 't') | ForEach-Object { $_.Value }) -join '|'
  "$src => $t ; approximations: " + (($r.Approximations | ForEach-Object { $_.ToString() }) -join ', ') + " count=" + $r.Approximations.Count
}
