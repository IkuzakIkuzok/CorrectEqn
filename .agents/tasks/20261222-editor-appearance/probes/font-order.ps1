# Probe: in which order Font, BackColor, ForeColor and the handle creation keep the editor's font.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$type = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll)).GetType('CorrectEqn.Editor.LatexTextBox', $true)
function Make([string]$order) {
    $box = [Activator]::CreateInstance($type, $true)
    $font = New-Object Drawing.Font('Consolas', 11, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Point, [byte]0)
    foreach ($step in $order.Split(',')) {
        switch ($step) {
            'F' { $box.Font = $font }
            'B' { $box.BackColor = [Drawing.Color]::FromArgb(0x1E, 0x1E, 0x1E) }
            'C' { $box.ForeColor = [Drawing.Color]::FromArgb(0xD4, 0xD4, 0xD4) }
            'H' { $null = $box.Handle }
        }
    }
    $null = $box.Handle
    $box.SelectedText = 'ab'
    $box.Select(0, 1)
    "$order -> SelectionFont $($box.SelectionFont.Name), SelectionColor $($box.SelectionColor.Name)"
}
'F', 'F,H', 'B,C,F', 'F,B,C', 'H,B,C,F', 'F,H,B,C', 'C,F', 'B,F' | ForEach-Object { Make $_ }
