# Probe (no Word, no clipboard, no input): how font and colour settings behave in the editor's RichEdit 4.1 text box.
# For each font (and charset 0 / 1), a LatexTextBox from the built add-in gets BackColor, ForeColor and Font as an
# appearance setting would set them, then text is typed (WM_CHAR, including Japanese), inserted (SelectedText, as
# PastePlain does), brace-completed, undone and redone, cleared and retyped. Per character the TOM font name, ForeColor
# and BackColor are read; a hidden off-screen window is captured with PrintWindow to see what an automatic
# background (a cleared highlight) is drawn with.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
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
    int Hidden { get; set; }
    int Engrave { get; set; }
    int Italic { get; set; }
    float Kerning { get; set; }
    int LanguageID { get; set; }
    string Name { get; set; }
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

public class QuietForm : Form
{
    protected override bool ShowWithoutActivation { get { return true; } }
}

public static class Probe
{
    const int WM_CHAR = 0x0102, WM_KEYDOWN = 0x0100, EM_UNDO = 0x00C7, EM_GETOLEINTERFACE = 0x0400 + 60, EM_REDO = 0x0400 + 84;
    const int tomSuspend = -9999995, tomResume = -9999994;
    public const int Auto = -9999997;

    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, out IntPtr l);
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr hdc, int flags);

    public static ITextDocument Doc(RichTextBox box)
    {
        IntPtr p; SendMessage(box.Handle, EM_GETOLEINTERFACE, IntPtr.Zero, out p);
        var o = Marshal.GetObjectForIUnknown(p); Marshal.Release(p);
        return (ITextDocument)o;
    }

    public static void Type(RichTextBox box, string text) { foreach (var c in text) SendMessage(box.Handle, WM_CHAR, (IntPtr)c, (IntPtr)1); Application.DoEvents(); }
    public static void Key(RichTextBox box, Keys key) { SendMessage(box.Handle, WM_KEYDOWN, (IntPtr)(int)key, (IntPtr)1); Application.DoEvents(); }
    public static void Undo(RichTextBox box) { SendMessage(box.Handle, EM_UNDO, IntPtr.Zero, IntPtr.Zero); Application.DoEvents(); }
    public static void Redo(RichTextBox box) { SendMessage(box.Handle, EM_REDO, IntPtr.Zero, IntPtr.Zero); Application.DoEvents(); }

    static string Color(int c) { return c == Auto ? "auto" : "#" + (c & 0xFF).ToString("X2") + ((c >> 8) & 0xFF).ToString("X2") + ((c >> 16) & 0xFF).ToString("X2"); }

    // Runs of characters with the same font name, foreground and background.
    public static string Formats(RichTextBox box)
    {
        var doc = Doc(box); var runs = new List<string>(); string last = null; string chars = "";
        for (int i = 0; i <= box.TextLength; i++)
        {
            string key = null;
            if (i < box.TextLength)
            {
                var f = doc.Range(i, i + 1).Font;
                key = f.Name + " fg " + Color(f.ForeColor) + " bg " + Color(f.BackColor);
            }
            if (key != last && last != null) { runs.Add("[" + chars.Replace("\n", "\\n") + "] " + last); chars = ""; }
            if (i < box.TextLength) chars += box.Text[i];
            last = key;
        }
        var s = doc.Selection.Font;
        runs.Add("insertion " + s.Name + " fg " + Color(s.ForeColor) + " bg " + Color(s.BackColor));
        return string.Join(" | ", runs);
    }

    public static void SetBack(RichTextBox box, int start, int end, int color)
    {
        var doc = Doc(box); doc.Undo(tomSuspend);
        try { doc.Range(start, end).Font.BackColor = color; } finally { doc.Undo(tomResume); }
    }

    // Per character, the most frequent colour in its cell other than the foreground's ink (antialiased ink is
    // skipped by taking the most frequent colour).
    public static string Pixels(RichTextBox box, int[] indexes)
    {
        box.Refresh();
        using (var bitmap = new Bitmap(box.Width, box.Height))
        {
            using (var g = Graphics.FromImage(bitmap))
            {
                var hdc = g.GetHdc();
                try { PrintWindow(box.Handle, hdc, 2); } finally { g.ReleaseHdc(hdc); }
            }
            var parts = new List<string>();
            var lineHeight = box.GetPositionFromCharIndex(0).Y + box.Font.Height;
            foreach (var i in indexes)
            {
                var p = box.GetPositionFromCharIndex(i);
                var q = box.GetPositionFromCharIndex(i + 1);
                var right = q.Y == p.Y && q.X > p.X ? q.X : p.X + box.Font.Height / 2;
                var counts = new Dictionary<int, int>();
                for (int x = p.X; x < right; x++)
                    for (int y = p.Y; y < p.Y + box.Font.Height - 1; y++)
                    {
                        var c = bitmap.GetPixel(x, y).ToArgb() & 0xFFFFFF;
                        int n; counts.TryGetValue(c, out n); counts[c] = n + 1;
                    }
                int best = 0, bestCount = -1;
                foreach (var pair in counts) if (pair.Value > bestCount) { best = pair.Key; bestCount = pair.Value; }
                parts.Add(i + ":#" + best.ToString("X6"));
            }
            var corner = bitmap.GetPixel(box.Width - 6, box.Height - 6);
            parts.Add("empty:#" + (corner.ToArgb() & 0xFFFFFF).ToString("X6"));
            return string.Join(" ", parts);
        }
    }
}
'@

