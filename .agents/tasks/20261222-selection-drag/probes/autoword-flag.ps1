# Probe (no Word): ECO_AUTOWORDSELECTION (EM_GETOPTIONS) of a WinForms RichTextBox and of a bare RICHEDIT50W subclass
# across handle creation, repeated AutoWordSelection assignments and handle recreation, to see whether WinForms sets
# the option with ECOOP_XOR (toggling it) rather than clearing it.
param([string]$ResultFile = 'result-autoword-flag.txt')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Windows.Forms;
public sealed class Bare50b : RichTextBox
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr LoadLibrary(string name);
    static Bare50b() { LoadLibrary("msftedit.dll"); }
    protected override CreateParams CreateParams { get { var p = base.CreateParams; p.ClassName = "RICHEDIT50W"; return p; } }
    public void Recreate() { RecreateHandle(); }
}
public sealed class Re20 : RichTextBox { public void Recreate() { RecreateHandle(); } }
public static class Opt
{
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    public static int Auto(RichTextBox b) { return (int)SendMessage(b.Handle, 0x0400 + 78, IntPtr.Zero, IntPtr.Zero) & 1; }
    // Plain RichEdit class without WinForms, for RichEdit's own default.
    public static int Raw(string cls)
    {
        var h = CreateWindowEx(0, cls, "", 0, 0, 0, 10, 10, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
        var v = (int)SendMessage(h, 0x0400 + 78, IntPtr.Zero, IntPtr.Zero) & 1; DestroyWindow(h); return v;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateWindowEx(int ex, string cls, string name, int style, int x, int y, int w, int h, IntPtr parent, IntPtr menu, IntPtr inst, IntPtr param);
    [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr LoadLibrary(string name);
}
'@
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
$null = [Opt]::LoadLibrary('msftedit.dll'); $null = [Opt]::LoadLibrary('riched20.dll')
Note "raw RichEdit20W (no WinForms): $([Opt]::Raw('RichEdit20W')); raw RICHEDIT50W: $([Opt]::Raw('RICHEDIT50W'))"
foreach ($box in [Re20]::new(), [Bare50b]::new()) {
    $null = $box.Handle
    $line = "$($box.GetType().Name): created $([Opt]::Auto($box))"
    $box.AutoWordSelection = $false; $line += ", =false $([Opt]::Auto($box))"
    $box.AutoWordSelection = $false; $line += ", =false again $([Opt]::Auto($box))"
    $box.AutoWordSelection = $true; $line += ", =true $([Opt]::Auto($box))"
    $box.AutoWordSelection = $true; $line += ", =true again $([Opt]::Auto($box))"
    $box.AutoWordSelection = $false; $line += ", =false $([Opt]::Auto($box))"
    $box.Recreate(); $line += ", recreated (property $($box.AutoWordSelection)) $([Opt]::Auto($box))"
    Note $line
    $box.Dispose()
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
