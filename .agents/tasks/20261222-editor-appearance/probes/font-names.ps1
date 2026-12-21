# Probe: which spellings of a font name GDI+ (FontFamily) and GDI (EnumFontFamiliesEx) accept, and what they report.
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
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
foreach ($name in 'Consolas', 'consolas', ' Consolas ', 'MS Gothic', 'ＭＳ ゴシック', 'Yu Gothic', '游ゴシック', 'BIZ UDGothic', 'BIZ UDゴシック', 'Malgun Gothic', 'Microsoft YaHei', 'Cascadia Code PL', 'Segoe UI Symbol', 'Marlett', 'NoSuchFont', '') {
    $family = try { $f = New-Object Drawing.FontFamily($name); "FontFamily ok [$($f.Name)] regular $($f.IsStyleAvailable([Drawing.FontStyle]::Regular))" } catch { "FontFamily throws $($_.Exception.InnerException.GetType().Name)" }
    $charsets = [Fonts]::Charsets($name) -join ','
    Note "[$name]: $family; GDI charsets [$charsets]"
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-font-names.txt')
