param([string]$Dll, [string]$CoreDll)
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
[void][Reflection.Assembly]::LoadFrom($CoreDll)
$asm = [Reflection.Assembly]::LoadFrom($Dll)
$type = $asm.GetType('CorrectEqn.Editor.LatexTextBox', $true)
$hl = $asm.GetType('CorrectEqn.Editor.BracketHighlighter', $true)
$sync = $hl.GetField('SyncReset', [Reflection.BindingFlags]'NonPublic,Static')
$refresh = $type.GetMethod('RefreshHighlight', [Reflection.BindingFlags]'NonPublic,Instance')
$find = [CorrectEqn.Core.Editor.BracketMatch].GetMethod('Find')
function Backs($box) { $doc = [Probe]::Doc($box); $p = @(); for ($i = 0; $i -lt $box.TextLength; $i++) { $r = $doc.Range($i, $i + 1); $p += $(if ($r.Font.BackColor -eq 0x8CE3FF) { "[$($r.Text)]" } else { $r.Text }) }; $p -join '' }
function Pump { 1..3 | % { [Windows.Forms.Application]::DoEvents() } }

"== (1) typing right after a caret move, before the posted refresh runs"
foreach ($s in $false, $true) {
  $sync.SetValue($null, $s)
  $b = [Probe]::Create($type); [Probe]::Type($b, '(a)'); Pump
  $before = Backs $b
  [Probe]::Key($b, [Windows.Forms.Keys]::Home); [Probe]::Key($b, [Windows.Forms.Keys]::Right); [Probe]::Type($b, 'y')
  $noPump = Backs $b
  $b2 = [Probe]::Create($type); [Probe]::Type($b2, '(a)'); Pump; $b2.Select(1, 0); [Probe]::Type($b2, 'z')
  $b3 = [Probe]::Create($type); [Probe]::Type($b3, '(a)'); Pump; $b3.Select(0, 1); [Probe]::Type($b3, 'w')
  $b4 = [Probe]::Create($type); [Probe]::Type($b4, '(a)'); Pump; [Probe]::Undo($b4); [Probe]::Redo($b4); [Probe]::Type($b4, 'v')
  "SyncReset=$s : after pump $before ; Home, Right, y without pump: $noPump ; Select(1,0), z without pump: $(Backs $b2) ; Select(0,1), w without pump: $(Backs $b3) ; undo, redo, v without pump: $(Backs $b4)"
  Pump; "   after pump: $(Backs $b)"
}
$sync.SetValue($null, $true)

"== (3) cost"
$unit = '\frac{a_{i}}{\left(b+c\right)^{2}} + '
foreach ($n in 25, 125, 500, 2500) {
  $text = ($unit * $n) + 'x'
  $b = [Probe]::Create($type); $b.Text = $text; Pump
  $caret = $unit.Length * [int]($n / 2) + 5
  $b.Select($caret, 0); Pump
  $sw = [Diagnostics.Stopwatch]::StartNew(); for ($i = 0; $i -lt 20; $i++) { [void]$find.Invoke($null, @($text, $caret)) }; $f = $sw.Elapsed.TotalMilliseconds / 20
  $sw = [Diagnostics.Stopwatch]::StartNew(); for ($i = 0; $i -lt 20; $i++) { [void]$refresh.Invoke($b, @()) }; $r = $sw.Elapsed.TotalMilliseconds / 20
  $sw = [Diagnostics.Stopwatch]::StartNew(); for ($i = 0; $i -lt 20; $i++) { [Probe]::Type($b, 'q'); Pump }; $t = $sw.Elapsed.TotalMilliseconds / 20
  $plain = New-Object Windows.Forms.RichTextBox; $null = $plain.Handle; $plain.Text = $text; $plain.Select($caret, 0)
  $sw = [Diagnostics.Stopwatch]::StartNew(); for ($i = 0; $i -lt 20; $i++) { [void][Probe]::Type($plain, 'q'); Pump }; $tp = $sw.Elapsed.TotalMilliseconds / 20
  "{0,6} chars: Find {1,7:F2} ms, refresh {2,7:F2} ms, keystroke+pump {3,7:F2} ms (plain RichTextBox {4,6:F2} ms)" -f $text.Length, $f, $r, $t, $tp
}
