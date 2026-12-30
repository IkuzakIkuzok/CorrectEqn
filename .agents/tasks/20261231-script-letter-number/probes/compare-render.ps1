param([string]$Dir)
Add-Type -AssemblyName System.Drawing
foreach ($i in 1..9) {
  $a = [Drawing.Bitmap]::new((Join-Path $Dir "P${i}a.png")); $b = [Drawing.Bitmap]::new((Join-Path $Dir "P${i}b.png"))
  $diff = 0
  if ($a.Width -eq $b.Width -and $a.Height -eq $b.Height) {
    for ($x = 0; $x -lt $a.Width; $x++) { for ($y = 0; $y -lt $a.Height; $y++) { if ($a.GetPixel($x, $y) -ne $b.GetPixel($x, $y)) { $diff++ } } }
  }
  "P$i size $($a.Width)x$($a.Height) vs $($b.Width)x$($b.Height), differing pixels $diff"
  $a.Dispose(); $b.Dispose()
}
