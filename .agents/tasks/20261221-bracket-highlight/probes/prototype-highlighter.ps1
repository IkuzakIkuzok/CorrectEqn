param([string]$Dll)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows.Forms;

[ComImport, Guid("8CC497C3-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
public interface ITextFont
{
    ITextFont Duplicate { get; set; }
    int CanChange();
    int IsEqual(ITextFont font);
    void Reset(int value);
    int Style { get; set; }
    int AllCaps { get; set; }
    int Animation { get; set; }
    int BackColor { get; set; }
    int Bold { get; set; }
    int Emboss { get; set; }
    int ForeColor { get; set; }
}

[ComImport, Guid("8CC497C2-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
public interface ITextRange
{
    string Text { get; set; }
    int Char { get; set; }
    ITextRange Duplicate { get; }
    ITextRange FormattedText { get; set; }
    int Start { get; set; }
    int End { get; set; }
    ITextFont Font { get; set; }
}

[ComImport, Guid("8CC497C0-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
public interface ITextDocument
{
    string Name { get; }
    ITextRange Selection { get; }
    int StoryCount { get; }
    object StoryRanges { get; }
    int Saved { get; set; }
    float DefaultTabStop { get; set; }
    void New();
    void Open(ref object v, int f, int cp);
    void Save(ref object v, int f, int cp);
    int Freeze();
    int Unfreeze();
    void BeginEditCollection();
    void EndEditCollection();
    int Undo(int count);
    int Redo(int count);
    ITextRange Range(int start, int end);
}

public static class Probe
{
    const int WM_CHAR = 0x0102, WM_KEYDOWN = 0x0100, EM_UNDO = 0x00C7, EM_CANUNDO = 0x00C6;
    const int EM_GETOLEINTERFACE = 0x0400 + 60, EM_REDO = 0x0400 + 84, EM_CANREDO = 0x0400 + 85;
    const int tomSuspend = -9999995, tomResume = -9999994, tomAutoColor = -9999997;
    public const int Yellow = 0x00FFFF; // COLORREF 0x00BBGGRR

    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, out IntPtr l);

    public static int TextChanged, SelectionChanged;
    public static List<string> Log = new List<string>();

    public static RichTextBox Create(Type type)
    {
        var box = (RichTextBox)Activator.CreateInstance(type, true);
        box.Font = new System.Drawing.Font("Consolas", 11, System.Drawing.FontStyle.Regular, System.Drawing.GraphicsUnit.Point, 0);
        var unused = box.Handle;
        box.TextChanged += (s, e) => TextChanged++;
        box.SelectionChanged += (s, e) => SelectionChanged++;
        return box;
    }

    public static ITextDocument Doc(RichTextBox box)
    {
        IntPtr p; SendMessage(box.Handle, EM_GETOLEINTERFACE, IntPtr.Zero, out p);
        var o = Marshal.GetObjectForIUnknown(p); Marshal.Release(p);
        return (ITextDocument)o;
    }

    public static void Type(RichTextBox box, string text) { foreach (var c in text) SendMessage(box.Handle, WM_CHAR, (IntPtr)c, (IntPtr)1); }
    public static void Key(RichTextBox box, Keys key) { SendMessage(box.Handle, WM_KEYDOWN, (IntPtr)(int)key, (IntPtr)1); }
    public static bool CanUndo(RichTextBox box) { return SendMessage(box.Handle, EM_CANUNDO, IntPtr.Zero, IntPtr.Zero) != IntPtr.Zero; }
    public static bool CanRedo(RichTextBox box) { return SendMessage(box.Handle, EM_CANREDO, IntPtr.Zero, IntPtr.Zero) != IntPtr.Zero; }
    public static void Undo(RichTextBox box) { SendMessage(box.Handle, EM_UNDO, IntPtr.Zero, IntPtr.Zero); }
    public static void Redo(RichTextBox box) { SendMessage(box.Handle, EM_REDO, IntPtr.Zero, IntPtr.Zero); }

    const int EM_GETEVENTMASK = 0x0400 + 59, EM_SETEVENTMASK = 0x0400 + 69;
    public static int Mask(RichTextBox box) { return (int)SendMessage(box.Handle, EM_GETEVENTMASK, IntPtr.Zero, IntPtr.Zero); }
    public static void SetMask(RichTextBox box, int mask) { SendMessage(box.Handle, EM_SETEVENTMASK, IntPtr.Zero, (IntPtr)mask); }

    public static int Back(RichTextBox box, int index) { return Doc(box).Range(index, index + 1).Font.BackColor; }

    public static string Backs(RichTextBox box)
    {
        var doc = Doc(box); var parts = new List<string>();
        for (int i = 0; i < box.TextLength; i++)
        {
            var r = doc.Range(i, i + 1); var b = r.Font.BackColor;
            parts.Add(r.Text + ":" + (b == Yellow ? "Y" : b == tomAutoColor ? "auto" : b.ToString("X")));
        }
        return string.Join(" ", parts);
    }

    public static string SelectionBack(RichTextBox box)
    {
        var b = Doc(box).Selection.Font.BackColor;
        return b == Yellow ? "Y" : b == tomAutoColor ? "auto" : b.ToString("X");
    }

    public static void Highlight(RichTextBox box, string mode, int index, int color)
    {
        var doc = Doc(box);
        if (mode != "Tom") doc.Undo(tomSuspend);
        try
        {
            if (mode == "Selection")
            {
                int s = box.SelectionStart, l = box.SelectionLength;
                box.Select(index, 1);
                box.SelectionBackColor = color == Yellow ? System.Drawing.Color.Yellow : box.BackColor;
                box.Select(s, l);
            }
            else doc.Range(index, index + 1).Font.BackColor = color;
        }
        finally { if (mode != "Tom") doc.Undo(tomResume); }
    }

    // Sets the insertion-point format (collapsed selection) back to the automatic background.
    public static void ResetInsertion(RichTextBox box)
    {
        var doc = Doc(box);
        doc.Undo(tomSuspend);
        try { doc.Selection.Font.BackColor = tomAutoColor; }
        finally { doc.Undo(tomResume); }
    }
}
'@
$type = [Reflection.Assembly]::LoadFrom($Dll).GetType('CorrectEqn.Editor.LatexTextBox', $true)
$refresh = $type.GetMethod('RefreshHighlight', [Reflection.BindingFlags]'NonPublic,Instance')
function Show-Backs($box) {
  $doc = [Probe]::Doc($box); $parts = @()
  for ($i = 0; $i -lt $box.TextLength; $i++) { $r = $doc.Range($i, $i + 1); $t = if ($r.Text -eq "`r") { '¶' } else { $r.Text }; $parts += $(if ($r.Font.BackColor -eq 0x8CE3FF) { "[$t]" } else { $t }) }
  $parts -join ''
}
function New-Box { $b = [Probe]::Create($type); $b }
$b = New-Box; [Probe]::Type($b, '\frac{a}{b}'); $b.Select(8, 0);
[Probe]::TextChanged = 0; [Probe]::SelectionChanged = 0
[void]$refresh.Invoke($b, @())
"P1 caret 8: $(Show-Backs $b) TextChanged +$([Probe]::TextChanged) SelectionChanged +$([Probe]::SelectionChanged) canUndo $([Probe]::CanUndo($b))"
[Probe]::Type($b, 'x'); "P2 typed x at 8 without refresh: $(Show-Backs $b)"
$b.Select(0,0); [void]$refresh.Invoke($b, @()); "P3 caret 0 refresh clears: $(Show-Backs $b)"
$b = New-Box; $b.Text = "{a`n}"; $b.Select(0,0); [void]$refresh.Invoke($b, @()); "P4 multiline '{a\n}' caret 0: $(Show-Backs $b) len $($b.TextLength)"
$b = New-Box; $b.Text = "x`n\left(a`n\right)"; $b.Select(2,0); [void]$refresh.Invoke($b, @()); "P5 'x\n\left(a\n\right)' caret 2: $(Show-Backs $b)"
$b = New-Box; [Probe]::Type($b, '(a)'); $b.Select(1, 1); [void]$refresh.Invoke($b, @()); "P6 selection 1,1: $(Show-Backs $b)"
$b = New-Box; [Probe]::Type($b, '(a)'); [Probe]::Key($b, [Windows.Forms.Keys]::Home); [Probe]::Type($b, 'b'); [Probe]::Undo($b)
$b.Select(4,0); [void]$refresh.Invoke($b, @()); "P7 redo pending, refresh: $(Show-Backs $b) canRedo $([Probe]::CanRedo($b))"
[Probe]::Redo($b); "P8 redo: [$($b.Text)] $(Show-Backs $b)"
$b = New-Box; [Probe]::Type($b, '(a)'); $b.Select(1,0); [void]$refresh.Invoke($b, @()); [Probe]::Type($b, 'z'); "P9 caret after '(' refreshed, typed z: $(Show-Backs $b)"
