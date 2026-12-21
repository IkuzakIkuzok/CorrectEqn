param([string]$Out)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$line = 'a' + [char]0x6F22 + [char]0x5B57 + '\frac{x}{y} \alpha_{i}  yen:' + [char]0xA5 + '  WWii||'
$names = 'Consolas', 'BIZ UDGothic', 'MS Gothic', 'Yu Gothic', 'Meiryo', 'Cascadia Mono'
$bmp = New-Object Drawing.Bitmap 900, (40 * $names.Count); $g = [Drawing.Graphics]::FromImage($bmp); $g.Clear([Drawing.Color]::White)
$y = 4
foreach ($n in $names) {
  $f = New-Object Drawing.Font($n, 14)
  [Windows.Forms.TextRenderer]::DrawText($g, ('{0,-14}' -f $f.Name), (New-Object Drawing.Font('Segoe UI', 11)), (New-Object Drawing.Point 4, $y), [Drawing.Color]::Gray)
  [Windows.Forms.TextRenderer]::DrawText($g, $line, $f, (New-Object Drawing.Point 170, $y), [Drawing.Color]::Black, [Windows.Forms.TextFormatFlags]::NoPrefix)
  $y += 40
}
$bmp.Save($Out); "saved"
