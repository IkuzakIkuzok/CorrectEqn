# Probe (no Word, no clipboard; normal build): how TOM ITextRange.Font.ForeColor in the editor's RichEdit 4.1 text box
# (LatexTextBox, created with an EditorAppearance) interacts with undo/redo, the configured foreground, the format of
# the next typed character, the bracket background, the TextChanged notification, and how long recolouring takes.
# Changes are made between ITextDocument.Undo(tomSuspend) and Undo(tomResume), as BracketHighlighter does.
# Two appearances: none (Windows colours) and editor.json {"foreground":"#D4D4D4","background":"#1E1E1E"}.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'),
    [string]$ResultFile = 'result-forecolor-mechanics.txt', [switch]$Quick)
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
    const int EM_GETEVENTMASK = 0x0400 + 59, EM_SETEVENTMASK = 0x0400 + 69;
    public const int tomSuspend = -9999995, tomResume = -9999994, tomAutoColor = -9999997;
    public const int Blue = 0xFF0000, Green = 0x008000, Yellow = 0x8CE3FF; // COLORREF 0x00BBGGRR

    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, out IntPtr l);

    public static int TextChanged, SelectionChanged;

    public static void Watch(RichTextBox box)
    {
        var unused = box.Handle;
        box.TextChanged += (s, e) => TextChanged++;
        box.SelectionChanged += (s, e) => SelectionChanged++;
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
    public static int Mask(RichTextBox box) { return (int)SendMessage(box.Handle, EM_GETEVENTMASK, IntPtr.Zero, IntPtr.Zero); }
    public static void SetMask(RichTextBox box, int mask) { SendMessage(box.Handle, EM_SETEVENTMASK, IntPtr.Zero, (IntPtr)mask); }

    static string Name(int c) { return c == tomAutoColor ? "auto" : c == Blue ? "B" : c == Green ? "G" : c == Yellow ? "Y" : c.ToString("X6"); }

    public static string Fores(RichTextBox box)
    {
        var doc = Doc(box); var parts = new List<string>();
        for (int i = 0; i < box.TextLength; i++) { var r = doc.Range(i, i + 1); parts.Add(r.Text + ":" + Name(r.Font.ForeColor) + "/" + Name(r.Font.BackColor)); }
        return string.Join(" ", parts);
    }

    public static string SelectionFore(RichTextBox box) { return Name(Doc(box).Selection.Font.ForeColor); }

    public static void Suspended(RichTextBox box, Action<ITextDocument> change)
    {
        var doc = Doc(box);
        doc.Undo(tomSuspend);
        try { change(doc); } finally { doc.Undo(tomResume); }
    }

    public static void Fore(RichTextBox box, int start, int end, int color) { Suspended(box, d => d.Range(start, end).Font.ForeColor = color); }
    public static void Back(RichTextBox box, int start, int end, int color) { Suspended(box, d => d.Range(start, end).Font.BackColor = color); }
    public static void ResetInsertion(RichTextBox box, int color) { Suspended(box, d => d.Selection.Font.ForeColor = color); }

    // Recolours the whole text: everything to the default, then every token range, as a highlighter would.
    public static double Recolor(RichTextBox box, int defaultColor, int[] starts, int[] lengths, int color, bool mask)
    {
        var watch = System.Diagnostics.Stopwatch.StartNew();
        var old = Mask(box);
        if (mask) SetMask(box, old & ~1);
        try
        {
            Suspended(box, d =>
            {
                d.Range(0, box.TextLength).Font.ForeColor = defaultColor;
                for (int i = 0; i < starts.Length; i++) d.Range(starts[i], starts[i] + lengths[i]).Font.ForeColor = color;
            });
        }
        finally { if (mask) SetMask(box, old); }
        return watch.Elapsed.TotalMilliseconds;
    }

    // Variants for the cost: suspend or not, freeze or not, reset the whole text or only the earlier token ranges.
    public static double RecolorVariant(RichTextBox box, int defaultColor, int[] starts, int[] lengths, int color, string variant)
    {
        var watch = System.Diagnostics.Stopwatch.StartNew();
        var old = Mask(box);
        SetMask(box, old & ~1);
        var doc = Doc(box);
        bool suspend = variant.Contains("suspend"), freeze = variant.Contains("freeze"), whole = variant.Contains("whole"), release = variant.Contains("release");
        Action<int, int, int> set = (start, end, c) =>
        {
            var range = doc.Range(start, end);
            var font = range.Font;
            font.ForeColor = c;
            if (release) { Marshal.ReleaseComObject(font); Marshal.ReleaseComObject(range); }
        };
        try
        {
            if (suspend) doc.Undo(tomSuspend);
            if (freeze) doc.Freeze();
            try
            {
                if (whole) set(0, box.TextLength, defaultColor);
                else for (int i = 0; i < starts.Length; i++) set(starts[i], starts[i] + lengths[i], defaultColor);
                for (int i = 0; i < starts.Length; i++) set(starts[i], starts[i] + lengths[i], color);
            }
            finally
            {
                if (freeze) doc.Unfreeze();
                if (suspend) doc.Undo(tomResume);
            }
        }
        finally { SetMask(box, old); if (release) Marshal.ReleaseComObject(doc); }
        return watch.Elapsed.TotalMilliseconds;
    }

    public static int PixelAt(RichTextBox box, int index)
    {
        // The darkest-or-brightest pixel colour inside the character cell, to tell the drawn text colour.
        var point = box.GetPositionFromCharIndex(index);
        var next = box.GetPositionFromCharIndex(index + 1);
        using (var bitmap = new System.Drawing.Bitmap(box.Width, box.Height))
        {
            box.DrawToBitmap(bitmap, new System.Drawing.Rectangle(0, 0, box.Width, box.Height));
            var background = bitmap.GetPixel(box.Width - 5, box.Height - 5).ToArgb();
            int best = background; int bestDistance = 0;
            for (int x = point.X; x < Math.Max(next.X, point.X + 4); x++)
                for (int y = point.Y; y < point.Y + box.Font.Height; y++)
                {
                    if (x < 0 || y < 0 || x >= bitmap.Width || y >= bitmap.Height) continue;
                    var c = bitmap.GetPixel(x, y).ToArgb();
                    int d = Math.Abs(((c >> 16) & 255) - ((background >> 16) & 255)) + Math.Abs(((c >> 8) & 255) - ((background >> 8) & 255)) + Math.Abs((c & 255) - (background & 255));
                    if (d > bestDistance) { bestDistance = d; best = c; }
                }
            return best & 0xFFFFFF;
        }
    }
}
'@

