using System;
using System.Collections.Generic;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

// Drives the editor text box of one build with action scripts and reports, after every step,
// the text and selection normalized to "\n" line breaks (positions counted on the normalized text).
public static class EditorDiff
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);

    private static Type boxType;
    private static MethodInfo cmdKey;

    public static string Load(string path)
    {
        boxType = Assembly.LoadFrom(path).GetType("CorrectEqn.Commands.LatexEditorCommand+LatexTextBox", true);
        cmdKey = boxType.GetMethod("ProcessCmdKey", BindingFlags.Instance | BindingFlags.NonPublic);
        return boxType.BaseType.Name;
    }

    private static string Esc(string s) { return s.Replace("\r", "\\r").Replace("\n", "\\n"); }

    private static int NormPos(string raw, int pos)
    {
        var n = 0;
        for (var i = 0; i < pos && i < raw.Length; i++) if (!(raw[i] == '\r' && i + 1 < raw.Length && raw[i + 1] == '\n')) n++;
        return n;
    }

    private static int RawPos(string raw, int norm)
    {
        var n = 0;
        for (var i = 0; i <= raw.Length; i++)
        {
            if (n == norm) return i;
            if (i < raw.Length && !(raw[i] == '\r' && i + 1 < raw.Length && raw[i + 1] == '\n')) n++;
        }
        return raw.Length;
    }

    public static string State(TextBoxBase b)
    {
        var raw = b.Text;
        var norm = raw.Replace("\r\n", "\n").Replace("\r", "\n");
        var s = NormPos(raw, b.SelectionStart);
        var e = NormPos(raw, b.SelectionStart + b.SelectionLength);
        return string.Format("[{0}] sel={1},{2}", Esc(norm), s, e - s);
    }

    public static string Raw(TextBoxBase b)
    {
        return string.Format("raw[{0}] len={1} rawSel={2},{3} canUndo={4}", Esc(b.Text), b.TextLength, b.SelectionStart, b.SelectionLength, b.CanUndo);
    }

    // Script: steps separated by '|':  t:<text> type (WM_CHAR; \b backspace) ; k:Enter|Tab|ShiftTab ;
    // set:<text with \n> Text setter (\n becomes \r\n) ; sel:<start>,<len> normalized positions ; end ; u undo ; ca select all (Ctrl+A path)
    public static string[] Run(string script)
    {
        var log = new List<string>();
        using (var b = (TextBoxBase)Activator.CreateInstance(boxType, true))
        {
            b.CreateControl(); var h = b.Handle;
            foreach (var step in script.Split('|'))
            {
                var colon = step.IndexOf(':');
                var op = colon < 0 ? step : step.Substring(0, colon);
                var arg = colon < 0 ? "" : step.Substring(colon + 1).Replace("\\n", "\n").Replace("<BS>", "\b");
                try
                {
                    switch (op)
                    {
                        case "t": foreach (var c in arg) SendMessage(b.Handle, 0x0102, (IntPtr)c, (IntPtr)1); break;
                        case "k":
                            var keys = arg == "Enter" ? Keys.Enter : arg == "Tab" ? Keys.Tab : Keys.Shift | Keys.Tab;
                            var m = Message.Create(b.Handle, 0x0100, (IntPtr)(int)(keys & Keys.KeyCode), IntPtr.Zero);
                            cmdKey.Invoke(b, new object[] { m, keys });
                            break;
                        case "set": b.Text = arg.Replace("\n", "\r\n"); break;
                        case "sel":
                            var p = arg.Split(',');
                            var raw = b.Text;
                            var rs = RawPos(raw, int.Parse(p[0]));
                            var re = RawPos(raw, int.Parse(p[0]) + int.Parse(p[1]));
                            b.Select(rs, re - rs); break;
                        case "end": b.Select(b.TextLength, 0); break;
                        case "u": b.Undo(); break;
                        case "r": ((RichTextBox)b).Redo(); break;
                        case "kz": { var keys2 = Keys.Control | Keys.Shift | Keys.Z; var m2 = Message.Create(b.Handle, 0x0100, (IntPtr)(int)Keys.Z, IntPtr.Zero); log.Add("  ProcessCmdKey returned " + cmdKey.Invoke(b, new object[] { m2, keys2 })); break; }
                        default: throw new ArgumentException(op);
                    }
                    log.Add(string.Format("{0,-22} {1}   {2}", Esc(step), State(b), Raw(b)));
                }
                catch (Exception ex)
                {
                    log.Add(string.Format("{0,-22} EXCEPTION {1}", Esc(step), ex.GetBaseException().Message));
                }
            }
        }
        return log.ToArray();
    }
}
