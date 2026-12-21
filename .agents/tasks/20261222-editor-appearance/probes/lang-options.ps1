# Probe: whether clearing RichEdit's IMF_DUALFONT / IMF_AUTOFONT language options keeps ASCII in the chosen font.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public static class Lang
{
    const int WM_CHAR = 0x0102, EM_SETLANGOPTIONS = 0x0400 + 120, EM_GETLANGOPTIONS = 0x0400 + 121;
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    public static int Get(RichTextBox box) { return (int)SendMessage(box.Handle, EM_GETLANGOPTIONS, IntPtr.Zero, IntPtr.Zero); }
    public static void Set(RichTextBox box, int options) { SendMessage(box.Handle, EM_SETLANGOPTIONS, IntPtr.Zero, (IntPtr)options); }
    public static void Type(RichTextBox box, string text) { foreach (var c in text) SendMessage(box.Handle, WM_CHAR, (IntPtr)c, (IntPtr)1); }
}
'@
$type = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll)).GetType('CorrectEqn.Editor.LatexTextBox', $true)
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
function Fonts($box) {
    $parts = @()
    for ($i = 0; $i -lt $box.TextLength; $i++) { $box.Select($i, 1); $parts += "$($box.Text[$i])=$($box.SelectionFont.Name)" }
    $parts -join ' '
}
$IMF_AUTOFONT = 0x2; $IMF_DUALFONT = 0x80
foreach ($spec in @(@('Consolas', 0), @('BIZ UDゴシック', 128), @('BIZ UDゴシック', 0), @('ＭＳ ゴシック', 128), @('源ノ角ゴシック Code JP R', 128), @('Cascadia Mono', 1))) {
    foreach ($clear in 0, $IMF_DUALFONT, $IMF_AUTOFONT, ($IMF_DUALFONT -bor $IMF_AUTOFONT)) {
        $font = New-Object Drawing.Font($spec[0], 11, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Point, [byte]$spec[1])
        $box = [Activator]::CreateInstance($type, $true)
        $box.Font = $font
        $null = $box.Handle
        $before = [Lang]::Get($box)
        [Lang]::Set($box, $before -band -bnot $clear)
        [Lang]::Type($box, 'ab漢c')
        $box.SelectedText = 'd字e'
        [Lang]::Type($box, 'f')
        $box.SelectAll(); $box.SelectedText = ''
        [Lang]::Type($box, 'g漢h')
        Note ("{0} charset {1}, options 0x{2:X} cleared 0x{3:X}: {4}" -f $spec[0], $spec[1], $before, $clear, (Fonts $box))
        $box.Dispose(); $font.Dispose()
    }
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-lang-options.txt')
