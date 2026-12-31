param([string]$Dll,[string]$In,[string]$Out)
Add-Type -Path $Dll
$lines = [IO.File]::ReadAllLines($In, [Text.Encoding]::UTF8)
$res = New-Object System.Collections.Generic.List[string]
$M = [System.Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$plus = [CorrectEqn.Core.Latex.LatexMacros]::Parse('\newcommand{\plus}{+}\newcommand{\lee}{\le}\newcommand{\cm}{,}')
foreach ($line in $lines) {
  if ($line -eq '') { continue }
  $parts = $line.Split("`t"); $src = $parts[0].Replace('<NL>', "`n"); $kind = if ($parts.Count -gt 1) { $parts[1] } else { 'inline' }
  $mode = if ($kind -eq 'display') { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }
  $inp = New-Object CorrectEqn.Core.LatexInput($src, $mode)
  try {
    if ($kind -eq 'approx') { $p = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($inp, [CorrectEqn.Core.Latex.LatexMacros]::Empty).Paragraph }
    elseif ($kind -eq 'macros') { $p = [CorrectEqn.Core.OmmlConverter]::Convert($inp, $plus) }
    else { $p = [CorrectEqn.Core.OmmlConverter]::Convert($inp) }
    $math = $p.Descendants($M + 'oMath') | Select-Object -First 1
    $texts = ($math.Descendants($M + 't') | ForEach-Object { $_.Value }) -join '|'
    $dots = ''
    foreach ($ch in $texts.ToCharArray()) { if ($ch -eq [char]0x2026) { $dots += 'L' } elseif ($ch -eq [char]0x22EF) { $dots += 'C' } }
    try { $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $mode) } catch { $w = 'WRITE-ERR ' + $_.Exception.InnerException.Message }
    $res.Add("$line`t$dots`t$texts`t$w")
  } catch { $res.Add("$line`tERR`t" + $_.Exception.InnerException.Message) }
}
[IO.File]::WriteAllLines($Out, $res, (New-Object Text.UTF8Encoding($false)))
