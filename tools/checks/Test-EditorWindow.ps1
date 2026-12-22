# Exercise the built editor window without showing it, starting Word or using the clipboard.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Debug', 'Release')]
    [string] $Configuration
)

$ErrorActionPreference = 'Stop'
$directory = Join-Path $PSScriptRoot "../../CorrectEqn/bin/$Configuration"
$core = [Reflection.Assembly]::LoadFrom((Join-Path $directory 'CorrectEqn.Core.dll'))
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing, System.Core, $core.Location -TypeDefinition @'
using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using System;
using System.Diagnostics;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

public sealed class EditorWindowCheck
{
    private const string MissingArgument = "Line 1, character 3: Missing argument: ^";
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

    private void Check(string id, Action test, EditorAppearanceSettings settings = null)
    {
        Exception error = null;
        ThreadExceptionEventHandler capture = (sender, e) => error = e.Exception;
        Application.ThreadException += capture;
        try
        {
            var appearance = fromSettings.Invoke(null, new object[] { settings ?? EditorAppearanceSettings.Empty });
            var conditions = Activator.CreateInstance(conditionsType, Instance, null, new object[] { false, LatexMacros.Empty }, null);
            window = (Form)Activator.CreateInstance(windowType, Instance, null, new object[] { null, appearance, conditions, null }, null);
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
        var previous = status.Text;
        input.Text = text;
        var watch = Stopwatch.StartNew();
        while (status.Text == previous && watch.ElapsedMilliseconds < 5000)
        {
            Application.DoEvents();
            Thread.Sleep(10);
        }
        if (status.Text == previous) throw new TimeoutException("Status did not change from '" + previous + "'");
        ExpectStatus(expected);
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
            SetAndWait("a\n\\alpah b", @"Line 2, character 1: Unsupported command: \alpah");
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

        Console.WriteLine("{0} passed, {1} failed", passed, failed);
        return failed == 0 ? 0 : 1;
    }
}
'@
$check = [EditorWindowCheck]::new((Join-Path $directory 'CorrectEqn.dll'))
exit $check.Run()
