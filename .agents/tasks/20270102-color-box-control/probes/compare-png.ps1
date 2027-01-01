<#
Compares the PNGs of two Measure-EquationLayout.ps1 output folders pixel by pixel (V3) and prints one line per sample:
same, DIFF (with the number of differing pixels or the two sizes) or missing.
#>
param([Parameter(Mandatory = $true)][string]$Baseline, [Parameter(Mandatory = $true)][string]$Candidate)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$differ = 0
foreach ($file in Get-ChildItem $Baseline -Filter *.png | Sort-Object Name) {
    $other = Join-Path $Candidate $file.Name
    if (-not (Test-Path $other)) { "$($file.BaseName)`tmissing"; $differ++; continue }
    $a = [System.Drawing.Bitmap]::FromFile($file.FullName)
    $b = [System.Drawing.Bitmap]::FromFile($other)
    try {
        if ($a.Width -ne $b.Width -or $a.Height -ne $b.Height) {
            "$($file.BaseName)`tDIFF size $($a.Width)x$($a.Height) / $($b.Width)x$($b.Height)"; $differ++; continue
        }
        $pixels = 0
        for ($y = 0; $y -lt $a.Height; $y++) {
            for ($x = 0; $x -lt $a.Width; $x++) { if ($a.GetPixel($x, $y) -ne $b.GetPixel($x, $y)) { $pixels++ } }
        }
        if ($pixels) { "$($file.BaseName)`tDIFF $pixels pixels"; $differ++ } else { "$($file.BaseName)`tsame" }
    } finally { $a.Dispose(); $b.Dispose() }
}
"$differ differ"
