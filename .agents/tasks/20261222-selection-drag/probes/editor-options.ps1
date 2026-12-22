# Probe (no Word; normal Release build): the full EM_GETOPTIONS value of the editor's LatexTextBox (default and dark
# appearance) at creation and after RecreateHandle, and the value after clearing ECO_AUTOWORDSELECTION with
# EM_SETOPTIONS / ECOOP_AND, so that a fix can be checked to change only that bit. Also whether a double click
# (WM_LBUTTONDBLCLK) on a hidden box selects a word, with and without the option.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'),
    [string]$ResultFile = 'result-editor-options.txt')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Runtime.InteropServices; using System.Windows.Forms;
public static class OptE
{
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    public static int Get(RichTextBox b) { return (int)SendMessage(b.Handle, 0x0400 + 78, IntPtr.Zero, IntPtr.Zero); }
    public static void ClearAuto(RichTextBox b) { SendMessage(b.Handle, 0x0400 + 77, (IntPtr)3, (IntPtr)(~1)); }
    public static string DoubleClick(RichTextBox b, int index)
    {
        var p = b.GetPositionFromCharIndex(index);
        var l = (IntPtr)(((p.Y + b.Font.Height / 2) << 16) | ((p.X + 1) & 0xFFFF));
        SendMessage(b.Handle, 0x0201, (IntPtr)1, l); SendMessage(b.Handle, 0x0202, IntPtr.Zero, l);
        SendMessage(b.Handle, 0x0203, (IntPtr)1, l); SendMessage(b.Handle, 0x0202, IntPtr.Zero, l);
        Application.DoEvents();
        return "(" + b.SelectionStart + "," + b.SelectionLength + ")";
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
foreach ($case in @(@('default', $null), @('dark', '{"fontFamily":"BIZ UDGothic","background":"#1E1E1E","foreground":"#D4D4D4"}'))) {
    $settings = if ($case[1]) { [CorrectEqn.Core.Editor.EditorAppearanceSettings]::Parse($case[1]) } else { [CorrectEqn.Core.Editor.EditorAppearanceSettings]::Empty }
    $appearance = $appearanceType.GetMethod('From', $flags).Invoke($null, @($settings))
    $box = $boxType.GetConstructor($flags, $null, @($appearanceType), $null).Invoke(@($appearance))
    $box.Size = New-Object Drawing.Size(600, 200)
    $null = $box.Handle
    $created = [OptE]::Get($box)
    $box.Text = 'alpha beta gamma'
    $dbl1 = [OptE]::DoubleClick($box, 7)
    [OptE]::ClearAuto($box); $cleared = [OptE]::Get($box)
    $box.Select(0, 0); $dbl2 = [OptE]::DoubleClick($box, 7)
    $boxType.GetMethod('RecreateHandle', $flags).Invoke($box, $null)
    $recreated = [OptE]::Get($box)
    Note ("{0}: created 0x{1:X}, cleared 0x{2:X}, after RecreateHandle 0x{3:X}; double click in 'beta' with option on {4}, off {5}" -f $case[0], $created, $cleared, $recreated, $dbl1, $dbl2)
    $box.Dispose()
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
