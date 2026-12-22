# Shared helper for the probes of 20261222-syntax-highlight: TOM interfaces and text box helpers (dot-source it).
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows.Forms;

[ComImport, Guid("8CC497C3-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
public interface IProbeTextFont
{
    IProbeTextFont Duplicate { get; set; }
    int CanChange();
    int IsEqual(IProbeTextFont font);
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
public interface IProbeTextRange
{
    string Text { get; set; }
    int Char { get; set; }
    IProbeTextRange Duplicate { get; }
    IProbeTextRange FormattedText { get; set; }
    int Start { get; set; }
    int End { get; set; }
    IProbeTextFont Font { get; set; }
}

[ComImport, Guid("8CC497C0-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
public interface IProbeTextDocument
{
    string Name { get; }
    IProbeTextRange Selection { get; }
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
    IProbeTextRange Range(int start, int end);
}

public static class TomProbe
{
    const int WM_CHAR = 0x0102, EM_UNDO = 0x00C7, EM_GETOLEINTERFACE = 0x0400 + 60, EM_REDO = 0x0400 + 84;
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, out IntPtr l);

    public static IProbeTextDocument Doc(RichTextBox box)
    {
        IntPtr p; SendMessage(box.Handle, EM_GETOLEINTERFACE, IntPtr.Zero, out p);
        var o = Marshal.GetObjectForIUnknown(p); Marshal.Release(p);
        return (IProbeTextDocument)o;
    }

    public static void Type(RichTextBox box, string text) { foreach (var c in text) SendMessage(box.Handle, WM_CHAR, (IntPtr)c, (IntPtr)1); }
    public static void Undo(RichTextBox box) { SendMessage(box.Handle, EM_UNDO, IntPtr.Zero, IntPtr.Zero); }
    public static void Redo(RichTextBox box) { SendMessage(box.Handle, EM_REDO, IntPtr.Zero, IntPtr.Zero); }

    // One letter per character (from names, keyed by COLORREF), runs of the same letter shown once per character.
    public static string Colors(RichTextBox box, Hashtable names)
    {
        var doc = Doc(box);
        var text = box.Text;
        var chars = new System.Text.StringBuilder();
        var kinds = new System.Text.StringBuilder();
        for (int i = 0; i < box.TextLength; i++)
        {
            var range = doc.Range(i, i + 1);
            var font = range.Font;
            var c = font.ForeColor;
            Marshal.ReleaseComObject(font); Marshal.ReleaseComObject(range);
            chars.Append(text[i] == '\n' ? '/' : text[i]);
            kinds.Append(names.ContainsKey(c) ? (string)names[c] : "?");
        }
        Marshal.ReleaseComObject(doc);
        return "[" + chars + "] [" + kinds + "]";
    }
}
'@