$type = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll)).GetType('CorrectEqn.Editor.LatexTextBox', $true)
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
$back = [Drawing.Color]::FromArgb(0x1E, 0x1E, 0x1E)
$fore = [Drawing.Color]::FromArgb(0xD4, 0xD4, 0xD4)
$yellow = 0x00FFFF

Note "# $(Get-Date -Format s) appearance-mechanics; BackColor #1E1E1E, ForeColor #D4D4D4"
foreach ($name in 'Consolas', 'Cascadia Mono', 'BIZ UDゴシック', 'ＭＳ ゴシック', '源ノ角ゴシック Code JP R', 'NoSuchFont') {
    foreach ($charset in 0, 1, 128) {
        $font = New-Object Drawing.Font($name, 11, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Point, [byte]$charset)
        Note "=== $name, charset $charset -> Font.Name [$($font.Name)] ==="
        $form = New-Object QuietForm
        $form.ShowInTaskbar = $false; $form.StartPosition = 'Manual'; $form.Location = New-Object Drawing.Point(-3000, -3000)
        $form.ClientSize = New-Object Drawing.Size(500, 200); $form.FormBorderStyle = 'None'
        $box = [Activator]::CreateInstance($type, $true)
        $box.Dock = 'Fill'
        # Font first, then the handle, then the colours (font-order.ps1: ForeColor before the handle, or Font after
        # ForeColor, loses the font).
        $box.Font = $font
        $form.Controls.Add($box); $form.Show()
        Note "0a with the handle, before the colours: SelectionFont [$($box.SelectionFont.Name)]"
        $box.BackColor = $back; $box.ForeColor = $fore
        [Probe]::Type($box, 'a漢b(c')
        Note "0b after the colours: SelectionFont [$($box.SelectionFont.Name)]"
        Note "1 typed a漢b(c: $([Probe]::Formats($box))"
        $box.SelectedText = 'x字y'
        Note "2 inserted x字y as PastePlain does: $([Probe]::Formats($box))"
        [Probe]::Type($box, '{')
        Note "3 typed { (completion): [$($box.Text)] $([Probe]::Formats($box))"
        [Probe]::Undo($box); [Probe]::Undo($box); [Probe]::Redo($box); [Probe]::Redo($box)
        Note "4 two undos, two redos: [$($box.Text)] $([Probe]::Formats($box))"
        $box.SelectAll(); [Probe]::Key($box, [Windows.Forms.Keys]::Delete)
        Note "5 select all, Delete: [$($box.Text)] $([Probe]::Formats($box))"
        [Probe]::Type($box, '(q)')
        Note "6 typed (q) into the empty box: $([Probe]::Formats($box))"
        [Probe]::SetBack($box, 0, 1, $yellow); [Probe]::SetBack($box, 2, 3, $yellow)
        Note "7 highlighted ( and ): pixels $([Probe]::Pixels($box, @(0, 1, 2)))"
        [Probe]::SetBack($box, 0, 3, [Probe]::Auto)
        Note "8 cleared to auto: $([Probe]::Formats($box)); pixels $([Probe]::Pixels($box, @(0, 1, 2)))"
        $box.SelectAll()
        Note "9 all selected: pixels $([Probe]::Pixels($box, @(0, 1, 2)))"
        $form.Close(); $form.Dispose(); $font.Dispose()
    }
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-appearance-mechanics.txt')
