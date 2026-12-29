# Exercise the built editor window without showing it, starting Word or using the clipboard.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Debug', 'Release')]
    [string] $Configuration,
    [int] $TimeoutSeconds = 120,
    [switch] $SimulateHang
)

$ErrorActionPreference = 'Stop'
$directory = Join-Path $PSScriptRoot "../../CorrectEqn/bin/$Configuration"
$core = [Reflection.Assembly]::LoadFrom((Join-Path $directory 'CorrectEqn.Core.dll'))
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing, System.Core, $core.Location -TypeDefinition @'
using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

public static class EditorCheckDesktop
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, uint flags, uint access, IntPtr security);
    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetThreadDesktop(IntPtr desktop);
    [DllImport("user32.dll")]
    private static extern bool CloseDesktop(IntPtr desktop);

    public static int Run(string path, int timeoutSeconds, bool simulateHang)
    {
        var desktop = IntPtr.Zero;
        var result = 1;
        Thread thread = null;
        try
        {
            var name = "CorrectEqnChecks-" + Guid.NewGuid().ToString("N");
            const uint GenericAll = 0x10000000;
            desktop = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, GenericAll, IntPtr.Zero);
            if (desktop == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error());
            thread = new Thread(() =>
            {
                try
                {
                    if (!SetThreadDesktop(desktop)) throw new Win32Exception(Marshal.GetLastWin32Error());
                    if (simulateHang)
                    {
                        using (var never = new ManualResetEvent(false)) never.WaitOne();
                    }
                    else result = new EditorWindowCheck(path).Run();
                }
                catch (Exception ex) { Console.WriteLine(ex); }
            }) { IsBackground = true };
            thread.SetApartmentState(ApartmentState.STA);
            thread.Start();
            if (thread.Join(TimeSpan.FromSeconds(timeoutSeconds))) return result;
            Console.WriteLine("Test-EditorWindow did not finish within {0} s.", timeoutSeconds);
        }
        catch (Exception ex) { Console.WriteLine(ex); }
        finally
        {
            // On timeout the background thread still owns the desktop until the process exits.
            if (desktop != IntPtr.Zero && (thread == null || !thread.IsAlive)) CloseDesktop(desktop);
        }
        return 1;
    }
}

public sealed class EditorWindowCheck
{
    private const string MissingArgument = "Line 1, character 3: Missing argument: ^";
    private const string RestoredNotice = "Showing the text this equation was inserted from.";
    private const BindingFlags Instance = BindingFlags.Instance | BindingFlags.NonPublic;
    private readonly Type windowType;
    private readonly Type conditionsType;
    private readonly MethodInfo fromSettings;
    private readonly MethodInfo onClick = typeof(Label).GetMethod("OnClick", Instance);
    private readonly MethodInfo processCmdKey;
    private Form window;
    private RichTextBox input;
    private Label status;
    private int passed;
    private int failed;

    public EditorWindowCheck(string path)
    {
        var assembly = Assembly.LoadFrom(path);
        windowType = assembly.GetType("CorrectEqn.Editor.EditorWindow", true);
        conditionsType = assembly.GetType("CorrectEqn.Conversion.EditorConditions", true);
        fromSettings = assembly.GetType("CorrectEqn.Editor.EditorAppearance", true)
            .GetMethod("From", BindingFlags.Static | BindingFlags.NonPublic);
        processCmdKey = windowType.GetMethod("ProcessCmdKey", Instance);
    }

    private void Check(string id, Action test, EditorAppearanceSettings settings = null, string initialText = null,
        bool restored = false, LatexMacros macros = null)
    {
        Exception error = null;
        ThreadExceptionEventHandler capture = (sender, e) => error = e.Exception;
        Application.ThreadException += capture;
        try
        {
            var appearance = fromSettings.Invoke(null, new object[] { settings ?? EditorAppearanceSettings.Empty });
            var conditions = Activator.CreateInstance(conditionsType, Instance, null, new object[] { false, macros ?? LatexMacros.Empty }, null);
            var arguments = initialText == null ? new object[] { null, appearance, conditions, null }
                : new object[] { null, appearance, conditions, initialText, restored };
            window = (Form)Activator.CreateInstance(windowType, Instance, null, arguments, null);
            using (window)
            {
                input = window.Controls.OfType<RichTextBox>().Single();
                status = window.Controls.OfType<Label>().Single();
                // CreateControl does nothing for a hidden form.
                if (window.Handle == IntPtr.Zero || input.Handle == IntPtr.Zero || status.Handle == IntPtr.Zero)
                    throw new InvalidOperationException("Could not create editor handles");
                test();
                if (error != null) throw error;
            }
            Console.WriteLine("PASS " + id);
            passed++;
        }
        catch (Exception ex)
        {
            Console.WriteLine("FAIL {0}: {1}", id, ex.GetBaseException().Message);
            failed++;
        }
        finally
        {
            Application.ThreadException -= capture;
        }
    }