$assembly = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll))
$null = [Reflection.Assembly]::LoadFrom((Join-Path (Split-Path (Resolve-Path $Dll)) 'CorrectEqn.Core.dll'))
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$appearanceType = $assembly.GetType('CorrectEqn.Editor.EditorAppearance', $true)
$boxType = $assembly.GetType('CorrectEqn.Editor.LatexTextBox', $true)
function New-Box([string]$json) {
    $settings = if ($json) { [CorrectEqn.Core.Editor.EditorAppearanceSettings]::Parse($json) } else { [CorrectEqn.Core.Editor.EditorAppearanceSettings]::Empty }
    $appearance = $appearanceType.GetMethod('From', $flags).Invoke($null, @($settings))
    $box = $boxType.GetConstructor($flags, $null, @($appearanceType), $null).Invoke(@($appearance))
    $box.Width = 400; $box.Height = 120
    [Probe]::Watch($box)
    return $box
}
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
function Counts { "TextChanged +$([Probe]::TextChanged), SelectionChanged +$([Probe]::SelectionChanged)" }
function ResetCounts { [Probe]::TextChanged = 0; [Probe]::SelectionChanged = 0 }
$auto = [Probe]::tomAutoColor
$blue = [Probe]::Blue

foreach ($case in @(@('windows', ''), @('dark', '{"foreground":"#D4D4D4","background":"#1E1E1E"}'))) {
    $label, $json = $case
    Note "=== appearance $label ==="
    # The default colour a highlighter restores: tomAutoColor without a foreground, the foreground as COLORREF with one.
    $default = if ($json) { 0xD4D4D4 } else { $auto }

    # 1. Colours of typed text, and what tomAutoColor and an explicit colour give.
    $box = New-Box $json
    [Probe]::Type($box, '\a x')
    Note "1a typed '\a x': $([Probe]::Fores($box)); drawn colour of 'x' $('{0:X6}' -f [Probe]::PixelAt($box, 3))"
    [Probe]::Fore($box, 0, 2, $blue)
    Note "1b '\a' set blue: $([Probe]::Fores($box)); drawn '\' $('{0:X6}' -f [Probe]::PixelAt($box, 0))"
    [Probe]::Fore($box, 0, 2, $auto)
    Note "1c '\a' set tomAutoColor: $([Probe]::Fores($box)); drawn 'a' $('{0:X6}' -f [Probe]::PixelAt($box, 1))"
    [Probe]::Fore($box, 0, 2, $default)
    Note "1d '\a' set the default ($('{0:X}' -f $default)): $([Probe]::Fores($box)); drawn 'a' $('{0:X6}' -f [Probe]::PixelAt($box, 1))"

    # 2. Undo / redo and the colour.
    $box = New-Box $json
    [Probe]::Type($box, '\a')
    [Probe]::Undo($box)
    Note "2a typed '\a', one undo: text [$($box.Text)] canRedo $([Probe]::CanRedo($box))"
    ResetCounts
    [Probe]::Fore($box, 0, $box.TextLength, $blue)
    Note "2b colour set while redo pending: $(Counts); canRedo $([Probe]::CanRedo($box))"
    [Probe]::Redo($box)
    Note "2c redo: text [$($box.Text)] $([Probe]::Fores($box))"
    [Probe]::Fore($box, 0, 2, $blue)
    [Probe]::Type($box, 'b')
    [Probe]::Undo($box)
    [Probe]::Fore($box, 0, $box.TextLength, $default)
    [Probe]::Redo($box)
    Note "2d coloured '\a', typed b (inherits?), undo, reset all, redo: $([Probe]::Fores($box))"

    # 3. Format of the next typed character.
    $box = New-Box $json
    [Probe]::Type($box, '\a')
    [Probe]::Fore($box, 0, 2, $blue)
    Note "3a '\a' blue, caret at end without a move: selection fore $([Probe]::SelectionFore($box))"
    [Probe]::Type($box, 'x')
    Note "3b typed x: $([Probe]::Fores($box))"
    [Probe]::Key($box, [Windows.Forms.Keys]::Left)
    Note "3c Left (key): selection fore $([Probe]::SelectionFore($box))"
    [Probe]::Type($box, 'y')
    Note "3d typed y: $([Probe]::Fores($box))"
    [Probe]::Key($box, [Windows.Forms.Keys]::Left)
    [Probe]::ResetInsertion($box, $default)
    Note "3e Left, insertion format set to the default: selection fore $([Probe]::SelectionFore($box)); canUndo $([Probe]::CanUndo($box))"
    [Probe]::Type($box, 'z')
    Note "3f typed z: $([Probe]::Fores($box))"

    # 4. Foreground and background together.
    $box = New-Box $json
    [Probe]::Type($box, '\a{b}')
    [Probe]::Back($box, 2, 3, [Probe]::Yellow)
    [Probe]::Fore($box, 0, $box.TextLength, $default)
    [Probe]::Fore($box, 0, 2, $blue)
    Note "4a '{' background yellow, then all reset to the default and '\a' blue: $([Probe]::Fores($box))"

    # 5. TextChanged with ENM_CHANGE masked during recolouring.
    $box = New-Box $json
    [Probe]::Type($box, '\a')
    ResetCounts
    $null = [Probe]::Recolor($box, $default, @(0), @(2), $blue, $true)
    Note "5a recolour with ENM_CHANGE masked: $(Counts)"
    ResetCounts
    $null = [Probe]::Recolor($box, $default, @(0), @(2), $blue, $false)
    Note "5b recolour unmasked: $(Counts)"

    # 6. Cost of a full recolour: n lines of '\frac{a_1}{b^2} & x % c', four tokens per segment.
    foreach ($lines in 10, 100, 400) {
        if ($Quick -and $lines -ne 100) { continue }
        $box = New-Box $json
        $line = '\frac{a_1}{b^2} & x % c'
        $box.Text = (@(1..$lines | ForEach-Object { $line }) -join "`n")
        $starts = New-Object System.Collections.Generic.List[int]; $lengths = New-Object System.Collections.Generic.List[int]
        for ($i = 0; $i -lt $lines; $i++) {
            $base = $i * ($line.Length + 1)
            foreach ($token in @(@(0, 5), @(7, 1), @(12, 1), @(16, 1), @(20, 3))) { $starts.Add($base + $token[0]); $lengths.Add($token[1]) }
        }
        $times = foreach ($n in 1..5) { [Probe]::Recolor($box, $default, $starts.ToArray(), $lengths.ToArray(), $blue, $true) }
        Note ("6 {0} chars, {1} tokens: recolour ms {2}" -f $box.TextLength, $starts.Count, (($times | ForEach-Object { '{0:N1}' -f $_ }) -join ', '))
        if ($lines -eq 10) { continue }
        # 7. Variants, each on a fresh text box, ten recolourings in a row; then one typed character and one more.
        foreach ($variant in 'suspend whole', 'suspend whole release', 'suspend tokens release', 'suspend freeze whole release', 'whole') {
            $box = New-Box $json
            $box.Text = (@(1..$lines | ForEach-Object { $line }) -join "`n")
            $times = foreach ($n in 1..10) { [Probe]::RecolorVariant($box, $default, $starts.ToArray(), $lengths.ToArray(), $blue, $variant) }
            $box.Select($box.TextLength, 0); [Probe]::Type($box, 'x')
            $after = [Probe]::RecolorVariant($box, $default, $starts.ToArray(), $lengths.ToArray(), $blue, $variant)
            [Probe]::Undo($box)
            Note ("7 {0}: ms {1}; after typing x {2:N1}; after one undo text ends with x: {3}; canUndo {4}" -f $variant, (($times | ForEach-Object { '{0:N1}' -f $_ }) -join ', '), $after, $box.Text.EndsWith('x'), [Probe]::CanUndo($box))
        }
    }
}
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
