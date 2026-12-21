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
using System.Drawing;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Windows.Forms;

public sealed class EditorTextBoxCheck
{
    private const int WM_KEYDOWN = 0x0100;
    private const int WM_CHAR = 0x0102;
    private const Keys Ctrl = Keys.Control;
    private const Keys CtrlShift = Keys.Control | Keys.Shift;
    private readonly Type editorType;
    private readonly MethodInfo processCmdKey;
    private readonly MethodInfo pastePlain;
    private int passed;
    private int failed;

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hwnd, int message, IntPtr wParam, IntPtr lParam);

    public EditorTextBoxCheck(string path)
    {
        editorType = Assembly.LoadFrom(path).GetType("CorrectEqn.Commands.LatexEditorCommand+LatexTextBox", true);
        const BindingFlags flags = BindingFlags.NonPublic | BindingFlags.Instance;
        processCmdKey = editorType.GetMethod("ProcessCmdKey", flags);
        pastePlain = editorType.GetMethod("PastePlain", flags);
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
            Ctrl | Keys.C, Ctrl | Keys.X, Ctrl | Keys.Z, Ctrl | Keys.Y, Ctrl | Keys.Left, CtrlShift | Keys.Right,
            Ctrl | Keys.Home, Ctrl | Keys.End, Ctrl | Keys.Back, Ctrl | Keys.Delete, Ctrl | Keys.Insert,
            Keys.Shift | Keys.Delete, Ctrl | Keys.Space, Keys.ProcessKey, Ctrl | Keys.ProcessKey,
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

        Console.WriteLine("{0} passed, {1} failed", passed, failed);
        return failed == 0 ? 0 : 1;
    }
}
'@
$check = [EditorTextBoxCheck]::new([IO.Path]::GetFullPath($assemblyPath))
exit $check.Run()