    private void SetAndWait(string text, string expected)
    {
        input.Text = text;
        // A text change dismisses the opening notice immediately, before the live check runs.
        WaitForStatusChange();
        ExpectStatus(expected);
    }

    private void WaitForStatusChange()
    {
        var previous = status.Text;
        var watch = Stopwatch.StartNew();
        while (status.Text == previous && watch.ElapsedMilliseconds < 5000)
        {
            Application.DoEvents();
            Thread.Sleep(10);
        }
        if (status.Text == previous) throw new TimeoutException("Status did not change from '" + previous + "'");
    }

    private static void Pump()
    {
        var watch = Stopwatch.StartNew();
        while (watch.ElapsedMilliseconds < 1500)
        {
            Application.DoEvents();
            Thread.Sleep(10);
        }
    }

    private void ExpectStatus(string expected)
    {
        if (status.Text != expected)
            throw new InvalidOperationException("Expected status '" + expected + "', got '" + status.Text + "'");
    }

    private void ExpectSelection(string step, int start, int length)
    {
        if (input.SelectionStart != start || input.SelectionLength != length)
            throw new InvalidOperationException(step + ": expected selection " + start + "," + length
                + ", got " + input.SelectionStart + "," + input.SelectionLength);
    }

    private void Click()
    {
        onClick.Invoke(status, new object[] { EventArgs.Empty });
    }

    private void PressF8(bool expected)
    {
        const int WM_KEYDOWN = 0x0100;
        var message = Message.Create(input.Handle, WM_KEYDOWN, (IntPtr)Keys.F8, IntPtr.Zero);
        var handled = (bool)processCmdKey.Invoke(window, new object[] { message, Keys.F8 });
        if (handled != expected) throw new InvalidOperationException("F8 returned " + handled);
    }

    private void ExpectNoJump(string text, string message, int start, int length = 0)
    {
        ExpectStatus(message);
        if (input.Text != text) throw new InvalidOperationException("Unexpected text: " + input.Text);
        if (status.Cursor != Cursors.Default) throw new InvalidOperationException("Expected default cursor");
        Click();
        ExpectSelection("Click", start, length);
        PressF8(false);
        ExpectSelection("F8", start, length);
        ExpectStatus(message);
        if (input.Text != text) throw new InvalidOperationException("Text changed to " + input.Text);
    }

    private const Keys TextFind = Keys.Control | Keys.H;
    private const Keys StructureFind = Keys.Control | Keys.Shift | Keys.H;

    private UserControl Panel
    {
        get { return window.Controls.OfType<UserControl>().Single(c => c.GetType().Name == "EditorFindPanel"); }
    }

    private TextBox Field(string label)
    {
        return Panel.Controls.OfType<TextBox>().Single(c => c.AccessibleName == label);
    }

    private TextBox FindBox { get { return Field("Find what"); } }
    private TextBox ReplaceBox { get { return Field("Replace with"); } }

    private static void SelectField(TextBox field, bool directed, bool forward)
    {
        var select = typeof(Control).GetMethod("Select", Instance, null, new[] { typeof(bool), typeof(bool) }, null);
        select.Invoke(field, new object[] { directed, forward });
    }

    private static void Expect(bool condition, string detail)
    {
        if (!condition) throw new InvalidOperationException(detail);
    }

    private void Start(string text, int start, int length = 0)
    {
        input.Text = text;
        input.Select(start, length);
    }

    private void Press(Keys key, Control through = null, bool expected = true)
    {
        var control = through ?? input;
        var message = Message.Create(control.Handle, 0x0100, (IntPtr)(key & Keys.KeyCode), IntPtr.Zero);
        var method = control.GetType().GetMethod("ProcessCmdKey", Instance);
        var handled = (bool)method.Invoke(control, new object[] { message, key });
        Expect(handled == expected, key + " returned " + handled);
    }

    private void PressButton(string text)
    {
        var button = Panel.Controls.OfType<Button>().Single(b => b.Text.Replace("&", "") == text);
        Expect(button.Enabled, text + " disabled");
        typeof(Button).GetMethod("OnClick", Instance).Invoke(button, new object[] { EventArgs.Empty });
    }

    private void ExpectPanel(bool open)
    {
        var actual = (bool)Panel.GetType().GetProperty("IsOpen", Instance).GetValue(Panel, null);
        Expect(actual == open, "Panel open: " + actual);
        Expect(!input.HideSelection, "Unexpected selection visibility");
        Expect(window.DialogResult == DialogResult.None, "Editor closed");
    }

