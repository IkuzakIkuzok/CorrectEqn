# Exercise the built editor without starting Word or showing the control.
# Only U24 reads the clipboard. No case writes to it.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Debug', 'Release')]
    [string] $Configuration
)

$ErrorActionPreference = 'Stop'
$assemblyPath = Join-Path $PSScriptRoot "../../CorrectEqn/bin/$Configuration/CorrectEqn.dll"
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;

public sealed class EditorTextBoxCheck
{
    private const int WM_KEYDOWN = 0x0100;
    private const int WM_CHAR = 0x0102;
    private const int EM_UNDO = 0x00C7;
    private const int EM_GETOLEINTERFACE = 0x0400 + 60;
    private const int EM_GETOPTIONS = 0x0400 + 78;
    private const int EM_REDO = 0x0400 + 84;
    private const int EM_CANREDO = 0x0400 + 85;
    private const Keys Ctrl = Keys.Control;
    private const Keys CtrlShift = Keys.Control | Keys.Shift;
    private readonly Type editorType;
    private readonly MethodInfo processCmdKey;
    private readonly MethodInfo pastePlain;
    private readonly PropertyInfo setClipboard;
    private int passed;
    private int failed;

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hwnd, int message, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hwnd, int message, IntPtr wParam, out IntPtr lParam);

    // Read RichEdit's backgrounds directly. Selecting characters to inspect them would clear the highlight.
    [ComImport, Guid("8CC497C0-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
    private interface ITextDocument
    {
        string Name { get; }
        ITextRange Selection { get; }
        int StoryCount { get; }
        object StoryRanges { get; }
        int Saved { get; set; }
        float DefaultTabStop { get; set; }
        void New();
        void Open(ref object value, int flags, int codePage);
        void Save(ref object value, int flags, int codePage);
        int Freeze();
        int Unfreeze();
        void BeginEditCollection();
        void EndEditCollection();
        int Undo(int count);
        int Redo(int count);
        ITextRange Range(int start, int end);
    }

    [ComImport, Guid("8CC497C2-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
    private interface ITextRange
    {
        string Text { get; set; }
        int Char { get; set; }
        ITextRange Duplicate { get; }
        ITextRange FormattedText { get; set; }
        int Start { get; set; }
        int End { get; set; }
        ITextFont Font { get; set; }
    }

    [ComImport, Guid("8CC497C3-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
    private interface ITextFont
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

    public EditorTextBoxCheck(string path)
    {
        editorType = Assembly.LoadFrom(path).GetType("CorrectEqn.Editor.LatexTextBox", true);
        const BindingFlags flags = BindingFlags.NonPublic | BindingFlags.Instance;
        processCmdKey = editorType.GetMethod("ProcessCmdKey", flags);
        pastePlain = editorType.GetMethod("PastePlain", flags);
        setClipboard = editorType.GetProperty("SetClipboard", flags);
    }

    private static void TypeText(TextBoxBase box, string text)
    {
        foreach (char character in text)
            SendMessage(box.Handle, WM_CHAR, (IntPtr)character, (IntPtr)1);
    }

    private void Press(TextBoxBase box, Keys keys, bool handled = true)
    {
        var code = (IntPtr)(int)(keys & Keys.KeyCode);
        var message = Message.Create(box.Handle, WM_KEYDOWN, code, IntPtr.Zero);
        var result = (bool)processCmdKey.Invoke(box, new object[] { message, keys });
        Expect(result == handled, keys + " returned " + result);
    }

    private void Paste(RichTextBox box, IDataObject data)
    {
        pastePlain.Invoke(box, new object[] { data });
    }

    private static void KeyDown(RichTextBox box, Keys key)
    {
        SendMessage(box.Handle, WM_KEYDOWN, (IntPtr)(int)key, (IntPtr)1);
    }

    private static bool EditMessage(RichTextBox box, int message)
    {
        return SendMessage(box.Handle, message, IntPtr.Zero, IntPtr.Zero) != IntPtr.Zero;
    }

    private static void Pump()
    {
        Exception error = null;
        System.Threading.ThreadExceptionEventHandler capture = (sender, e) => error = e.Exception;
        Application.ThreadException += capture;
        try
        {
            Application.DoEvents();
        }
        finally
        {
            Application.ThreadException -= capture;
        }
        if (error != null) throw error;
    }

    private static ITextDocument Document(RichTextBox box)
    {
        IntPtr pointer;
        SendMessage(box.Handle, EM_GETOLEINTERFACE, IntPtr.Zero, out pointer);
        Expect(pointer != IntPtr.Zero, "no RichEdit OLE interface");
        try
        {
            return (ITextDocument)Marshal.GetObjectForIUnknown(pointer);
        }
        finally
        {
            Marshal.Release(pointer);
        }
    }

    private static bool Highlighted(ITextDocument document, int index)
    {
        return document.Range(index, index + 1).Font.BackColor == 0x8CE3FF;
    }

    private static void Backgrounds(RichTextBox box, params int[] positions)
    {
        var document = Document(box);
        var actual = new List<int>();
        for (int i = 0; i < box.TextLength; i++)
            if (Highlighted(document, i)) actual.Add(i);
        var expected = string.Join(",", positions);
        var found = string.Join(",", actual);
        Expect(found == expected, "expected highlights [" + expected + "], got [" + found + "]");
    }

    private static void CheckTypedCharacter(RichTextBox box, char character, int index)
    {
        Expect(box.Text[index] == character, "expected " + character + " at " + index);
        Expect(!Highlighted(Document(box), index), character + " inherited the highlight");
    }

    private List<IDataObject> CaptureClipboard(RichTextBox box, bool fail = false)
    {
        var writes = new List<IDataObject>();
        Action<IDataObject> write = data =>
        {
            writes.Add(data);
            if (fail) throw new ExternalException("Clipboard unavailable");
        };
        Expect(setClipboard != null, "missing SetClipboard");
        setClipboard.SetValue(box, write, null);
        return writes;
    }

    private static void CheckClipboard(List<IDataObject> writes, string text)
    {
        Expect(writes.Count == 1, "clipboard writes: " + writes.Count);
        Expect(writes[0] is DataObject, "expected a DataObject");
        var formats = writes[0].GetFormats(false);
        Expect(formats.Length == 1 && formats[0] == DataFormats.UnicodeText,
            "unexpected formats: " + string.Join(", ", formats));
        Expect((string)writes[0].GetData(DataFormats.UnicodeText, false) == text, "unexpected clipboard text");
    }

    private static void Expect(bool condition, string failure)
    {
        if (!condition) throw new InvalidOperationException(failure);
    }

    private static string Describe(string text, int start, int length)
    {
        return "\"" + text.Replace("\r", @"\r").Replace("\n", @"\n") + "\" " + start + "," + length;
    }

    private static void State(RichTextBox box, string step, string text, int start, int length = 0)
    {
        if (box.Text != text || box.SelectionStart != start || box.SelectionLength != length)
            throw new InvalidOperationException(step + ": expected " + Describe(text, start, length)
                + ", got " + Describe(box.Text, box.SelectionStart, box.SelectionLength));
    }

    private static void CheckEdit(RichTextBox box, string edited, int start, int length,
        string original, int undoStart, int undoLength, int redoStart)
    {
        State(box, "edit", edited, start, length);
        box.Undo();
        State(box, "undo", original, undoStart, undoLength);
        box.Redo();
        State(box, "redo", edited, redoStart);
    }

    private void Check(string id, Action<RichTextBox> test)
    {
        try
        {
            using (var font = new Font("Consolas", 11, FontStyle.Regular, GraphicsUnit.Point, 0))
            using (var box = (RichTextBox)Activator.CreateInstance(editorType, true))
            {
                box.Font = font;
                box.CreateControl();
                test(box);
            }
            Console.WriteLine("PASS " + id);
            passed++;
        }
        catch (Exception ex)
        {
            Console.WriteLine("FAIL {0}: {1}", id, ex.GetBaseException().Message);
            failed++;
        }
    }

    private void CheckEdits()
    {
        Check("U1", b =>
        {
            TypeText(b, "x+y");
            b.Select(0, 3);
            TypeText(b, "(");
            CheckEdit(b, "(x+y)", 1, 3, "x+y", 0, 3, 5);
        });
        Check("U2", b =>
        {
            TypeText(b, "a+b+c");
            b.Select(2, 1);
            TypeText(b, "[");
            CheckEdit(b, "a+[b]+c", 3, 1, "a+b+c", 2, 1, 5);
        });
        Check("U3", b =>
        {
            TypeText(b, "x+y");
            b.Select(0, 3);
            TypeText(b, "{");
            CheckEdit(b, "{x+y}", 1, 3, "x+y", 0, 3, 5);
        });
        Check("U4", b =>
        {
            TypeText(b, @"\frac");
            TypeText(b, "{");
            CheckEdit(b, @"\frac{}", 6, 0, @"\frac", 5, 0, 7);
        });
        Check("U5", b =>
        {
            TypeText(b, "a{");
            State(b, "completion", "a{}", 2);
            TypeText(b, "\b");
            CheckEdit(b, "a", 1, 0, "a{}", 1, 2, 1);
        });
        const string cases = @"\begin{cases}\end{cases}";
        const string split = "\\begin{cases}\n  \n\\end{cases}";
        Check("U6", b =>
        {
            TypeText(b, @"\begin{cases");
            State(b, "before closing brace", @"\begin{cases}", 12);
            TypeText(b, "}");
            CheckEdit(b, cases, 13, 0, @"\begin{cases}", 12, 1, 24);
        });
        Check("U7", b =>
        {
            TypeText(b, "  a");
            Press(b, Keys.Enter);
            CheckEdit(b, "  a\n  ", 6, 0, "  a", 3, 0, 6);
        });
        Check("U8", b =>
        {
            TypeText(b, @"\begin{cases}");
            State(b, "completion", cases, 13);
            Press(b, Keys.Enter);
            CheckEdit(b, split, 16, 0, cases, 13, 0, 17);
        });
        Check("U9", b =>
        {
            TypeText(b, "ab");
            Press(b, Keys.Tab);
            CheckEdit(b, "ab  ", 4, 0, "ab", 2, 0, 4);
        });
        Check("U10", b =>
        {
            b.Text = "a\nb";
            b.Select(0, 3);
            Press(b, Keys.Tab);
            CheckEdit(b, "  a\n  b", 0, 7, "a\nb", 0, 3, 7);
        });
        Check("U11", b =>
        {
            b.Text = "  a";
            b.Select(3, 0);
            Press(b, Keys.Shift | Keys.Tab);
            CheckEdit(b, "a", 1, 0, "  a", 0, 2, 0);
        });
        Check("U12", b =>
        {
            b.Text = @"\frac{a}{b}";
            b.Select(11, 0);
            Expect(!b.CanUndo, "initial text is undoable");
            b.Undo();
            State(b, "undo", @"\frac{a}{b}", 11);
            Expect(!b.CanUndo, "unexpected undo history");
        });

        Action<RichTextBox> typeTwoLines = b =>
        {
            TypeText(b, "ab");
            Press(b, Keys.Enter);
            TypeText(b, "cd");
            State(b, "typing", "ab\ncd", 5);
        };
        Check("U13", b =>
        {
            typeTwoLines(b);
            b.Undo();
            State(b, "undo 1", "ab\n", 3);
            b.Undo();
            State(b, "undo 2", "ab", 2);
            b.Undo();
            State(b, "undo 3", "", 0);
            b.Redo();
            State(b, "redo 1", "ab", 2);
            b.Redo();
            State(b, "redo 2", "ab\n", 3);
            b.Redo();
            State(b, "redo 3", "ab\ncd", 5);
        });
        Check("U14", b =>
        {
            typeTwoLines(b);
            b.Undo();
            b.Undo();
            State(b, "undo twice", "ab", 2);
            Press(b, CtrlShift | Keys.Z);
            State(b, "redo 1", "ab\n", 3);
            Press(b, CtrlShift | Keys.Z);
            State(b, "redo 2", "ab\ncd", 5);
        });
        Check("U15", b =>
        {
            b.Text = "x\n" + cases + "\ny";
            b.Select(15, 0);
            Press(b, Keys.Enter);
            State(b, "enter", "x\n" + split + "\ny", 18);
            TypeText(b, "z");
            State(b, "typing", "x\n\\begin{cases}\n  z\n\\end{cases}\ny", 19);
        });
        Check("U16", b =>
        {
            typeTwoLines(b);
            b.Undo();
            TypeText(b, "X");
            State(b, "new edit", "ab\nX", 4);
            Expect(!b.CanRedo, "new edit left redo history");
            b.Redo();
            State(b, "redo", "ab\nX", 4);
        });
    }

    private void CheckKeys(string id, bool blocked, params Keys[] shortcuts)
    {
        foreach (var keys in shortcuts)
        {
            Check(id + " " + keys, b =>
            {
                b.Text = "x+y";
                b.Select(0, 3);
                Press(b, keys, blocked);
                Expect(b.Text == "x+y", "text changed");
                if (blocked) Expect(b.SelectionAlignment == HorizontalAlignment.Left, "alignment changed");
            });
        }
    }

    private static void CheckFonts(RichTextBox box, string text)
    {
        Expect(box.Text == text, "unexpected text before checking fonts");
        for (int i = 0; i < text.Length; i++)
        {
            box.Select(i, 1);
            using (var font = box.SelectionFont)
            {
                Expect(font != null, "missing font at " + i);
                Expect((font.Name == "Consolas") == (text[i] != '\u6F22'), "unexpected font at " + i + ": " + font.Name);
            }
        }
    }

    private static void ExpectIgnoredPaste(RichTextBox box, string step)
    {
        State(box, step, "x", 0, 1);
        Expect(!box.CanUndo, step + " added undo history");
        Expect(!box.Rtf.Contains(@"\pict"), step + " inserted a picture");
    }

    private void CheckPaste()
    {
        Check("U21", b =>
        {
            b.Text = "x";
            b.Select(0, 1);
            var data = new DataObject();
            data.SetData(DataFormats.UnicodeText, "abc");
            data.SetData(DataFormats.Rtf, @"{\rtf1{\fonttbl{\f0 Times New Roman;}}{\colortbl;\red255\green0\blue0;}\f0\fs32\b\cf1 abc}");
            Paste(b, data);
            State(b, "paste", "abc", 3);
            var rtf = b.Rtf;
            Expect(Regex.Matches(rtf, @"\{\\f\d+\b").Count == 1, "expected a single font entry");
            Expect(!rtf.Contains(@"\colortbl") && !rtf.Contains(@"\b "), "pasted formatting");
            b.Undo();
            State(b, "undo", "x", 0, 1);
        });
        Check("U22", b =>
        {
            b.Text = "x";
            b.Select(0, 1);
            using (var bitmap = new Bitmap(4, 4))
            {
                var data = new DataObject();
                data.SetData(bitmap);
                Paste(b, data);
                ExpectIgnoredPaste(b, "bitmap");
            }
            Paste(b, null);
            ExpectIgnoredPaste(b, "null");
        });
        Check("U23", b =>
        {
            var data = new DataObject();
            data.SetData(DataFormats.UnicodeText, "a\r\nb");
            Paste(b, data);
            State(b, "paste", "a\nb", 3);
            b.Undo();
            State(b, "undo", "", 0);
        });
        foreach (var keys in new[] { Ctrl | Keys.V, Keys.Shift | Keys.Insert })
        {
            Check("U24 " + keys, b =>
            {
                b.Text = "x";
                b.Select(0, 1);
                Press(b, keys);
                var rtf = b.Rtf;
                Expect(!rtf.Contains(@"\colortbl") && !rtf.Contains(@"\pict") && !rtf.Contains(@"\object"),
                    "pasted formatting or embedded content");
            });
        }
    }

    private static void CheckSelectionOptions(RichTextBox box)
    {
        var created = (int)SendMessage(box.Handle, EM_GETOPTIONS, IntPtr.Zero, IntPtr.Zero);
        typeof(Control).GetMethod("RecreateHandle", BindingFlags.Instance | BindingFlags.NonPublic).Invoke(box, null);
        var recreated = (int)SendMessage(box.Handle, EM_GETOPTIONS, IntPtr.Zero, IntPtr.Zero);
        // ECO_AUTOVSCROLL | ECO_AUTOHSCROLL | ECO_NOHIDESEL (HideSelection false); never ECO_AUTOWORDSELECTION.
        Expect(created == 0x1C0 && recreated == 0x1C0,
            string.Format("expected EM_GETOPTIONS 0x1C0, got 0x{0:X} on creation and 0x{1:X} on recreation", created, recreated));
    }

    private static void HighlightFraction(RichTextBox box)
    {
        TypeText(box, @"\frac{a}{b}");
        box.Select(8, 0);
        int changes = 0, selections = 0;
        box.TextChanged += (sender, e) => changes++;
        box.SelectionChanged += (sender, e) => selections++;
        Pump();
        Expect(changes == 0 && selections == 0, "TextChanged: " + changes + ", SelectionChanged: " + selections);
        State(box, "highlight", @"\frac{a}{b}", 8);
        Backgrounds(box, 5, 7);
        Expect(box.CanUndo, "typing cannot be undone");
    }

    private static void HighlightParentheses(RichTextBox box)
    {
        TypeText(box, "(a)");
        Pump();
        State(box, "highlight", "(a)", 3);
        Backgrounds(box, 0, 2);
    }

    private void CheckHighlight()
    {
        Check("H1", HighlightFraction);
        Check("H2", b =>
        {
            HighlightFraction(b);
            TypeText(b, "x");
            CheckTypedCharacter(b, 'x', 8);
            Pump();
            State(b, "typing", @"\frac{a}x{b}", 9);
            Backgrounds(b, 9, 11);
        });
        Check("H3", b =>
        {
            TypeText(b, "(a)");
            b.Select(1, 1);
            Pump();
            State(b, "selection", "(a)", 1, 1);
            Backgrounds(b);
        });
        Check("H4", b =>
        {
            HighlightParentheses(b);
            EditMessage(b, EM_UNDO);
            State(b, "undo", "", 0);
        });
        Check("H5", b =>
        {
            TypeText(b, "(a)");
            KeyDown(b, Keys.Home);
            TypeText(b, "b");
            EditMessage(b, EM_UNDO);
            b.Select(3, 0);
            Pump();
            State(b, "undo", "(a)", 3);
            Backgrounds(b, 0, 2);
            Expect(EditMessage(b, EM_CANREDO), "highlight discarded redo");
            EditMessage(b, EM_REDO);
            Pump();
            State(b, "redo", "b(a)", 1);
            Backgrounds(b, 1, 3);
        });
        Check("H6", b =>
        {
            b.Text = "x\n\\left(a\n\\right)";
            b.Select(2, 0);
            Pump();
            Backgrounds(b, 2, 3, 4, 5, 6, 7, 10, 11, 12, 13, 14, 15, 16);
        });
    }

    private static void ClickMenuItem(RichTextBox box, string english, string japanese)
    {
        foreach (ToolStripItem item in box.ContextMenuStrip.Items)
        {
            if (item.Text != english && item.Text != japanese) continue;
            item.PerformClick();
            return;
        }
        throw new InvalidOperationException("Missing menu item: " + english);
    }

    private void CheckCopyAndCut()
    {
        foreach (var keys in new[] { Ctrl | Keys.C, Ctrl | Keys.Insert })
        {
            Check("H7 " + keys, b =>
            {
                var writes = CaptureClipboard(b);
                b.Text = "(a)\nb";
                b.Select(0, 5);
                Press(b, keys);
                CheckClipboard(writes, "(a)\r\nb");
                State(b, "copy", "(a)\nb", 0, 5);
            });
        }
        foreach (var keys in new[] { Ctrl | Keys.X, Keys.Shift | Keys.Delete })
        {
            Check("H8 " + keys, b =>
            {
                var writes = CaptureClipboard(b);
                b.Text = "x(a)";
                b.Select(1, 3);
                Press(b, keys);
                CheckClipboard(writes, "(a)");
                State(b, "cut", "x", 1);
                EditMessage(b, EM_UNDO);
                State(b, "undo", "x(a)", 1, 3);
            });
        }
        foreach (var keys in new[] { Ctrl | Keys.C, Ctrl | Keys.X })
        {
            Check("H9 " + keys, b =>
            {
                var writes = CaptureClipboard(b);
                b.Text = "ab";
                b.Select(1, 0);
                Press(b, keys);
                Expect(writes.Count == 0, "clipboard changed");
                State(b, "empty selection", "ab", 1);
            });
        }
        Check("H10", b =>
        {
            var writes = CaptureClipboard(b, true);
            b.Text = "ab";
            b.Select(0, 2);
            Press(b, Ctrl | Keys.X);
            CheckClipboard(writes, "ab");
            State(b, "failed cut", "ab", 0, 2);
        });
        Check("H11", b =>
        {
            var writes = CaptureClipboard(b);
            b.Text = "ab";
            b.Select(0, 2);
            ClickMenuItem(b, "Copy", "\u30B3\u30D4\u30FC");
            CheckClipboard(writes, "ab");
            State(b, "menu copy", "ab", 0, 2);
            writes.Clear();
            ClickMenuItem(b, "Cut", "\u5207\u308A\u53D6\u308A");
            CheckClipboard(writes, "ab");
            State(b, "menu cut", "", 0);
        });
    }

    private void CheckBeforeRefresh()
    {
        Check("H12", b =>
        {
            TypeText(b, "(");
            b.Dispose();
            Pump();
        });
        Check("H13", b =>
        {
            HighlightParentheses(b);
            KeyDown(b, Keys.Home);
            KeyDown(b, Keys.Right);
            TypeText(b, "y");
            CheckTypedCharacter(b, 'y', 1);
            Pump();
            State(b, "typing", "(ya)", 2);
            Backgrounds(b);
        });
        Check("H14", b =>
        {
            HighlightParentheses(b);
            b.Select(1, 0);
            TypeText(b, "z");
            CheckTypedCharacter(b, 'z', 1);
        });
        Check("H15", b =>
        {
            HighlightParentheses(b);
            b.Select(0, 1);
            TypeText(b, "w");
            CheckTypedCharacter(b, 'w', 0);
        });
        Check("H16", b =>
        {
            HighlightParentheses(b);
            EditMessage(b, EM_UNDO);
            State(b, "undo", "", 0);
            EditMessage(b, EM_REDO);
            State(b, "redo", "(a)", 3);
            TypeText(b, "v");
            CheckTypedCharacter(b, 'v', 3);
            // The redo brought back the old highlight; only the refresh's whole-text clear removes it.
            Pump();
            State(b, "after refresh", "(a)v", 4);
            Backgrounds(b);
        });
    }

    // Read the colours without moving the caret or leaving live ranges behind during the timing check.
    private static int Foreground(ITextDocument document, int index)
    {
        var range = document.Range(index, index + 1);
        try
        {
            var font = range.Font;
            try { return font.ForeColor; }
            finally { Marshal.ReleaseComObject(font); }
        }
        finally { Marshal.ReleaseComObject(range); }
    }

    private static void Foregrounds(RichTextBox box, string expected, int? start = null,
        int normal = -9999997, int command = 0xFF0000, int environment = 0x997F26,
        int syntax = 0xDB00AF, int comment = 0x008000)
    {
        if (!start.HasValue) Expect(box.TextLength == expected.Length, "unexpected text length: " + box.TextLength);
        var colors = new Dictionary<char, int>
        {
            { 'D', normal }, { 'C', command }, { 'E', environment }, { 'S', syntax }, { 'M', comment }
        };
        var document = Document(box);
        try
        {
            for (int i = 0; i < expected.Length; i++)
            {
                int index = start.GetValueOrDefault() + i;
                int actual = Foreground(document, index);
                Expect(actual == colors[expected[i]],
                    "expected " + expected[i] + " at " + index + ", got " + actual.ToString("X"));
            }
        }
        finally { Marshal.ReleaseComObject(document); }
    }

    private static void CheckRepeatedEdits(RichTextBox box)
    {
        const string line = @"\frac{a_1}{b^2} & x % c";
        const string colors = "CCCCCDDSDDDDSDDDSDDDMMM";
        var lines = new string[400];
        for (int i = 0; i < lines.Length; i++) lines[i] = line;
        box.Text = string.Join("\n", lines);
        Pump();
        for (int step = 1; step <= 20; step++)
        {
            bool remove = step % 2 == 1;
            var watch = System.Diagnostics.Stopwatch.StartNew();
            box.Select(0, 1);
            TypeText(box, remove ? "x" : @"\");
            Pump();
            watch.Stop();
            Expect(watch.Elapsed.TotalMilliseconds < 200, "edit " + step + " took " + watch.Elapsed.TotalMilliseconds + " ms");
            Foregrounds(box, remove ? "DDDDDDDSDDDDSDDDSDDDMMM" : colors, 0);
            Foregrounds(box, colors, box.Text.LastIndexOf('\n') + 1);
        }
    }

    private void CheckSyntaxColors()
    {
        const string text = @"\begin{align*} a_1 & b^2 \\ $x$ \% % c";
        const string colors = "CCCCCCDEEEEEEDDDSDDSDDSDDCCDSDSDCCDMMM";
        Check("S1", b =>
        {
            b.Text = text;
            Pump();
            Foregrounds(b, colors);
        });
        CheckAppearance("S2", () =>
        {
            var appearance = Load(@"{""foreground"": ""#D4D4D4"", ""background"": ""#1E1E1E"",
                ""commandForeground"": ""#569CD6"", ""environmentForeground"": ""#4EC9B0"",
                ""syntaxForeground"": ""#C586C0"", ""commentForeground"": ""#6A9955""}");
            using (var b = NewBox(appearance))
            {
                b.Text = text;
                Pump();
                Foregrounds(b, colors, normal: 0xD4D4D4, command: 0xD69C56, environment: 0xB0C94E,
                    syntax: 0xC086C5, comment: 0x55996A);
            }
        });
        CheckAppearance("S3", () =>
        {
            using (var b = NewBox(Load(@"{""foreground"": ""#D4D4D4""}")))
            {
                b.Text = @"\a x";
                Pump();
                Foregrounds(b, "CCDD", normal: 0xD4D4D4);
            }
        });
        Check("S4", b =>
        {
            TypeText(b, @"\alpha x");
            Pump();
            b.Select(6, 0);
            Pump();
            TypeText(b, "y");
            Expect(b.Text == @"\alphay x", "unexpected text: " + b.Text);
            Foregrounds(b, "CCCCCCDDD");
            Pump();
            Foregrounds(b, "CCCCCCCDD");
        });
        Check("S5", b =>
        {
            TypeText(b, @"\a b");
            Pump();
            EditMessage(b, EM_UNDO);
            Pump();
            Expect(b.Text == "", "one undo left: " + b.Text);
            Expect(EditMessage(b, EM_CANREDO), "lost redo");
            EditMessage(b, EM_REDO);
            Pump();
            Expect(b.Text == @"\a b", "unexpected redo: " + b.Text);
            Foregrounds(b, "CCDD");
        });
        Check("S6", b =>
        {
            TypeText(b, @"\a");
            Pump();
            int changes = 0, selections = 0;
            b.TextChanged += (sender, e) => changes++;
            b.SelectionChanged += (sender, e) => selections++;
            b.Text = @"\b $";
            changes = selections = 0;
            Pump();
            Expect(changes == 0 && selections == 0, "TextChanged: " + changes + ", SelectionChanged: " + selections);
            Foregrounds(b, "CCDS");
        });
        Check("S7", b =>
        {
            HighlightFraction(b);
            Foregrounds(b, "CCCCCDDDDDD");
        });
        Check("S8", CheckRepeatedEdits);
        Check("S9", b =>
        {
            b.Text = text;
            Pump();
            b.Select(0, 6);
            TypeText(b, "r");
            Pump();
            Expect(b.Text == @"r{align*} a_1 & b^2 \\ $x$ \% % c", "unexpected replacement: " + b.Text);
            Foregrounds(b, "DDDDDDDDDDDSDDSDDSDDCCDSDSDCCDMMM");
        });
        Check("S10", b =>
        {
            TypeText(b, @"\a b");
            Pump();
            EditMessage(b, EM_UNDO);
            EditMessage(b, EM_REDO);
            Pump();
            Expect(b.Text == @"\a b", "unexpected redo: " + b.Text);
            Foregrounds(b, "CCDD");
        });
        Check("S11", b =>
        {
            TypeText(b, @"\ab");
            Pump();
            b.Select(1, 2);
            b.SelectedText = "";
            b.SelectedText = "ab";
            Expect(b.Text == @"\ab", "unexpected replacement: " + b.Text);
            Foregrounds(b, "CDD");
            Pump();
            Foregrounds(b, "CCC");
        });
    }

    private const int EM_GETLANGOPTIONS = 0x0400 + 121;
    private const int IMF_AUTOFONT = 0x2;
    private const string Biz = "BIZ UD\u30B4\u30B7\u30C3\u30AF";
    private const string Yu = "\u6E38\u30B4\u30B7\u30C3\u30AF";
    private const string Dark = @"{""fontFamily"": ""BIZ UDGothic"", ""fontSize"": 14, ""background"": ""#1E1E1E"", ""foreground"": ""#D4D4D4"", ""bracketBackground"": ""#264F78""}";
    private int defaultOptions;

    // FontFamily.Name and SelectionFont.Name use the current UI language.
    private static string LocalName(string name)
    {
        using (var family = new FontFamily(name)) return family.Name;
    }

    private static T Property<T>(object target, string name)
    {
        return (T)target.GetType().GetProperty(name, BindingFlags.Instance | BindingFlags.NonPublic).GetValue(target, null);
    }

    private string UiString(string name)
    {
        var type = editorType.Assembly.GetType("CorrectEqn.UI.UiStrings", true);
        var current = type.GetProperty("Current", BindingFlags.Static | BindingFlags.NonPublic).GetValue(null, null);
        return Property<string>(current, name);
    }

    private object LoadPath(string path)
    {
        var type = editorType.Assembly.GetType("CorrectEqn.Editor.EditorAppearance", true);
        var load = type.GetMethod("Load", BindingFlags.Static | BindingFlags.NonPublic, null, new[] { typeof(string) }, null);
        return load.Invoke(null, new object[] { path });
    }

    private object Load(string json, bool bom = false)
    {
        var path = Path.GetTempFileName();
        try
        {
            File.WriteAllText(path, json, new UTF8Encoding(bom));
            return LoadPath(path);
        }
        finally
        {
            File.Delete(path);
        }
    }

    private RichTextBox NewBox(object appearance = null, string initial = null)
    {
        var box = (RichTextBox)(appearance == null ? Activator.CreateInstance(editorType, true)
            : Activator.CreateInstance(editorType, BindingFlags.Instance | BindingFlags.NonPublic, null, new[] { appearance }, null));
        try
        {
            if (initial != null)
            {
                Expect(!box.IsHandleCreated, "handle already created before setting text");
                box.Text = initial;
                box.Select(box.TextLength, 0);
            }
            box.CreateControl();
            return box;
        }
        catch
        {
            box.Dispose();
            throw;
        }
    }

    private static int Options(RichTextBox box)
    {
        return (int)SendMessage(box.Handle, EM_GETLANGOPTIONS, IntPtr.Zero, IntPtr.Zero);
    }

    private void CheckAppearance(string id, Action test)
    {
        try
        {
            if (id != "E1") Expect((defaultOptions & IMF_AUTOFONT) != 0, "E1 default options lack IMF_AUTOFONT");
            test();
            Console.WriteLine("PASS " + id);
            passed++;
        }
        catch (Exception ex)
        {
            Console.WriteLine("FAIL {0}: {1}", id, ex.GetBaseException().Message);
            failed++;
        }
    }

    private static void BoxFont(RichTextBox box, string family, float size, byte charset)
    {
        Expect(box.Font.Name == LocalName(family), "unexpected font: " + box.Font.Name);
        Expect(box.Font.SizeInPoints == size, "unexpected size: " + box.Font.SizeInPoints);
        Expect(box.Font.GdiCharSet == charset, "unexpected charset: " + box.Font.GdiCharSet);
    }

    private static void Characters(RichTextBox box, string text, string family, int? foreground = null, bool windowText = false)
    {
        Expect(box.Text == text, "unexpected text: " + box.Text);
        var document = Document(box);
        var primary = LocalName(family);
        var japanese = family == "Consolas" ? LocalName(Yu) : primary;
        for (int i = 0; i < text.Length; i++)
        {
            var expected = text[i] > 127 ? japanese : primary;
            box.Select(i, 1);
            using (var font = box.SelectionFont)
            {
                Expect(font != null, "missing font at " + i);
                Expect(font.Name == expected, "unexpected font at " + i + ": " + font.Name);
            }
            if (windowText)
                Expect(box.SelectionColor.ToArgb() == SystemColors.WindowText.ToArgb(), "expected WindowText at " + i);
            if (foreground.HasValue)
            {
                var actual = document.Range(i, i + 1).Font.ForeColor;
                Expect(actual == foreground.Value, "unexpected foreground at " + i + ": " + actual.ToString("X"));
            }
        }
    }

    private static void DefaultValues(object appearance)
    {
        Expect(Property<string>(appearance, "FontFamily") == "Consolas", "expected Consolas");
        Expect(Property<float>(appearance, "FontSize") == 11, "expected 11 points");
        Expect(Property<byte>(appearance, "CharSet") == 0, "expected charset 0");
        Expect(Property<Color?>(appearance, "Background") == null, "unexpected background");
        Expect(Property<Color?>(appearance, "Foreground") == null, "unexpected foreground");
        Expect(Property<Color>(appearance, "BracketBackground").ToArgb() == Color.FromArgb(255, 227, 140).ToArgb(),
            "expected #FFE38C");
        Expect(Property<Color>(appearance, "CommandForeground").ToArgb() == Color.FromArgb(0, 0, 255).ToArgb(),
            "expected #0000FF");
        Expect(Property<Color>(appearance, "EnvironmentForeground").ToArgb() == Color.FromArgb(38, 127, 153).ToArgb(),
            "expected #267F99");
        Expect(Property<Color>(appearance, "SyntaxForeground").ToArgb() == Color.FromArgb(175, 0, 219).ToArgb(),
            "expected #AF00DB");
        Expect(Property<Color>(appearance, "CommentForeground").ToArgb() == Color.FromArgb(0, 128, 0).ToArgb(),
            "expected #008000");
        Expect(Property<int>(appearance, "ErrorUnderline") == 6, "expected red error underline");
        Expect(Property<int>(appearance, "ApproximationUnderline") == 2, "expected blue approximation underline");
    }

    private static void Ignored(object appearance, params string[] keys)
    {
        var actual = new List<string>(Property<IEnumerable<string>>(appearance, "IgnoredItems"));
        Expect(actual.Count == keys.Length, "unexpected ignored items: " + string.Join(", ", actual));
        for (int i = 0; i < keys.Length; i++)
            Expect(actual[i] == keys[i], "unexpected ignored item at " + i + ": " + actual[i]);
    }

    private void CheckLoading()
    {
        CheckAppearance("E8", () =>
        {
            var missing = LoadPath(Path.Combine(Path.GetTempPath(), Path.GetRandomFileName()));
            DefaultValues(missing);
            Expect(!Property<bool>(missing, "Unreadable"), "missing file reported as unreadable");
            Ignored(missing);
            Expect(Property<string>(missing, "Notice") == null, "notice for missing file");

            var broken = Load("{");
            DefaultValues(broken);
            Expect(Property<bool>(broken, "Unreadable"), "expected unreadable JSON");
            Ignored(broken);
            Expect(Property<string>(broken, "Notice") == UiString("EditorAppearanceUnreadable"), "wrong unreadable notice");

            var invalid = Load(@"{""fontFamily"": ""NoSuchFont"", ""fontSize"": 200, ""background"": ""red"", ""bracketBackground"": ""#FFF""}");
            DefaultValues(invalid);
            Expect(!Property<bool>(invalid, "Unreadable"), "invalid items reported as unreadable");
            Ignored(invalid, "background", "bracketBackground", "fontFamily", "fontSize");
            var notice = string.Format(UiString("EditorAppearanceIgnored"), "background, bracketBackground, fontFamily, fontSize");
            Expect(Property<string>(invalid, "Notice") == notice, "wrong ignored items notice");
        });
        CheckAppearance("E9", () =>
        {
            const string gothic = "\uFF2D\uFF33 \u30B4\u30B7\u30C3\u30AF";
            var appearance = Load("{\"fontFamily\": \"" + gothic + "\", \"fontSize\": 9.5}", true);
            Expect(Property<string>(appearance, "FontFamily") == LocalName(gothic), "expected MS Gothic");
            Expect(Property<float>(appearance, "FontSize") == 9.5f, "expected 9.5 points");
            Expect(Property<byte>(appearance, "CharSet") == 128, "expected charset 128");
            Expect(Property<string>(appearance, "Notice") == null, "unexpected notice");
        });
        CheckAppearance("E10", () =>
        {
            var folder = LoadPath(Path.GetTempPath().TrimEnd(Path.DirectorySeparatorChar));
            DefaultValues(folder);
            Expect(Property<bool>(folder, "Unreadable"), "expected unreadable folder");
            Expect(Property<string>(folder, "Notice") == UiString("EditorAppearanceUnreadable"), "wrong folder notice");
        });
        CheckAppearance("E13", () =>
        {
            var appearance = Load(@"{""fontFamily"": ""NoSuchFont"", ""foreground"": ""#010203""}");
            Expect(Property<string>(appearance, "FontFamily") == "Consolas", "expected Consolas");
            Expect(Property<Color?>(appearance, "Foreground").Value.ToArgb() == Color.FromArgb(1, 2, 3).ToArgb(),
                "expected #010203");
            Ignored(appearance, "fontFamily");
        });
        CheckAppearance("E14", () =>
        {
            var appearance = Load(@"{""commandForeground"": ""blue"", ""environmentForeground"": ""#FFF"",
                ""syntaxForeground"": 1, ""commentForeground"": ""#GGGGGG""}");
            DefaultValues(appearance);
            Ignored(appearance, "commandForeground", "commentForeground", "environmentForeground", "syntaxForeground");
        });
        CheckAppearance("E15", () =>
        {
            var appearance = Load(@"{""errorUnderline"": ""green"", ""approximationUnderline"": ""navy""}");
            Expect(Property<int>(appearance, "ErrorUnderline") == 11, "expected green error underline");
            Expect(Property<int>(appearance, "ApproximationUnderline") == 9, "expected navy approximation underline");
            Ignored(appearance);
            var invalid = Load(@"{""errorUnderline"": ""Red""}");
            DefaultValues(invalid);
            Ignored(invalid, "errorUnderline");
        });
    }

    private void CheckFontsAndColors()
    {
        const string mixed = "ab\u6F22c";
        const string typed = "ab\u6F22\u304Bc";
        const string inserted = "d\u5B57e";
        const string initial = "x^{2}+\\text{\u6F22\u5B57}a\n\\alpha \u304Bb";

        CheckAppearance("E1", () =>
        {
            using (var box = NewBox())
            {
                defaultOptions = Options(box);
                Expect((defaultOptions & IMF_AUTOFONT) != 0, "default options lack IMF_AUTOFONT");
                TypeText(box, mixed);
                BoxFont(box, "Consolas", 11, 0);
                Expect(box.BackColor == SystemColors.Window, "expected Window background");
                Characters(box, mixed, "Consolas", windowText: true);
            }
        });
        CheckAppearance("E2", () =>
        {
            var appearance = Load(Dark);
            Expect(Property<string>(appearance, "FontFamily") == LocalName(Biz), "expected localized BIZ UDGothic");
            Expect(Property<byte>(appearance, "CharSet") == 128, "expected charset 128");
            using (var box = NewBox(appearance))
            {
                TypeText(box, typed);
                box.SelectedText = inserted;
                TypeText(box, "f");
                BoxFont(box, Biz, 14, 128);
                Expect(Options(box) == (defaultOptions & ~IMF_AUTOFONT), "unexpected language options");
                Expect(box.BackColor.ToArgb() == Color.FromArgb(30, 30, 30).ToArgb(), "expected #1E1E1E");
                Characters(box, typed + inserted + "f", Biz, 0xD4D4D4);
            }
        });
        CheckAppearance("E3", () =>
        {
            using (var box = NewBox(Load(Dark)))
            {
                TypeText(box, "ab");
                box.SelectAll();
                KeyDown(box, Keys.Delete);
                TypeText(box, "g\u6F22h");
                Characters(box, "g\u6F22h", Biz, 0xD4D4D4);
            }
        });
        CheckAppearance("E4", () =>
        {
            using (var box = NewBox(Load(Dark)))
            {
                TypeText(box, "(a)");
                Pump();
                Expect(box.Text == "(a)", "unexpected bracket text");
                var document = Document(box);
                Expect(document.Range(0, 1).Font.BackColor == 0x784F26, "wrong opening bracket color");
                Expect(document.Range(1, 2).Font.BackColor == -9999997, "expected tomAutoColor");
                Expect(document.Range(2, 3).Font.BackColor == 0x784F26, "wrong closing bracket color");
            }
        });
        CheckAppearance("E5", () =>
        {
            using (var box = NewBox(Load(Dark)))
            {
                TypeText(box, "x");
                EditMessage(box, EM_UNDO);
                Expect(box.Text == "", "undo did not remove x");
                EditMessage(box, EM_REDO);
                TypeText(box, "y");
                Characters(box, "xy", Biz, 0xD4D4D4);
            }
        });
        CheckAppearance("E6", () =>
        {
            var appearance = Load(@"{""fontFamily"": ""Malgun Gothic""}");
            Expect(Property<byte>(appearance, "CharSet") == 129, "expected charset 129");
            using (var box = NewBox(appearance))
            {
                TypeText(box, typed);
                box.SelectedText = inserted;
                Expect(Options(box) == (defaultOptions & ~IMF_AUTOFONT), "unexpected language options");
                Expect(box.BackColor == SystemColors.Window, "expected Window background");
                Characters(box, typed + inserted, "Malgun Gothic");
            }
        });
        CheckAppearance("E7", () =>
        {
            using (var box = NewBox(Load(@"{""foreground"": ""#D4D4D4""}")))
            {
                TypeText(box, mixed);
                BoxFont(box, "Consolas", 11, 0);
                Expect(Options(box) == defaultOptions, "unexpected language options");
                Characters(box, mixed, "Consolas", 0xD4D4D4);
            }
        });
        CheckLoading();
        CheckAppearance("E11", () =>
        {
            using (var box = NewBox(Load(Dark), initial))
            {
                TypeText(box, "yz");
                Expect(Options(box) == (defaultOptions & ~IMF_AUTOFONT), "unexpected language options");
                Characters(box, initial + "yz", Biz, 0xD4D4D4);
            }
        });
        CheckAppearance("E12", () =>
        {
            using (var box = NewBox(initial: initial))
            {
                Expect(Options(box) == defaultOptions, "unexpected language options");
                Characters(box, initial, "Consolas");
            }
        });
    }

    public int Run()
    {
        CheckEdits();
        CheckKeys("U17", true,
            Ctrl | Keys.E, Ctrl | Keys.R, Ctrl | Keys.L, Ctrl | Keys.J, Ctrl | Keys.D1, Ctrl | Keys.D2,
            Ctrl | Keys.D5, Ctrl | Keys.I, Ctrl | Keys.B, Ctrl | Keys.U, CtrlShift | Keys.A,
            Ctrl | Keys.Oemplus, CtrlShift | Keys.Oemplus, Ctrl | Keys.OemMinus, CtrlShift | Keys.OemMinus,
            CtrlShift | Keys.OemPeriod, CtrlShift | Keys.Oemcomma, CtrlShift | Keys.L, CtrlShift | Keys.C,
            CtrlShift | Keys.Y, Ctrl | Keys.NumPad1);
        CheckKeys("U18", false,
            Ctrl | Keys.Z, Ctrl | Keys.Y, Ctrl | Keys.Left, CtrlShift | Keys.Right,
            Ctrl | Keys.Home, Ctrl | Keys.End, Ctrl | Keys.Back, Ctrl | Keys.Delete,
            Ctrl | Keys.Space, Keys.ProcessKey, Ctrl | Keys.ProcessKey,
            Ctrl | Keys.Alt | Keys.D7, Ctrl | Keys.Alt | Keys.Oemplus, Ctrl | Keys.F6, Keys.F6,
            Ctrl | Keys.ControlKey, CtrlShift | Keys.ShiftKey);
        Check("U19", b =>
        {
            TypeText(b, "ab");
            TypeText(b, "\u6F22");
            TypeText(b, @"\c");
            CheckFonts(b, "ab\u6F22\\c");
        });
        Check("U20", b =>
        {
            b.Text = "p\u6F22\\q";
            CheckFonts(b, "p\u6F22\\q");
            b.SelectAll();
            TypeText(b, "\b");
            TypeText(b, "x\u6F22y");
            CheckFonts(b, "x\u6F22y");
        });
        CheckPaste();
        CheckHighlight();
        CheckCopyAndCut();
        CheckBeforeRefresh();
        CheckFontsAndColors();
        Check("U25 default", CheckSelectionOptions);
        CheckAppearance("U25 dark", () =>
        {
            using (var box = NewBox(Load(Dark))) CheckSelectionOptions(box);
        });
        CheckSyntaxColors();

        Console.WriteLine("{0} passed, {1} failed", passed, failed);
        return failed == 0 ? 0 : 1;
    }
}
'@
$check = [EditorTextBoxCheck]::new([IO.Path]::GetFullPath($assemblyPath))
exit $check.Run()
