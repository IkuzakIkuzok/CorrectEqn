# Probe: text set before the handle exists (as EditorWindow does for an existing equation), then the language
# options and colours applied after the handle (the planned OnHandleCreated). Which fonts and colours does that text
# get, and does re-applying the font to all text (EM_SETCHARFORMAT SCF_ALL, face + charset + size) fix it?
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public static class Box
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
    const int EM_SETCHARFORMAT = 0x0444, SCF_DEFAULT = 0, SCF_ALL = 4, CFM_COLOR = 0x40000000, CFM_FACE = 0x20000000, CFM_CHARSET = 0x08000000, CFM_SIZE = unchecked((int)0x80000000);
    const int WM_CHAR = 0x0102, EM_SETLANGOPTIONS = 0x0400 + 120, EM_GETLANGOPTIONS = 0x0400 + 121;
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, ref CHARFORMAT2W l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    public static int Options(RichTextBox box) { return (int)SendMessage(box.Handle, EM_GETLANGOPTIONS, IntPtr.Zero, IntPtr.Zero); }
    public static void ClearAutoFont(RichTextBox box) { SendMessage(box.Handle, EM_SETLANGOPTIONS, IntPtr.Zero, (IntPtr)(Options(box) & ~2)); }
    public static void Foreground(RichTextBox box, int colorref)
    {
        foreach (var scope in new[] { SCF_ALL, SCF_DEFAULT })
        {
            var f = new CHARFORMAT2W(); f.cbSize = Marshal.SizeOf(typeof(CHARFORMAT2W)); f.dwMask = CFM_COLOR; f.crTextColor = colorref; f.szFaceName = "";
            SendMessage(box.Handle, EM_SETCHARFORMAT, (IntPtr)scope, ref f);
        }
    }
    public static void Refont(RichTextBox box, string face, byte charset, float points)
    {
        var f = new CHARFORMAT2W(); f.cbSize = Marshal.SizeOf(typeof(CHARFORMAT2W)); f.dwMask = CFM_FACE | CFM_CHARSET | CFM_SIZE;
        f.szFaceName = face; f.bCharSet = charset; f.yHeight = (int)Math.Round(points * 20);
        SendMessage(box.Handle, EM_SETCHARFORMAT, (IntPtr)SCF_ALL, ref f);
    }
    public static void Type(RichTextBox box, string text) { foreach (var c in text) SendMessage(box.Handle, WM_CHAR, (IntPtr)c, (IntPtr)1); }
}
'@
$type = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll)).GetType('CorrectEqn.Editor.LatexTextBox', $true)
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
function Runs($box) {
    $runs = @(); $last = $null; $chars = ''
    for ($i = 0; $i -le $box.TextLength; $i++) {
        $key = $null
        if ($i -lt $box.TextLength) { $box.Select($i, 1); $key = "$($box.SelectionFont.Name)/$($box.SelectionColor.Name)" }
        if ($key -ne $last -and $null -ne $last) { $runs += "[$chars] $last"; $chars = '' }
        if ($i -lt $box.TextLength) { $chars += $box.Text[$i] }
        $last = $key
    }
    $runs -join ' | '
}
$initial = "x^{2} + \text{漢字}a`n\alpha かb"
foreach ($spec in @(@('Consolas', 0), @('BIZ UDゴシック', 128), @('Malgun Gothic', 129))) {
    foreach ($refont in $false, $true) {
        $font = New-Object Drawing.Font($spec[0], 11, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Point, [byte]$spec[1])
        $box = [Activator]::CreateInstance($type, $true)
        $box.Font = $font
        $box.Text = $initial
        $box.Select($box.TextLength, 0)
        $defaultOptions = [Box]::Options($box)
        if ($spec[1] -ne 0) { [Box]::ClearAutoFont($box) }
        if ($refont) { [Box]::Refont($box, $font.Name, [byte]$spec[1], 11) }
        $box.BackColor = [Drawing.Color]::FromArgb(0x1E, 0x1E, 0x1E)
        [Box]::Foreground($box, 0xD4D4D4)
        $box.Select($box.TextLength, 0)
        [Box]::Type($box, 'yz')
        $undo = $box.CanUndo
        Note ("{0} charset {1}, options 0x{2:X} -> 0x{3:X}, refont {4}: {5}; canUndo after typing {6}" -f $spec[0], $spec[1], $defaultOptions, [Box]::Options($box), $refont, (Runs $box), $undo)
        $box.Dispose(); $font.Dispose()
    }
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-initial-text.txt')
