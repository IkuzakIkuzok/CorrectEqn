# Regenerate the add-in's multi-resolution window icon with Windows PowerShell 5.1.
param(
    [string]$OutputPath = (Join-Path $PSScriptRoot '..\..\CorrectEqn\Resources\CorrectEqn.ico')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function Draw-WindowIcon([Drawing.Bitmap]$bitmap) {
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    $tile = [Drawing.Drawing2D.GraphicsPath]::new()
    $brush = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(0x18, 0x5A, 0xBD))
    $pen = [Drawing.Pen]::new([Drawing.Color]::White, 5.5)
    try {
        $graphics.SmoothingMode = 'AntiAlias'
        $graphics.PixelOffsetMode = 'HighQuality'
        $scale = $bitmap.Width / 64.0
        $graphics.ScaleTransform($scale, $scale)

        $tile.AddArc(2, 2, 26, 26, 180, 90)
        $tile.AddArc(36, 2, 26, 26, 270, 90)
        $tile.AddArc(36, 36, 26, 26, 0, 90)
        $tile.AddArc(2, 36, 26, 26, 90, 90)
        $tile.CloseFigure()
        $graphics.FillPath($brush, $tile)

        $pen.StartCap = 'Round'
        $pen.EndCap = 'Round'
        $pen.LineJoin = 'Round'
        $graphics.DrawLines($pen, [Drawing.PointF[]]@(
            [Drawing.PointF]::new(11, 35)
            [Drawing.PointF]::new(19, 31)
            [Drawing.PointF]::new(28, 50)
            [Drawing.PointF]::new(41, 13)
            [Drawing.PointF]::new(55, 13)
        ))
    }
    finally {
        $pen.Dispose()
        $brush.Dispose()
        $tile.Dispose()
        $graphics.Dispose()
    }
}

function Write-IconDib([IO.BinaryWriter]$writer, [Drawing.Bitmap]$bitmap) {
    $size = $bitmap.Width
    # BITMAPINFOHEADER counts both the color bitmap and the AND mask in the height.
    $writer.Write(40)
    $writer.Write($size)
    $writer.Write(2 * $size)
    $writer.Write([uint16]1)
    $writer.Write([uint16]32)
    $writer.Write([byte[]]::new(24)) # Uncompressed, remaining fields zero.

    # A little-endian ARGB integer gives the four BGRA bytes of a DIB pixel.
    for ($y = $size - 1; $y -ge 0; $y--) {
        for ($x = 0; $x -lt $size; $x++) {
            $writer.Write($bitmap.GetPixel($x, $y).ToArgb())
        }
    }
    $maskStride = 4 * [Math]::Ceiling($size / 32.0)
    $writer.Write([byte[]]::new($maskStride * $size))
}

function New-IconFrame([int]$size) {
    $bitmap = [Drawing.Bitmap]::new($size, $size, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $stream = [IO.MemoryStream]::new()
    $writer = [IO.BinaryWriter]::new($stream)
    try {
        Draw-WindowIcon $bitmap
        if ($size -eq 256) {
            $bitmap.Save($stream, [Drawing.Imaging.ImageFormat]::Png)
        }
        else {
            Write-IconDib $writer $bitmap
        }
        return ,$stream.ToArray()
    }
    finally {
        $writer.Dispose()
        $bitmap.Dispose()
    }
}

$sizes = 16, 20, 24, 32, 40, 48, 64, 256
$frames = foreach ($size in $sizes) { New-IconFrame $size }

$OutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($OutputPath))
$writer = [IO.BinaryWriter]::new([IO.File]::Create($OutputPath))
try {
    $writer.Write([uint16]0)
    $writer.Write([uint16]1) # ICO
    $writer.Write([uint16]$sizes.Count)
    $offset = 6 + 16 * $sizes.Count
    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $dimension = [byte]($sizes[$i] % 256) # Zero represents 256 pixels.
        $writer.Write($dimension)
        $writer.Write($dimension)
        $writer.Write([byte]0) # Color count
        $writer.Write([byte]0) # Reserved
        $writer.Write([uint16]1)
        $writer.Write([uint16]32)
        $writer.Write($frames[$i].Length)
        $writer.Write($offset)
        $offset += $frames[$i].Length
    }
    foreach ($frame in $frames) { $writer.Write($frame) }
}
finally { $writer.Dispose() }
Write-Output $OutputPath