    private void ExpectMode(bool structure)
    {
        ExpectPanel(true);
        var mode = Panel.Controls.OfType<RadioButton>().Single(r => r.Checked);
        Expect(mode.Text == (structure ? "LaTeX structure" : "Text"), "Mode: " + mode.Text);
        Expect(Panel.Controls.OfType<CheckBox>().Single().Enabled != structure, "Unexpected Match case state");
    }

    private void ExpectFocus(Control target)
    {
        Expect(window.ActiveControl == target || (window.ActiveControl == Panel && Panel.ActiveControl == target),
            "Expected focus in " + target.GetType().Name);
    }

    private void ExpectMessage(string text)
    {
        var message = Panel.Controls.OfType<Label>().Single(l => l.Text != "Find what" && l.Text != "Replace with");
        Expect(message.Text == text, "Unexpected message: " + message.Text);
    }

    private void ExpectFind(string text)
    {
        ExpectFocus(FindBox);
        Expect(FindBox.Text == text && FindBox.SelectedText == text, "Expected selected find text " + text);
    }

    private void StartReplacement()
    {
        Start("ab ab", 5);
        Press(TextFind);
        FindBox.Text = "ab";
        ReplaceBox.Text = "old";
        Press(Keys.Escape, FindBox);
        input.Select(0, 2);
        Press(TextFind);
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowLong(IntPtr window, int index);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wParam, IntPtr lParam);

    [StructLayout(LayoutKind.Explicit, Size = 116)]
    private struct CHARFORMAT2W
    {
        [FieldOffset(0)] public int cbSize;
        [FieldOffset(8)] public int dwEffects;
        [FieldOffset(112)] public byte bUnderlineType;
        [FieldOffset(115)] public byte bUnderlineColor;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wParam, ref CHARFORMAT2W format);

    private void ExpectUnderlines(int start = 0, int length = 0, int color = 0)
    {
        const int EM_GETCHARFORMAT = 0x0400 + 58, SCF_SELECTION = 1, CFE_UNDERLINE = 4;
        var savedStart = input.SelectionStart;
        var savedLength = input.SelectionLength;
        for (int i = 0; i < input.TextLength; i++)
        {
            input.Select(i, 1);
            var format = new CHARFORMAT2W { cbSize = Marshal.SizeOf(typeof(CHARFORMAT2W)) };
            Expect(SendMessage(input.Handle, EM_GETCHARFORMAT, (IntPtr)SCF_SELECTION, ref format) != IntPtr.Zero,
                "Could not read format at " + i);
            bool marked = i >= start && i < start + length;
            // RichEdit can report the default type (single) even when the underline effect is off.
            int type = (format.dwEffects & CFE_UNDERLINE) == 0 ? 0 : format.bUnderlineType;
            Expect(type == (marked ? 8 : 0) && (!marked || format.bUnderlineColor == color),
                "Character " + i + ": underline " + type + ", color " + format.bUnderlineColor);
        }
        input.Select(savedStart, savedLength);
    }

