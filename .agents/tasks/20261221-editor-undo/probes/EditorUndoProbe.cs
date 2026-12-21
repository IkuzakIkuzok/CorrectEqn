using System;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

public static class EditorUndoProbe
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);
    private const int WM_CHAR = 0x0102;

    private static Type boxType;
    public static void Load(string path)
    {
        var a = Assembly.LoadFrom(path);
        boxType = a.GetType("CorrectEqn.Commands.LatexEditorCommand+LatexTextBox", true);
    }
    public static TextBox Create()
    {
        var tb = (TextBox)Activator.CreateInstance(boxType, true);
        tb.CreateControl(); var h = tb.Handle;
        return tb;
    }
    public static void Type(TextBox tb, string s) { foreach (var c in s) SendMessage(tb.Handle, WM_CHAR, (IntPtr)c, (IntPtr)1); }
    public static bool Key(TextBox tb, Keys k)
    {
        var m = Message.Create(tb.Handle, 0x0100, (IntPtr)(int)(k & Keys.KeyCode), IntPtr.Zero);
        var mi = boxType.GetMethod("ProcessCmdKey", BindingFlags.Instance | BindingFlags.NonPublic);
        var args = new object[] { m, k };
        return (bool)mi.Invoke(tb, args);
    }
    public static string State(TextBox tb)
    {
        return string.Format("[{0}] sel={1},{2} canUndo={3}", tb.Text.Replace("\r\n", "\\n"), tb.SelectionStart, tb.SelectionLength, tb.CanUndo);
    }
}
