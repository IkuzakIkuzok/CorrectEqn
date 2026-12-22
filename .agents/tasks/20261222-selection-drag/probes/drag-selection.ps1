# Probe (no Word; normal Release build): mouse drag selection in three text boxes, hidden: the WinForms RichTextBox
# (RichEdit 2.0), a bare RichTextBox subclass on RICHEDIT50W (msftedit.dll, as the editor uses), and the editor's
# LatexTextBox. For each: ECO_AUTOWORDSELECTION as read by EM_GETOPTIONS, before and after setting AutoWordSelection,
# and the selection after synthetic WM_LBUTTONDOWN / WM_MOUSEMOVE / WM_LBUTTONUP between character positions, with
# a message pump after each move.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'),
    [string]$ResultFile = 'result-drag-selection.txt')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public sealed class Bare50 : RichTextBox
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr LoadLibrary(string name);
    static Bare50() { LoadLibrary("msftedit.dll"); }
    protected override CreateParams CreateParams { get { var p = base.CreateParams; p.ClassName = "RICHEDIT50W"; return p; } }
}

public static class Drag
{
    const int WM_MOUSEMOVE = 0x0200, WM_LBUTTONDOWN = 0x0201, WM_LBUTTONUP = 0x0202, MK_LBUTTON = 1;
    const int EM_GETOPTIONS = 0x0400 + 78;
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    static IntPtr Point(Point p) { return (IntPtr)((p.Y << 16) | (p.X & 0xFFFF)); }
    public static int Options(RichTextBox box) { return (int)SendMessage(box.Handle, EM_GETOPTIONS, IntPtr.Zero, IntPtr.Zero); }

    // A point inside the character at index (left part), vertically centred on its line.
    static Point At(RichTextBox box, int index, int dx)
    {
        var p = box.GetPositionFromCharIndex(index);
        return new Point(p.X + dx, p.Y + box.Font.Height / 2);
    }

    public static string Run(RichTextBox box, int from, int[] path)
    {
        var start = At(box, from, 1);
        SendMessage(box.Handle, WM_LBUTTONDOWN, (IntPtr)MK_LBUTTON, Point(start));
        Application.DoEvents();
        var trace = "";
        foreach (var to in path)
        {
            SendMessage(box.Handle, WM_MOUSEMOVE, (IntPtr)MK_LBUTTON, Point(At(box, to, 1)));
            Application.DoEvents();
            trace += " ->" + to + ":(" + box.SelectionStart + "," + box.SelectionLength + ")";
        }
        SendMessage(box.Handle, WM_LBUTTONUP, IntPtr.Zero, Point(At(box, path[path.Length - 1], 1)));
        Application.DoEvents();
        return trace + " final (" + box.SelectionStart + "," + box.SelectionLength + ")";
    }
}
'@
$assembly = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll))
$null = [Reflection.Assembly]::LoadFrom((Join-Path (Split-Path (Resolve-Path $Dll)) 'CorrectEqn.Core.dll'))
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$appearanceType = $assembly.GetType('CorrectEqn.Editor.EditorAppearance', $true)
$boxType = $assembly.GetType('CorrectEqn.Editor.LatexTextBox', $true)
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
function New-Variant([string]$name) {
    switch ($name) {
        'riched20' { $b = New-Object Windows.Forms.RichTextBox }
        'bare50' { $b = New-Object Bare50 }
        'latex' {
            $appearance = $appearanceType.GetMethod('From', $flags).Invoke($null, @([CorrectEqn.Core.Editor.EditorAppearanceSettings]::Empty))
            $b = $boxType.GetConstructor($flags, $null, @($appearanceType), $null).Invoke(@($appearance))
        }
    }
    if ($name -ne 'latex') { $b.Font = New-Object Drawing.Font('Consolas', 11) }
    $b.Size = New-Object Drawing.Size(600, 200)
    $null = $b.Handle
    return $b
}
$text = 'alpha beta gamma delta'
#        0123456789012345678901
foreach ($name in 'riched20', 'bare50', 'latex') {
    $box = New-Variant $name
    $o1 = [Drag]::Options($box) -band 1
    $box.AutoWordSelection = $false; $o2 = [Drag]::Options($box) -band 1
    Note "$name : AutoWordSelection property $($box.AutoWordSelection); ECO_AUTOWORDSELECTION at creation $o1, after =false $o2"
    foreach ($toggle in 'as created', 'true then false') {
        if ($toggle -eq 'true then false') { $box.AutoWordSelection = $true; $box.AutoWordSelection = $false; Note "  after true then false: ECO_AUTOWORDSELECTION $([Drag]::Options($box) -band 1)" }
        foreach ($drag in @(@(2, @(4, 7, 8)), @(2, @(4, 7, 8, 13)), @(8, @(7, 6, 3)), @(13, @(12, 9, 8, 7)))) {
            $box.Text = $text; $box.Select(0, 0); [Windows.Forms.Application]::DoEvents()
            Note ("  [{0}] drag from {1}:{2}" -f $toggle, $drag[0], [Drag]::Run($box, $drag[0], [int[]]$drag[1]))
        }
    }
    $box.Dispose()
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
