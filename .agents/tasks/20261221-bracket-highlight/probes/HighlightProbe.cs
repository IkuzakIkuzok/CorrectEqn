// Runs inside Word through the test automation entry: opens a modeless window holding the add-in's LatexTextBox with
// a prototype bracket highlighter, so that the human can type with the IME (TSF inside Word) next to highlighted
// brackets. Every refresh is logged to a file.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace CorrectEqnProbe
{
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

    public static class Highlight
    {
        const int EM_CANUNDO = 0x00C6, EM_GETOLEINTERFACE = 0x0400 + 60, EM_CANREDO = 0x0400 + 85;
        const int EM_GETEVENTMASK = 0x0400 + 59, EM_SETEVENTMASK = 0x0400 + 69, ENM_CHANGE = 1;
        const int tomSuspend = -9999995, tomResume = -9999994, tomAutoColor = -9999997, Yellow = 0x00FFFF;

        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, out IntPtr l);

        static Form form;
        static RichTextBox box;
        static PropertyInfo composing;
        static ITextDocument doc;
        static Label status;
        static Timer retry;
        static string logPath;
        static bool busy, pending;
        static int refreshes, skips, textChangedInside, textChangedTotal;

        public static string Show(string log)
        {
            logPath = log;
            File.WriteAllText(logPath, "# " + DateTime.Now.ToString("s") + " HighlightProbe in Word" + Environment.NewLine);
            Type type = null;
            foreach (var assembly in AppDomain.CurrentDomain.GetAssemblies())
                if (assembly.GetName().Name == "CorrectEqn") type = assembly.GetType("CorrectEqn.Editor.LatexTextBox", true);
            if (type == null) throw new InvalidOperationException("CorrectEqn is not loaded.");
            composing = type.GetProperty("IsComposing", BindingFlags.NonPublic | BindingFlags.Instance);
            box = (RichTextBox)Activator.CreateInstance(type, true);
            box.Font = new Font("Consolas", 11, FontStyle.Regular, GraphicsUnit.Point, 0);
            box.Dock = DockStyle.Fill;
            status = new Label { Dock = DockStyle.Bottom, Height = 60, Font = new Font("Consolas", 9) };
            form = new Form { Text = "Bracket highlight probe (inside Word)", ClientSize = new Size(640, 300), StartPosition = FormStartPosition.CenterScreen, TopMost = true };
            form.Controls.Add(box);
            form.Controls.Add(status);
            retry = new Timer { Interval = 100 };
            retry.Tick += (s, e) => { retry.Stop(); Request("retry"); };
            box.TextChanged += (s, e) => { textChangedTotal++; if (busy) textChangedInside++; else Request("text"); };
            box.SelectionChanged += (s, e) => { if (!busy) Request("selection"); };
            form.FormClosed += (s, e) => { Write("closed"); retry.Dispose(); form = null; };
            form.Show();
            IntPtr p; SendMessage(box.Handle, EM_GETOLEINTERFACE, IntPtr.Zero, out p);
            doc = (ITextDocument)Marshal.GetObjectForIUnknown(p); Marshal.Release(p);
            box.Focus();
            Write("shown");
            return logPath;
        }

        public static bool IsOpen() { return form != null; }

        public static RichTextBox Box { get { return box; } }

        static void Request(string reason)
        {
            if (pending) return;
            pending = true;
            box.BeginInvoke(new Action(() => { pending = false; Refresh(reason); }));
        }

        static bool IsComposing() { return (bool)composing.GetValue(box, null); }

        static void Refresh(string reason)
        {
            if (busy || form == null) return;
            if (IsComposing()) { skips++; retry.Stop(); retry.Start(); return; }
            busy = true;
            var mask = (int)SendMessage(box.Handle, EM_GETEVENTMASK, IntPtr.Zero, IntPtr.Zero);
            SendMessage(box.Handle, EM_SETEVENTMASK, IntPtr.Zero, (IntPtr)(mask & ~ENM_CHANGE));
            doc.Undo(tomSuspend);
            string pair = "-";
            try
            {
                var text = box.Text;
                int start = box.SelectionStart, length = box.SelectionLength;
                if (text.Length > 0) doc.Range(0, text.Length).Font.BackColor = tomAutoColor;
                if (length == 0)
                {
                    var match = Match(text, start);
                    if (match != null)
                    {
                        doc.Range(match[0], match[0] + 1).Font.BackColor = Yellow;
                        doc.Range(match[1], match[1] + 1).Font.BackColor = Yellow;
                        pair = match[0] + "-" + match[1];
                    }
                    doc.Selection.Font.BackColor = tomAutoColor;
                }
                refreshes++;
            }
            finally
            {
                doc.Undo(tomResume);
                SendMessage(box.Handle, EM_SETEVENTMASK, IntPtr.Zero, (IntPtr)mask);
                busy = false;
            }
            var line = string.Format("{0} caret {1},{2} pair {3} | refreshes {4}, composing skips {5}, TextChanged total {6} (inside refresh {7}), canUndo {8}, canRedo {9}",
                reason, box.SelectionStart, box.SelectionLength, pair, refreshes, skips, textChangedTotal, textChangedInside,
                SendMessage(box.Handle, EM_CANUNDO, IntPtr.Zero, IntPtr.Zero) != IntPtr.Zero,
                SendMessage(box.Handle, EM_CANREDO, IntPtr.Zero, IntPtr.Zero) != IntPtr.Zero);
            status.Text = line + Environment.NewLine + "text: " + Backs();
            Write(line + " | " + Backs());
        }

        static string Backs()
        {
            var parts = new List<string>();
            var n = Math.Min(box.TextLength, 60);
            for (int i = 0; i < n; i++)
            {
                var r = doc.Range(i, i + 1);
                var t = r.Text == "\r" ? "¶" : r.Text;
                parts.Add(r.Font.BackColor == Yellow ? "[" + t + "]" : t);
            }
            return string.Join("", parts);
        }

        static bool Escaped(string text, int i)
        {
            int n = 0;
            while (i - 1 - n >= 0 && text[i - 1 - n] == '\\') n++;
            return n % 2 == 1;
        }

        // The bracket before the caret, else the one after it; () [] {} unescaped; % comments skipped.
        static int[] Match(string text, int caret)
        {
            foreach (var at in new[] { caret - 1, caret })
            {
                if (at < 0 || at >= text.Length) continue;
                var c = text[at];
                if ("()[]{}".IndexOf(c) < 0 || Escaped(text, at) || InComment(text, at)) continue;
                var other = Partner(text, at);
                if (other >= 0) return new[] { Math.Min(at, other), Math.Max(at, other) };
            }
            return null;
        }

        static bool InComment(string text, int at)
        {
            var lineStart = text.LastIndexOf('\n', Math.Max(0, at - 1)) + 1;
            if (at == 0) lineStart = 0;
            for (int i = lineStart; i < at; i++)
                if (text[i] == '%' && !Escaped(text, i)) return true;
            return false;
        }

        static int Partner(string text, int at)
        {
            const string open = "([{", close = ")]}";
            var c = text[at];
            var forward = open.IndexOf(c) >= 0;
            var mine = c;
            var partner = forward ? close[open.IndexOf(c)] : open[close.IndexOf(c)];
            var depth = 0;
            for (int i = at; forward ? i < text.Length : i >= 0; i += forward ? 1 : -1)
            {
                var d = text[i];
                if ((d != mine && d != partner) || Escaped(text, i) || InComment(text, i)) continue;
                depth += d == mine ? 1 : -1;
                if (depth == 0) return i;
            }
            return -1;
        }

        static void Write(string line)
        {
            File.AppendAllText(logPath, DateTime.Now.ToString("HH:mm:ss.fff") + " " + line + Environment.NewLine);
        }
    }
}
