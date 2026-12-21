# Exercise the built editor's undo buffer without starting Word or showing the control.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Debug', 'Release')]
    [string] $Configuration
)

$ErrorActionPreference = 'Stop'
$assemblyPath = Join-Path $PSScriptRoot "../../CorrectEqn/bin/$Configuration/CorrectEqn.dll"
Add-Type -AssemblyName System.Windows.Forms
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public sealed class EditorUndoCheck
{
    private const int WM_KEYDOWN = 0x0100;
    private const int WM_CHAR = 0x0102;
    private readonly Type editorType;
    private readonly MethodInfo processCmdKey;
    private int passed;
    private int failed;

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hwnd, int message, IntPtr wParam, IntPtr lParam);

    public EditorUndoCheck(string path)
    {
        editorType = Assembly.LoadFrom(path).GetType("CorrectEqn.Commands.LatexEditorCommand+LatexTextBox", true);
        processCmdKey = editorType.GetMethod("ProcessCmdKey", BindingFlags.NonPublic | BindingFlags.Instance);
    }

    private static void TypeText(TextBox box, string text)
    {
        foreach (char character in text)
            SendMessage(box.Handle, WM_CHAR, (IntPtr)character, (IntPtr)1);
    }

    private void Press(TextBox box, Keys keys)
    {
        var code = (IntPtr)(int)(keys & Keys.KeyCode);
        var message = Message.Create(box.Handle, WM_KEYDOWN, code, IntPtr.Zero);
        processCmdKey.Invoke(box, new object[] { message, keys });
    }

    private static string Quote(string text)
    {
        return "\"" + text.Replace("\r", @"\r").Replace("\n", @"\n") + "\"";
    }

    private static void Expect(string step, string expected, string actual)
    {
        if (expected != actual)
            throw new InvalidOperationException(step + " " + Quote(expected) + " / " + Quote(actual));
    }

    private void Check(string id, Action<TextBox> setup, string before, Action<TextBox> edit = null, string edited = null)
    {
        try
        {
            using (var box = (TextBox)Activator.CreateInstance(editorType, true))
            {
                box.CreateControl();
                setup(box);
                if (edit != null)
                {
                    Expect("before", before, box.Text);
                    edit(box);
                    Expect("edited", edited, box.Text);
                }
                box.Undo();
                Expect("undo", before, box.Text);
                if (edit != null)
                {
                    box.Undo();
                    Expect("redo", edited, box.Text);
                }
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

    public int Run()
    {
        Check("E1", b => { TypeText(b, "x+y"); b.Select(0, 3); }, "x+y",
            b => TypeText(b, "("), "(x+y)");
        Check("E2", b => { TypeText(b, "a+b+c"); b.Select(2, 1); }, "a+b+c",
            b => TypeText(b, "["), "a+[b]+c");
        Check("E3", b => { TypeText(b, "x+y"); b.Select(0, 3); }, "x+y",
            b => TypeText(b, "{"), "{x+y}");
        Check("E4", b => TypeText(b, @"\frac"), @"\frac",
            b => TypeText(b, "{"), @"\frac{}");
        Check("E5", b => TypeText(b, "a{"), "a{}",
            b => TypeText(b, "\b"), "a");
        Check("E6", b => TypeText(b, @"\begin{cases"), @"\begin{cases}",
            b => TypeText(b, "}"), @"\begin{cases}\end{cases}");
        Check("E7", b => TypeText(b, "  a"), "  a",
            b => Press(b, Keys.Enter), "  a\r\n  ");
        Check("E8", b => TypeText(b, @"\begin{cases}"), @"\begin{cases}\end{cases}",
            b => Press(b, Keys.Enter), @"\begin{cases}" + "\r\n  \r\n" + @"\end{cases}");
        Check("E9", b => TypeText(b, "ab"), "ab",
            b => Press(b, Keys.Tab), "ab  ");
        Check("E10", b => { b.Text = "a\r\nb"; b.Select(0, 4); }, "a\r\nb",
            b => Press(b, Keys.Tab), "  a\r\n  b");
        Check("E11", b => { b.Text = "  a"; b.Select(3, 0); }, "  a",
            b => Press(b, Keys.Shift | Keys.Tab), "a");
        Check("E12", b => { b.Text = @"\frac{a}{b}"; b.Select(11, 0); }, @"\frac{a}{b}");

        Console.WriteLine("{0} passed, {1} failed", passed, failed);
        return failed == 0 ? 0 : 1;
    }
}
'@
$check = [EditorUndoCheck]::new([IO.Path]::GetFullPath($assemblyPath))
exit $check.Run()
