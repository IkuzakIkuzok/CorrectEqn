# Types the demo LaTeX into the running Word at a steady, human-like pace, for recording docs/images/demo.gif
# (see tools/demo/README.md). Start it, then switch to Word within the delay; it types at the caret.
param(
    [int]$DelaySeconds = 5
)

$text = '$$\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}$$'
$word = [Runtime.InteropServices.Marshal]::GetActiveObject("Word.Application")

Start-Sleep -Seconds $DelaySeconds

foreach ($c in $text.ToCharArray()) {
    $word.Selection.TypeText([string]$c)
    Start-Sleep -Milliseconds (Get-Random -Minimum 45 -Maximum 85)
}