    // Read the insertion result before any selection change or posted refresh can affect the formatting.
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
        int Hidden { get; set; }
        int Engrave { get; set; }
        int Italic { get; set; }
        float Kerning { get; set; }
        int LanguageID { get; set; }
        string Name { get; set; }
        int Outline { get; set; }
        float Position { get; set; }
        int Protected { get; set; }
        int Shadow { get; set; }
        float Size { get; set; }
        int SmallCaps { get; set; }
        float Spacing { get; set; }
        int StrikeThrough { get; set; }
        int Subscript { get; set; }
        int Superscript { get; set; }
        int Underline { get; set; }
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

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wParam, out IntPtr pointer);

    private ITextDocument Document()
    {
        const int EM_GETOLEINTERFACE = 0x0400 + 60;
        IntPtr pointer;
        SendMessage(input.Handle, EM_GETOLEINTERFACE, IntPtr.Zero, out pointer);
        Expect(pointer != IntPtr.Zero, "No RichEdit OLE interface");
        try { return (ITextDocument)Marshal.GetObjectForIUnknown(pointer); }
        finally { Marshal.Release(pointer); }
    }

    // TOM returns only the type. EM_GETCHARFORMAT checks the color after the live check.
    private static int UnderlineType(ITextDocument document, int index)
    {
        var range = document.Range(index, index + 1);
        try
        {
            var font = range.Font;
            try { return font.Underline; }
            finally { Marshal.ReleaseComObject(font); }
        }
        finally { Marshal.ReleaseComObject(range); }
    }

    private void ExpectCommaBeforeRefresh()
    {
        var document = Document();
        try
        {
            for (int i = 0; i <= 6; i++)
            {
                int underline = UnderlineType(document, i);
                Expect(underline == (i == 6 ? 0 : 8), "Character " + i + ": underline " + underline);
            }
        }
        finally { Marshal.ReleaseComObject(document); }
    }

    private void TypeText(string text)
    {
        const int WM_CHAR = 0x0102;
        foreach (char character in text)
            SendMessage(input.Handle, WM_CHAR, (IntPtr)character, (IntPtr)1);
    }

    private void TypeAndCheck(string text, int start = 0, int length = 0, int color = 0)
    {
        TypeText(text);
        Expect(input.Text == text, "Typed: " + input.Text);
        WaitForStatusChange();
        ExpectUnderlines(start, length, color);
    }

    private void WaitForSameError()
    {
        // The status text stays the same. The hand cursor returns only when the current error is ready.
        var previous = status.Text;
        Expect(previous.Length != 0 && status.Cursor == Cursors.Default, "Expected a pending check");
        var watch = Stopwatch.StartNew();
        while (status.Cursor != Cursors.Hand && watch.ElapsedMilliseconds < 5000)
        {
            Application.DoEvents();
            Thread.Sleep(10);
        }
        Expect(status.Cursor == Cursors.Hand, "Timed out waiting for the current error");
        ExpectStatus(previous);
    }

    private ListBox List { get { return window.Controls.OfType<ListBox>().Single(); } }

    private bool ListShown
    {
        get
        {
            // Control.Visible is false for every child of a hidden form. Check the child's own WS_VISIBLE.
            const int GWL_STYLE = -16, WS_VISIBLE = 0x10000000;
            return List.IsHandleCreated && (GetWindowLong(List.Handle, GWL_STYLE) & WS_VISIBLE) != 0;
        }
    }

    private void CheckCompletion(string id, Action test, LatexMacros macros = null)
    {
        Check(id, () =>
        {
            // Raise Load without showing the window. Wait for the worker's result on the UI thread.
            typeof(Form).GetMethod("OnLoad", Instance).Invoke(window, new object[] { EventArgs.Empty });
            Start(@"\al", 3);
            var watch = Stopwatch.StartNew();
            while (!ListShown && watch.ElapsedMilliseconds < 10000)
            {
                Application.DoEvents();
                Thread.Sleep(10);
            }
            Expect(ListShown, "Timed out waiting for completion");
            Start("", 0);
            Expect(!ListShown, "List still shown after clearing input");
            test();
        }, macros: macros);
    }

    private void StartCommand()
    {
        Start(@"\al", 3);
        Expect(ListShown, "List hidden");
        Expect(List.Items.Cast<string>().SequenceEqual(new[] { "aleph", "alpha" }), "Unexpected commands");
        Expect(List.SelectedIndex == 0, "Expected aleph selected");
        Expect(!List.TabStop && List.Font.Equals(input.Font), "List tab stop or font");
        ExpectFocus(input);
    }

    private void ExpectInsideInput()
    {
        Expect(ListShown, "List hidden");
        var client = input.RectangleToScreen(input.ClientRectangle);
        var bounds = window.RectangleToScreen(List.Bounds);
        Expect(client.Contains(bounds), "List " + bounds + " outside " + client);
    }

    public int Run()
    {
        Check("W1", () =>
        {
            const string text = @"\frac{a}{b";
            // Verbatim pieces keep single backslashes, which the local-path hook does not read as a UNC path.
            const string message = "Line 1, character 11: Unbalanced brackets ({ } / " + @"\begin" + "\u2026" + @"\end / \left"
                + "\u2026" + @"\right).";
            SetAndWait(text, message);
            input.Select(0, 0);
            if (status.Cursor != Cursors.Hand) throw new InvalidOperationException("Expected hand cursor");
            Click();
            ExpectSelection("Click", 10, 0);
            ExpectStatus(message);
            if (input.Text != text) throw new InvalidOperationException("Text changed to " + input.Text);
        });
        Check("W2", () =>
        {
            SetAndWait("a\n\\alpah b", @"Line 2, character 1: Unsupported command: \alpah (did you mean \alpha?) (a correction is offered when inserting)");
            input.Select(0, 3);
            Click();
            ExpectSelection("Click", 2, 0);
        });
        Check("W3", () =>
        {
            SetAndWait("x^", MissingArgument);
            input.Select(0, 0);
            PressF8(true);
            ExpectSelection("F8", 2, 0);
        });
        Check("W4", () =>
        {
            SetAndWait("a\n\\color{blah}{x}", "Line 2, character 1: Unsupported color specification: {blah} "
                + "(a replacement is offered when inserting)");
            input.Select(0, 0);
            Click();
            ExpectSelection("Click", 2, 0);
        });
        Check("W5", () =>
        {
            SetAndWait("x^", MissingArgument);
            input.Select(2, 0);
            input.SelectedText = "2";
            input.Select(0, 0);
            ExpectNoJump("x^2", MissingArgument, 0);
        });
        Check("W6", () =>
        {
            input.Text = "x^2";
            Pump();
            input.Select(1, 0);
            ExpectNoJump("x^2", "", 1);
        });
        Check("W7", () =>
        {
            ExpectNoJump("", "These items of editor.json were not used: x", input.SelectionStart, input.SelectionLength);
        }, EditorAppearanceSettings.Parse("{\"x\": 1}"));
        Check("W8", () =>
        {
            SetAndWait("x^", MissingArgument);
            SetAndWait("x^2", "");
            input.Select(1, 0);
            ExpectNoJump("x^2", "", 1);
        });
        Check("W9", () =>
        {
            SetAndWait("x^", MissingArgument);
            input.Text = "";
            Pump();
            ExpectNoJump("", "", 0);
        });
        Check("W10", () =>
        {
            SetAndWait("x^", MissingArgument);
            // Restore the checked text without letting the next check run.
            input.Select(2, 0);
            input.SelectedText = "2";
            input.Select(2, 1);
            input.SelectedText = "";
            input.Select(0, 0);
            ExpectNoJump("x^", MissingArgument, 0);
        });

        Check("W11", () =>
        {
            Start("x+y", 0, 1);
            Press(TextFind);
            ExpectMode(false);
            Expect(FindBox.Text == "x", "Find text: " + FindBox.Text);
            ExpectFocus(ReplaceBox);
        });
        Check("W12", () =>
        {
            Start("x+y", 0);
            Press(StructureFind);
            ExpectMode(true);
        });
        Check("W13", () =>
        {
            Start("ab", 2);
            Press(TextFind);
            ExpectFocus(FindBox);
            Press(Keys.Escape, FindBox);
            ExpectPanel(false);
            ExpectFocus(input);
            ExpectSelection("Esc", 2, 0);
        });
        Check("W14", () =>
        {
            Start("ab", 2);
            Press(TextFind);
            input.Select();
            Press(Keys.Escape);
            ExpectPanel(false);
        });
        Check("W15", () =>
        {
            Start("", 0);
            Press(Keys.Escape, input, false);
            ExpectPanel(false);
            Expect(window.CancelButton is Button && ((Button)window.CancelButton).Text == "Close", "Cancel button");
        });
        Check("W16", () =>
        {
            Start("a+a+a", 0);
            Press(TextFind);
            FindBox.Text = "a";
            foreach (var start in new[] { 0, 2, 4, 0 })
            {
                PressButton("Find next");
                ExpectSelection("Find next", start, 1);
            }
            ExpectMessage("Search continued from the start");
        });
        Check("W17", () =>
        {
            Start("a+a+a", 5);
            Press(TextFind);
            FindBox.Text = "a";
            PressButton("Find previous");
            ExpectSelection("Find previous", 4, 1);
            PressButton("Find previous");
            ExpectSelection("Find previous", 2, 1);
        });
        Check("W18", () =>
        {
            Start("a+a+a", 0);
            Press(TextFind);
            FindBox.Text = "a";
            ReplaceBox.Text = "b";
            PressButton("Replace all");
            Expect(input.Text == "b+b+b", input.Text);
            ExpectSelection("Replace all", 5, 0);
            ExpectMessage("Replaced 3");
            input.Undo();
            Expect(input.Text == "a+a+a", "Undo: " + input.Text);
        });
        Check("W19", () =>
        {
            Start("x_1 yy_2", 0);
            Press(StructureFind);
            FindBox.Text = "y";
            ReplaceBox.Text = "";
            PressButton("Replace all");
            Expect(input.Text == "x_1 y_2", input.Text);
            ExpectMessage("Replaced 1 (1 not replaced: they would change how the text around them is read)");
        });
        Check("W20", () =>
        {
            Start("x^", 0);
            Press(StructureFind);
            FindBox.Text = "x";
            PressButton("Find next");
            ExpectMessage("The text cannot be read as LaTeX, so it cannot be searched by structure (line 1, character 3)");
            ExpectSelection("Failure", 0, 0);
        });
        Check("W21", () =>
        {
            Start("a+a+a", 2);
            Press(TextFind);
            FindBox.Text = "a";
            Press(Keys.Escape, FindBox);
            Press(Keys.F3);
            ExpectSelection("F3", 2, 1);
            ExpectPanel(false);
            input.Select(5, 0);
            Press(Keys.F3);
            ExpectSelection("F3 wrapped", 0, 1);
            ExpectPanel(false);
            ExpectMessage("");
        });
        Check("W22", () =>
        {
            Start("", 0);
            Press(TextFind);
            FindBox.Text = "q";
            Press(Keys.Escape, FindBox);
            Press(StructureFind);
            ExpectMode(true);
            Expect(FindBox.Text == "q", "Find text lost");
        });
        Check("W23", () =>
        {
            Start("a", 0);
            Press(TextFind);
            FindBox.Text = "b";
            Press(Keys.Escape, FindBox);
            Press(Keys.F3);
            ExpectPanel(true);
            ExpectMessage("Not found");
            ExpectFocus(input);
            ExpectSelection("F3", 0, 0);
        });
        Check("W24", () =>
        {
            Start("x_{i}", 0);
            Press(StructureFind);
            FindBox.Text = "x_i";
            Press(Keys.Enter, FindBox);
            ExpectSelection("Enter", 0, 5);
            ExpectFocus(FindBox);
            Press(StructureFind, FindBox);
            ExpectFind("x_i");
            ExpectMode(true);
            input.Select();
            Press(TextFind);
            Expect(FindBox.Text == "x_{i}", "Find text: " + FindBox.Text);
            ExpectMode(false);
            ExpectFocus(ReplaceBox);
        });
        Check("W25", () =>
        {
            Start("x_1 y_2+y", 0);
            Press(StructureFind);
            FindBox.Text = "y";
            ReplaceBox.Text = "";
            PressButton("Find next");
            ExpectSelection("Find next", 4, 1);
            PressButton("Replace");
            Expect(input.Text == "x_1 y_2+y", input.Text);
            ExpectSelection("Replace", 8, 1);
            ExpectMessage("Not replaced: it would change how the text around it is read");
        });
        Check("W26", () =>
        {
            Start("x", 0);
            Press(TextFind);
            FindBox.Text = "ab";
            Press(TextFind, FindBox);
            ExpectMode(false);
            ExpectFind("ab");
        });
        Check("W27", () =>
        {
            Start("", 0);
            input.SelectedText = "ab";
            var handle = input.Handle;
            ExpectPanel(false);
            foreach (var key in new[] { TextFind, StructureFind })
            {
                Press(key);
                ExpectPanel(true);
                Expect(input.Handle == handle, "Editor handle changed on opening find");
                Press(Keys.Escape, FindBox);
                ExpectPanel(false);
                Expect(input.Handle == handle, "Editor handle changed on closing find");
            }
            Expect(input.CanUndo, "Undo history lost");
            input.Undo();
            Expect(input.Text == "", "Undo: " + input.Text);
        });

        Check("W28", () =>
        {
            Expect(input.Text == "x_i  + y", "Initial text: " + input.Text);
            ExpectStatus(RestoredNotice);
            Pump();
            ExpectStatus(RestoredNotice);
            input.Select(input.TextLength, 0);
            input.SelectedText = "z";
            ExpectStatus("");
            Pump();
            ExpectStatus("");
        }, initialText: "x_i  + y", restored: true);
        Check("W29", () =>
        {
            ExpectStatus("");
            Pump();
            ExpectStatus("");
        }, initialText: "x", restored: false);
        Check("W30", () =>
        {
            const string ignored = "These items of editor.json were not used: x";
            ExpectStatus(ignored);
            Pump();
            ExpectStatus(ignored);
        }, EditorAppearanceSettings.Parse("{\"x\": 1}"), "x", true);
        Check("W31", () =>
        {
            ExpectStatus(RestoredNotice);
            SetAndWait("x^", MissingArgument);
        }, initialText: "x_i  + y", restored: true);

        Check("W32", () =>
        {
            Press(TextFind);
            var field = ReplaceBox;
            field.Text = "replacement";
            field.Select(3, 0);
            SelectField(field, true, true);
            Expect(Panel.ActiveControl == field, "Expected the replace field to be active");
            Expect(field.SelectionStart == 0 && field.SelectionLength == 11, "Tab should select the entire replacement");
        });
        Check("W33", () =>
        {
            Press(TextFind);
            var field = ReplaceBox;
            field.Text = "replacement";
            field.Select(3, 0);
            SelectField(field, false, false);
            Expect(field.SelectionStart == 3 && field.SelectionLength == 0, "Undirected selection should preserve the caret");
        });
        Check("W34", () =>
        {
            Press(TextFind);
            var field = FindBox;
            field.Text = "find text";
            field.Select(2, 0);
            SelectField(field, true, false);
            Expect(field.SelectionStart == 0 && field.SelectionLength == 9, "Shift+Tab should select the entire find text");
        });
        Check("W35", () =>
        {
            SetAndWait(@"\begin{matrx}a\end{matrx}", "Line 1, character 1: Unsupported environment: matrx (did you mean matrix?) (a correction is offered when inserting)");
        });
        Check("W36", () =>
        {
            SetAndWait(@"\foo", @"Line 1, character 1: Unsupported command: \foo");
        });

        Check("W37", () =>
        {
            StartReplacement();
            ExpectFocus(ReplaceBox);
            Expect(FindBox.Text == "ab", "Find text: " + FindBox.Text);
            Expect(ReplaceBox.Text == "old" && ReplaceBox.SelectedText == "old", "Expected selected replacement old");
            ExpectSelection("Ctrl+H", 0, 2);
        });
        Check("W38", () =>
        {
            StartReplacement();
            ExpectFocus(ReplaceBox);
            ReplaceBox.SelectedText = "cd";
            Press(Keys.Enter, ReplaceBox);
            Expect(input.Text == "cd ab", "After Enter: " + input.Text);
            ExpectSelection("Enter", 3, 2);
            ExpectFocus(ReplaceBox);
        });
        Check("W39", () =>
        {
            FindBox.Text = "keep";
            Start("a\nb", 0, 3);
            Press(StructureFind);
            ExpectFind("keep");
        });
        Check("W40", () =>
        {
            Start("x+y", 2, 1);
            Press(StructureFind);
            ExpectMode(true);
            Expect(FindBox.Text == "y", "Find text: " + FindBox.Text);
            ExpectFocus(ReplaceBox);
        });

        CheckCompletion("W41", StartCommand);
        CheckCompletion("W42", () =>
        {
            StartCommand();
            Press(Keys.Down);
            Expect(List.SelectedIndex == 1, "Expected alpha selected");
            Press(Keys.Tab);
            Expect(input.Text == @"\alpha", input.Text);
            ExpectSelection("Tab", 6, 0);
            Expect(!ListShown, "List still shown after Tab");
            input.Undo();
            Expect(input.Text == @"\al", "Undo: " + input.Text);
        });
        CheckCompletion("W43", () =>
        {
            StartCommand();
            Press(Keys.Enter);
            Expect(input.Text == @"\aleph", input.Text);
            ExpectSelection("Enter", 6, 0);
        });
        CheckCompletion("W44", () =>
        {
            StartCommand();
            Press(Keys.Escape);
            Expect(!ListShown, "List still shown after Esc");
            Expect(window.DialogResult == DialogResult.None && !window.IsDisposed, "Editor closed");
            Expect(input.Text == @"\al", input.Text);
        });
        CheckCompletion("W45", () =>
        {
            Start(@"\begin{ma}", 9);
            Expect(ListShown, "Environment list hidden");
            Press(Keys.Tab);
            Expect(input.Text == @"\begin{matrix}\end{matrix}", input.Text);
            ExpectSelection("Tab", 14, 0);
            input.Undo();
            Expect(input.Text == @"\begin{ma}", "Undo: " + input.Text);
        });
        CheckCompletion("W46", () =>
        {
            Start(@"\sin", 4);
            Expect(!ListShown, "List shown for a complete command");
            Press(Keys.Enter);
            Expect(input.Text == @"\sin" + "\n", input.Text);
            Expect(!ListShown, "List shown after Enter");
        });
        CheckCompletion("W47", () =>
        {
            StartCommand();
            Press(TextFind);
            ExpectFocus(FindBox);
            Expect(!ListShown, "List still shown in find panel");
        });
        CheckCompletion("W48", () =>
        {
            Start(@"  \al", 5);
            Expect(ListShown, "List hidden before Shift+Tab");
            Press(Keys.Shift | Keys.Tab);
            Expect(input.Text == @"\al", input.Text);
            ExpectSelection("Shift+Tab", 3, 0);
            Expect(ListShown && (string)List.SelectedItem == "aleph", "List hidden after Shift+Tab");
        });
        CheckCompletion("W49", () =>
        {
            input.Dock = DockStyle.None;
            input.ClientSize = new Size(input.ClientSize.Width, 4 * input.Font.Height);
            Start(@"\a", 2);
            ExpectInsideInput();
            Expect(List.Items.Count > 8, "Expected more than eight commands");
            var rows = List.ClientSize.Height / List.ItemHeight;
            Expect(rows > 0 && rows < 8 && List.ClientSize.Height % List.ItemHeight == 0, "Visible rows: " + rows);
        });
        var longName = "zz" + new string('q', 78);
        CheckCompletion("W50", () =>
        {
            input.Dock = DockStyle.None;
            input.ClientSize = new Size(200, input.ClientSize.Height);
            Start(@"\zz", 3);
            ExpectInsideInput();
            Expect(List.Items.Count == 1 && (string)List.SelectedItem == longName, "Unexpected macro name");
            Expect(List.Width <= input.ClientSize.Width && !List.HorizontalScrollbar, "List too wide");
        }, LatexMacros.Parse(@"\newcommand\" + longName + "{x}"));

        CheckCompletion("Click", () =>
        {
            StartCommand();
            var row = List.GetItemRectangle(1);
            const int WM_LBUTTONDOWN = 0x0201, WM_LBUTTONUP = 0x0202;
            var point = (IntPtr)(((row.Top + row.Height / 2) << 16) | (row.Width / 2));
            SendMessage(List.Handle, WM_LBUTTONDOWN, (IntPtr)1, point);
            SendMessage(List.Handle, WM_LBUTTONUP, IntPtr.Zero, point);
            ExpectFocus(input);
            Expect(input.Text == @"\alpha" && !ListShown, input.Text);
            input.SelectedText = "x";
            Expect(input.Text == @"\alphax", input.Text);
        });
        CheckCompletion("Navigation", () =>
        {
            StartCommand();
            Press(Keys.Up);
            Expect(List.SelectedIndex == 0, "Up wrapped");
            Press(Keys.Down);
            Press(Keys.Down);
            Expect(List.SelectedIndex == 1, "Down wrapped");
            Press(Keys.Up);
            Expect(List.SelectedIndex == 0, "Up did not move");
            input.Select(1, 0);
            Expect(!ListShown, "List shown before a letter");
            input.Select(3, 0);
            Expect(ListShown, "List hidden after moving back");
            window.Width += 10;
            Expect(!ListShown, "List still shown after resize");
        });
        CheckCompletion("Above", () =>
        {
            input.Dock = DockStyle.None;
            input.ClientSize = new Size(input.ClientSize.Width, 4 * input.Font.Height);
            Start("\n\n\n" + @"\al", 6);
            ExpectInsideInput();
            var start = input.PointToScreen(input.GetPositionFromCharIndex(4));
            var bounds = window.RectangleToScreen(List.Bounds);
            Expect(bounds.Left == start.X && bounds.Bottom == start.Y, "List should be above the caret line");
        });

        const string typo = @"\alhpa + x";
        Check("W51", () => TypeAndCheck(typo, 0, 6, 6));
        Check("W52", () => TypeAndCheck(@"\color{blah}{x}", 0, 6, 2));
        Check("W53", () => TypeAndCheck(@"\sqrt[\uproot{2}3]{x}", 6, 7, 2));
        Check("W54", () => TypeAndCheck("x^"));
        Check("W55", () =>
        {
            TypeAndCheck(typo, 0, 6, 6);
            TypeText("y");
            Application.DoEvents();
            Expect(input.Text == typo + "y", "Typed: " + input.Text);
            ExpectUnderlines();
            WaitForSameError();
            ExpectUnderlines(0, 6, 6);
        });
        Check("W56", () =>
        {
            TypeAndCheck(typo, 0, 6, 6);
            input.Select(6, 0);
            TypeText(",");
            Expect(input.Text == @"\alhpa, + x", "Typed: " + input.Text);
            ExpectCommaBeforeRefresh();
            Application.DoEvents();
            ExpectUnderlines();
            WaitForSameError();
            ExpectUnderlines(0, 6, 6);
        });
        Check("W57", () =>
        {
            TypeAndCheck(typo, 0, 6, 6);
            TypeText("y");
            Expect(input.Text == typo + "y", "Typed: " + input.Text);
            WaitForSameError();
            input.Undo();
            Expect(input.Text == typo, "Undo: " + input.Text);
            WaitForSameError();
            ExpectUnderlines(0, 6, 6);
        });
        Check("W58", () =>
        {
            TypeAndCheck(typo, 0, 6, 6);
            input.SelectAll();
            TypeText(@"\alpha + x");
            Expect(input.Text == @"\alpha + x", "Typed: " + input.Text);
            WaitForStatusChange();
            ExpectStatus("");
            ExpectUnderlines();
        });
        Check("W59", () => TypeAndCheck(typo, 0, 6, 11),
            EditorAppearanceSettings.Parse(@"{""errorUnderline"": ""green""}"));
        Check("W60", () =>
        {
            SetAndWait(@"\displaystyle", "Line 1, character 1: This LaTeX gives an empty equation.");
            input.Select(13, 0);
            Expect(status.Cursor == Cursors.Hand, "Expected hand cursor");
            Click();
            ExpectSelection("Click", 0, 0);
        });
        Check("W61", () => TypeAndCheck(@"\displaystyle", 0, 13, 6));
        Check("W62", () => SetAndWait(@"$\displaystlye$",
            @"Line 1, character 2: Unsupported command: \displaystlye (did you mean \displaystyle?)"));

        Console.WriteLine("{0} passed, {1} failed", passed, failed);
        return failed == 0 ? 0 : 1;
    }
}
'@
exit [EditorCheckDesktop]::Run((Join-Path $directory 'CorrectEqn.dll'), $TimeoutSeconds, $SimulateHang)
