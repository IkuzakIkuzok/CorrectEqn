param([string]$Dll,[string]$In,[string]$Out)
Add-Type -Path $Dll
$lines = [IO.File]::ReadAllLines($In, [Text.Encoding]::UTF8)
$res = New-Object System.Collections.Generic.List[string]
$M = [System.Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
foreach ($line in $lines) {
  if ($line -eq '') { continue }
  $src = $line.Replace('<NL>', "`n")
  try {
    $p = [CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($src, [CorrectEqn.Core.MathMode]::Inline)))
    $math = $p.Descendants($M + 'oMath') | Select-Object -First 1
    $texts = ($math.Descendants($M + 't') | ForEach-Object { $_.Value }) -join ' '
    $dots = ''
    foreach ($ch in $texts.ToCharArray()) { if ($ch -eq [char]0x2026) { $dots += 'L' } elseif ($ch -eq [char]0x22EF) { $dots += 'C' } }
    try { $w = [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, [CorrectEqn.Core.MathMode]::Inline) } catch { $w = 'WRITE-ERR ' + $_.Exception.InnerException.Message }
    $res.Add("$line`t$dots`t$w")
  } catch { $res.Add("$line`tERR`t" + $_.Exception.InnerException.Message) }
}
[IO.File]::WriteAllLines($Out, $res, (New-Object Text.UTF8Encoding($false)))
