# Probe: which way of setting the text box's colours keeps the font (after the handle exists).
#   BackColor   - WinForms RichTextBox.BackColor (EM_SETBKGNDCOLOR)
#   ForeColor   - WinForms RichTextBox.ForeColor
#   CharFormat  - EM_SETCHARFORMAT, SCF_ALL and then SCF_DEFAULT, CHARFORMAT2W with only CFM_COLOR
#   Both        - BackColor, then CharFormat
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public static class Colors
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct CHARFORMAT2W
    {
        public int cbSize; public int dwMask; public int dwEffects; public int yHeight; public int yOffset;
        public int crTextColor; public byte bCharSet; public byte bPitchAndFamily;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szFaceName;
        public short wWeight; public short sSpacing; public int crBackColor; public int lcid; public int dwReserved;
        public short sStyle; public short wKerning; public byte bUnderlineType; public byte bAnimation; public byte bRevAuthor; public byte bUnderlineColor;
    }
    const int EM_SETCHARFORMAT = 0x0444, SCF_DEFAULT = 0, SCF_ALL = 4, CFM_COLOR = 0x40000000;
    const int WM_CHAR = 0x0102;
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, ref CHARFORMAT2W l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);

    public static bool SetText(RichTextBox box, int colorref, int scope)
    {
        var f = new CHARFORMAT2W(); f.cbSize = Marshal.SizeOf(typeof(CHARFORMAT2W)); f.dwMask = CFM_COLOR; f.crTextColor = colorref; f.szFaceName = "";
        return SendMessage(box.Handle, EM_SETCHARFORMAT, (IntPtr)scope, ref f) != IntPtr.Zero;
    }
    public static void Foreground(RichTextBox box, int colorref) { SetText(box, colorref, SCF_ALL); SetText(box, colorref, SCF_DEFAULT); }
    public static void Type(RichTextBox box, string text) { foreach (var c in text) SendMessage(box.Handle, WM_CHAR, (IntPtr)c, (IntPtr)1); }
}
'@
$type = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll)).GetType('CorrectEqn.Editor.LatexTextBox', $true)
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
function Fonts($box) {
    $parts = @()
    for ($i = 0; $i -lt $box.TextLength; $i++) { $box.Select($i, 1); $parts += "$($box.Text[$i])=$($box.SelectionFont.Name)/$($box.SelectionColor.Name)" }
    $parts -join ' '
}
foreach ($spec in @(@('Consolas', 0), @('BIZ UDゴシック', 128), @('BIZ UDゴシック', 0), @('ＭＳ ゴシック', 128), @('Cascadia Mono', 1))) {
    foreach ($way in 'None', 'BackColor', 'ForeColor', 'CharFormat', 'Both') {
        $font = New-Object Drawing.Font($spec[0], 11, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Point, [byte]$spec[1])
        $box = [Activator]::CreateInstance($type, $true)
        $box.Font = $font
        $null = $box.Handle
        [Colors]::Type($box, 'a')
        switch ($way) {
            'BackColor' { $box.BackColor = [Drawing.Color]::FromArgb(0x1E, 0x1E, 0x1E) }
            'ForeColor' { $box.ForeColor = [Drawing.Color]::FromArgb(0xD4, 0xD4, 0xD4) }
            'CharFormat' { [Colors]::Foreground($box, 0xD4D4D4) }
            'Both' { $box.BackColor = [Drawing.Color]::FromArgb(0x1E, 0x1E, 0x1E); [Colors]::Foreground($box, 0xD4D4D4) }
        }
        $box.Select($box.TextLength, 0)
        [Colors]::Type($box, 'b漢c')
        $box.SelectedText = 'd字e'
        $box.SelectAll(); $box.SelectedText = ''
        [Colors]::Type($box, 'f')
        $after = Fonts $box
        $box.Text = ''
        $box.SelectedText = 'a'; [Colors]::Type($box, 'b漢c'); $box.SelectedText = 'd字e'
        Note "$($spec[0]) charset $($spec[1]) / ${way}: after clearing [$after]; retyped [$(Fonts $box)]"
        $box.Dispose(); $font.Dispose()
    }
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-color-setters.txt')
