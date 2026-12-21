# Probe (no Word, no clipboard): how a character format change in the editor's RichEdit 4.1 text box interacts with
# undo/redo, the format of the next typed character, and the TextChanged / SelectionChanged notifications.
# Three ways to apply a highlight are compared:
#   TomSuspend  - TOM ITextRange.Font.BackColor between ITextDocument.Undo(tomSuspend) and Undo(tomResume)
#   Tom         - the same without suspending undo
#   Selection   - Select(start, 1) + SelectionBackColor (WinForms), with tomSuspend, selection restored afterwards
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'))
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

$type = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll)).GetType('CorrectEqn.Editor.LatexTextBox', $true)
$auto = -9999997
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
function Counts { "TextChanged +$([Probe]::TextChanged), SelectionChanged +$([Probe]::SelectionChanged)" }
function ResetCounts { [Probe]::TextChanged = 0; [Probe]::SelectionChanged = 0 }

foreach ($mode in 'TomSuspend', 'Tom', 'Selection') {
    Note "=== $mode ==="

    # 1. Notifications and undo/redo around a highlight.
    $box = [Probe]::Create($type)
    [Probe]::Type($box, '(a)')
    Note "1a typed '(a)': text [$($box.Text)] caret $($box.SelectionStart) canUndo $([Probe]::CanUndo($box))"
    [Probe]::Undo($box)
    Note "1b one undo: text [$($box.Text)] canRedo $([Probe]::CanRedo($box))"
    [Probe]::Redo($box)
    Note "1c one redo: text [$($box.Text)] canRedo $([Probe]::CanRedo($box))"
    [Probe]::Undo($box)
    Note "1d undo again: text [$($box.Text)] canRedo $([Probe]::CanRedo($box))"
    [Probe]::Redo($box)
    [Probe]::Key($box, [Windows.Forms.Keys]::Home)
    [Probe]::Type($box, 'b')
    Note "1e Home, typed b: text [$($box.Text)]"
    [Probe]::Undo($box)
    Note "1f one undo: text [$($box.Text)] canRedo $([Probe]::CanRedo($box))"
    ResetCounts
    [Probe]::Highlight($box, $mode, 0, [Probe]::Yellow)
    Note "1g highlight char 0 while redo pending: $(Counts); canRedo $([Probe]::CanRedo($box)); backs $([Probe]::Backs($box))"
    [Probe]::Redo($box)
    Note "1h redo after highlight: text [$($box.Text)] backs $([Probe]::Backs($box))"
    [Probe]::Undo($box)
    [Probe]::Highlight($box, $mode, 0, $auto)
    Note "1h' undo, clear highlight: text [$($box.Text)] backs $([Probe]::Backs($box))"
    ResetCounts
    [Probe]::Highlight($box, $mode, 2, [Probe]::Yellow)
    Note "1g2 highlight char 2: $(Counts); text [$($box.Text)] caret $($box.SelectionStart),$($box.SelectionLength)"
    ResetCounts
    [Probe]::Highlight($box, $mode, 0, $auto)
    [Probe]::Highlight($box, $mode, 2, $auto)
    Note "1h2 clear both: $(Counts); backs $([Probe]::Backs($box))"
    [Probe]::Highlight($box, $mode, 0, [Probe]::Yellow)
    [Probe]::Undo($box)
    Note "1i highlight char 0, then one undo: text [$($box.Text)] backs $([Probe]::Backs($box)) canRedo $([Probe]::CanRedo($box))"
    [Probe]::Redo($box)
    Note "1j redo: text [$($box.Text)] backs $([Probe]::Backs($box))"

    # 2. The format of the next typed character.
    $box = [Probe]::Create($type)
    [Probe]::Type($box, '(a)')
    [Probe]::Highlight($box, $mode, 0, [Probe]::Yellow)
    [Probe]::Highlight($box, $mode, 2, [Probe]::Yellow)
    Note "2a '(a)' with both brackets highlighted, caret at end: selection back $([Probe]::SelectionBack($box))"
    [Probe]::Type($box, 'x')
    Note "2b typed x at end (no caret move since the highlight): $([Probe]::Backs($box))"
    [Probe]::Key($box, [Windows.Forms.Keys]::Left)
    [Probe]::Key($box, [Windows.Forms.Keys]::Left)
    Note "2c Left x2 (key) -> caret $($box.SelectionStart): selection back $([Probe]::SelectionBack($box))"
    [Probe]::Type($box, 'y')
    Note "2d typed y after ')': $([Probe]::Backs($box))"
    [Probe]::Key($box, [Windows.Forms.Keys]::Home)
    [Probe]::Key($box, [Windows.Forms.Keys]::Right)
    Note "2e Home, Right (key) -> caret $($box.SelectionStart): selection back $([Probe]::SelectionBack($box))"
    [Probe]::ResetInsertion($box)
    Note "2f after resetting the insertion format: selection back $([Probe]::SelectionBack($box)); canUndo $([Probe]::CanUndo($box))"
    [Probe]::Type($box, 'z')
    Note "2g typed z after '(': $([Probe]::Backs($box))"
    $box.Select(1, 0)
    Note "2h Select(1,0) after '(' -> selection back $([Probe]::SelectionBack($box))"
    [Probe]::ResetInsertion($box)
    [Probe]::Type($box, 'w')
    Note "2i reset, typed w: $([Probe]::Backs($box))"
    $box.Select(0, 1)
    Note "2j selected highlighted '(' : SelectedRtf has \highlight: $($box.SelectedRtf -match '\\highlight[1-9]'); \cb: $($box.SelectedRtf -match '\\cb[1-9]')"
    [Probe]::Type($box, 'Q')
    Note "2k typed Q over the selected '(': $([Probe]::Backs($box))"
    [Probe]::Highlight($box, $mode, 6, [Probe]::Yellow)
    $box.Select(6, 1)
    [Probe]::Highlight($box, $mode, 6, $auto)
    [Probe]::Type($box, 'R')
    Note "2l highlighted ')' selected, highlight cleared, typed R over it: $([Probe]::Backs($box))"

    # 3. Event mask: does removing ENM_CHANGE during the format change keep TextChanged quiet?
    $box = [Probe]::Create($type)
    [Probe]::Type($box, '(a)')
    $mask = [Probe]::Mask($box)
    ResetCounts
    [Probe]::SetMask($box, $mask -band -bnot 1)
    [Probe]::Highlight($box, $mode, 0, [Probe]::Yellow)
    [Probe]::SetMask($box, $mask)
    Note ("3a mask 0x{0:X}, highlight with ENM_CHANGE removed: $(Counts); backs $([Probe]::Backs($box))" -f $mask)
    ResetCounts
    [Probe]::Type($box, 'x')
    Note "3b typing afterwards: $(Counts)"
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-highlight-mechanics.txt')
