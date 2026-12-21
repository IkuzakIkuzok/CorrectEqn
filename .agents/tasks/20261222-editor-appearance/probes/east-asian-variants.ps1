# Probe: other charsets and language options for Korean and Chinese fonts (after east-asian-fonts.ps1).
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public static class Fonts
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public class LOGFONT
    {
        public int lfHeight, lfWidth, lfEscapement, lfOrientation, lfWeight;
        public byte lfItalic, lfUnderline, lfStrikeOut, lfCharSet, lfOutPrecision, lfClipPrecision, lfQuality, lfPitchAndFamily;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string lfFaceName;
    }
    delegate int EnumProc(IntPtr logFont, IntPtr metric, int type, IntPtr data);
    [DllImport("gdi32.dll", CharSet = CharSet.Unicode)] static extern int EnumFontFamiliesEx(IntPtr hdc, LOGFONT logFont, EnumProc proc, IntPtr data, int flags);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
    const int WM_CHAR = 0x0102, EM_SETLANGOPTIONS = 0x0400 + 120, EM_GETLANGOPTIONS = 0x0400 + 121;
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);

    public static int[] Charsets(string face)
    {
        var result = new List<int>();
        var dc = GetDC(IntPtr.Zero);
        try
        {
            var query = new LOGFONT { lfCharSet = 1, lfFaceName = face };
            EnumProc proc = (lf, tm, type, data) =>
            {
                var found = (LOGFONT)Marshal.PtrToStructure(lf, typeof(LOGFONT));
                if (!result.Contains(found.lfCharSet)) result.Add(found.lfCharSet);
                return 1;
            };
            EnumFontFamiliesEx(dc, query, proc, IntPtr.Zero, 0);
            GC.KeepAlive(proc);
        }
        finally { ReleaseDC(IntPtr.Zero, dc); }
        return result.ToArray();
    }
    public static int Get(RichTextBox box) { return (int)SendMessage(box.Handle, EM_GETLANGOPTIONS, IntPtr.Zero, IntPtr.Zero); }
    public static void Set(RichTextBox box, int options) { SendMessage(box.Handle, EM_SETLANGOPTIONS, IntPtr.Zero, (IntPtr)options); }
    public static void Type(RichTextBox box, string text) { foreach (var c in text) SendMessage(box.Handle, WM_CHAR, (IntPtr)c, (IntPtr)1); }
}
'@
$type = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll)).GetType('CorrectEqn.Editor.LatexTextBox', $true)
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
function Runs($box) {
    $runs = @(); $last = $null; $chars = ''
    for ($i = 0; $i -le $box.TextLength; $i++) {
        $name = $null
        if ($i -lt $box.TextLength) { $box.Select($i, 1); $name = $box.SelectionFont.Name }
        if ($name -ne $last -and $null -ne $last) { $runs += "[$chars] $last"; $chars = '' }
        if ($i -lt $box.TextLength) { $chars += $box.Text[$i] }
        $last = $name
    }
    $runs -join ' | '
}
$cases = @(
    @('Malgun Gothic', 129, 0x80), @('Malgun Gothic', 129, 0x2), @('Malgun Gothic', 129, 0x82), @('Malgun Gothic', 128, 0x80), @('Malgun Gothic', 0, 0x80), @('Malgun Gothic', 0, 0x2),
    @('Microsoft YaHei', 134, 0x2), @('Microsoft YaHei', 128, 0x80), @('Microsoft YaHei', 0, 0x2),
    @('BIZ UDゴシック', 128, 0x2), @('Consolas', 0, 0x2))
foreach ($case in $cases) {
    $font = New-Object Drawing.Font($case[0], 11, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Point, [byte]$case[1])
    $box = [Activator]::CreateInstance($type, $true)
    $box.Font = $font
    $null = $box.Handle
    [Fonts]::Set($box, ([Fonts]::Get($box)) -band -bnot $case[2])
    [Fonts]::Type($box, 'ab漢かc한d中e')
    $box.SelectedText = 'f字g'
    Note ("{0}: charset {1}, cleared 0x{2:X}: {3}" -f $case[0], $case[1], $case[2], (Runs $box))
    $box.Dispose(); $font.Dispose()
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-east-asian-variants.txt')
