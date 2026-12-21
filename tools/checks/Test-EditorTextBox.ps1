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
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Windows.Forms;

public sealed class EditorTextBoxCheck
{
    private const int WM_KEYDOWN = 0x0100;
    private const int WM_CHAR = 0x0102;
    private const int EM_UNDO = 0x00C7;
    private const int EM_GETOLEINTERFACE = 0x0400 + 60;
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

        Console.WriteLine("{0} passed, {1} failed", passed, failed);
        return failed == 0 ? 0 : 1;
    }
}
'@
$check = [EditorTextBoxCheck]::new([IO.Path]::GetFullPath($assemblyPath))
exit $check.Run()
