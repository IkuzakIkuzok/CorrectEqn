# Windows PowerShell 5.1. Run after the normal Release build, or use -Case File before building.
# Use -Case Manual for the human checks in Word (20261220-window-icon, A4-A6).
param(
    [ValidateSet('File', 'Manifest', 'Manual')]
    [string[]]$Case = @('File', 'Manifest')
)

$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '..\CorrectEqn'
$path = Join-Path $project 'Resources\CorrectEqn.ico'

function Test-IconFile {
    Add-Type -AssemblyName System.Drawing
    $bytes = [IO.File]::ReadAllBytes($path)
    $temp = [IO.Path]::GetTempFileName()
    try {
        powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'New-Icon.ps1') -OutputPath $temp
        if ($LASTEXITCODE -ne 0) { throw "A1: New-Icon.ps1 exited with $LASTEXITCODE" }
        if (![Linq.Enumerable]::SequenceEqual($bytes, [IO.File]::ReadAllBytes($temp))) {
            throw 'A1: regenerated icon differs from CorrectEqn.ico'
        }
        Write-Output 'PASS A1: identical bytes'
    }
    finally { Remove-Item -LiteralPath $temp }

    $sizes = 16, 20, 24, 32, 40, 48, 64, 256
    if ([BitConverter]::ToUInt32($bytes, 0) -ne 65536 -or [BitConverter]::ToUInt16($bytes, 4) -ne $sizes.Count) {
        throw 'A2: expected an ICO with eight entries'
    }
    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $size = $sizes[$i]
        $entry = 6 + 16 * $i
        $dimension = $size % 256
        if ($bytes[$entry] -ne $dimension -or $bytes[$entry + 1] -ne $dimension -or
            $bytes[$entry + 2] -ne 0 -or $bytes[$entry + 3] -ne 0 -or
            [BitConverter]::ToUInt16($bytes, $entry + 4) -ne 1 -or [BitConverter]::ToUInt16($bytes, $entry + 6) -ne 32) {
            throw "A2: invalid directory entry for size $size"
        }
        $length = [BitConverter]::ToUInt32($bytes, $entry + 8)
        $offset = [BitConverter]::ToUInt32($bytes, $entry + 12)
        if ($offset + $length -gt $bytes.Length) { throw "A2: truncated frame at size $size" }
        if ($size -eq 256) {
            if ([BitConverter]::ToString($bytes, $offset, 8) -ne '89-50-4E-47-0D-0A-1A-0A') {
                throw 'A2: expected a PNG at size 256'
            }
            continue
        }

        $mask = $offset + 40 + 4 * $size * $size
        if ([BitConverter]::ToInt32($bytes, $offset) -ne 40 -or
            [BitConverter]::ToInt32($bytes, $offset + 4) -ne $size -or
            [BitConverter]::ToInt32($bytes, $offset + 8) -ne 2 * $size -or
            [BitConverter]::ToUInt16($bytes, $offset + 12) -ne 1 -or
            [BitConverter]::ToUInt16($bytes, $offset + 14) -ne 32 -or
            $offset + $length -ne $mask + 4 * [Math]::Ceiling($size / 32) * $size -or
            ($bytes[$mask..($offset + $length - 1)] -ne 0)) {
            throw "A2: invalid DIB or AND mask at size $size"
        }

        $icon = New-Object System.Drawing.Icon $path, $size, $size
        try {
            if ($icon.Width -ne $size -or $icon.Height -ne $size) { throw "A2: failed to load size $size" }
            if ($size -eq 16) {
                $bitmap = $icon.ToBitmap()
                try {
                    if ($bitmap.GetPixel(8, 8).A -eq 0 -or $bitmap.GetPixel(0, 0).A -ne 0) {
                        throw 'A2: unexpected center or corner transparency at size 16'
                    }
                }
                finally { $bitmap.Dispose() }
            }
        }
        finally { $icon.Dispose() }
    }
    Write-Output 'PASS A2: frame formats, sizes and transparency'
}

function Test-IconManifest {
    $assembly = [Reflection.Assembly]::ReflectionOnlyLoadFrom((Join-Path $project 'bin\Release\CorrectEqn.dll'))
    if ($assembly.GetManifestResourceNames() -cnotcontains 'CorrectEqn.Resources.CorrectEqn.ico') {
        throw 'A3: missing CorrectEqn.Resources.CorrectEqn.ico in Release build'
    }
    Write-Output 'PASS A3: embedded icon'
}

function Confirm-WindowIcon([string]$id, [string]$expected) {
    Write-Output "Expect $expected with a blue square and white square-root sign at the left of the title bar."
    if ((Read-Host "$id - do the window and icon match? [y/N]") -ne 'y') { throw "FAIL $id" }
    Write-Output "PASS $id"
}

if ($Case -contains 'File') { Test-IconFile }
if ($Case -contains 'Manifest') { Test-IconManifest }
if ($Case -contains 'Manual') {
    Write-Output 'After a normal Release build, start Word from Start and open a blank document.'
    Write-Output 'Use the LaTeX group on the Insert tab (or the equivalent commands in your language).'
    Write-Output 'Click LaTeX Editor.'
    Confirm-WindowIcon A4 'the LaTeX Editor window'
    Write-Output 'Close the editor. Type \begin{equation} a=b \end{equation} and select the whole paragraph.'
    Write-Output 'Click LaTeX -> Equation, click inside the converted a=b, then click Labels.'
    Confirm-WindowIcon A5 'the CorrectEqn window showing "(1)  (no label)"'
    Write-Output 'Select that row and click Add Label...'
    Confirm-WindowIcon A6 'the CorrectEqn - Add Label dialog'
}
