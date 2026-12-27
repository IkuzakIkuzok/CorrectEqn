// Runs inside Word through the test automation entry: opens a modeless window holding the add-in's LatexTextBox with
// a prototype error underline (TOM ITextFont.Underline = tomWave | colour index << 8), so that the human can type with
// the IME (TSF inside Word) next to an underlined range. Every event is logged to a file.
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

    public static class Underline
    {
        const int EM_CANUNDO = 0x00C6, EM_GETOLEINTERFACE = 0x0400 + 60, EM_CANREDO = 0x0400 + 85;
        const int EM_GETEVENTMASK = 0x0400 + 59, EM_SETEVENTMASK = 0x0400 + 69, ENM_CHANGE = 1;
        const int tomSuspend = -9999995, tomResume = -9999994, tomNone = 0, tomWave = 8, Red = 6, Blue = 2;

        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, out IntPtr l);

        static Form form;
        static RichTextBox box;
        static PropertyInfo composing;
        static ITextDocument doc;
        static Label status;
        static Timer check;
        static string logPath;
        static MethodInfo read;
        static object emptyMacros;
        static bool busy;
        static int[] marked;
        static int checks, composingSkips, textChangedTotal, textChangedInside;

        public static string Show(string log)
        {
            logPath = log;
            File.WriteAllText(logPath, "# " + DateTime.Now.ToString("s") + " UnderlineProbe in Word" + Environment.NewLine);
            Type type = null, source = null, macros = null;
            foreach (var assembly in AppDomain.CurrentDomain.GetAssemblies())
            {
                if (assembly.GetName().Name == "CorrectEqn") type = assembly.GetType("CorrectEqn.Editor.LatexTextBox", true);
                if (assembly.GetName().Name == "CorrectEqn.Core")
                {
                    source = assembly.GetType("CorrectEqn.Core.EquationSource", true);
                    macros = assembly.GetType("CorrectEqn.Core.Latex.LatexMacros", true);
                }
            }
            if (type == null || source == null) throw new InvalidOperationException("CorrectEqn is not loaded.");
            read = source.GetMethod("Read", BindingFlags.Public | BindingFlags.Static);
            emptyMacros = macros.GetField("Empty", BindingFlags.Public | BindingFlags.Static) != null
                ? macros.GetField("Empty").GetValue(null) : macros.GetProperty("Empty").GetValue(null, null);
            composing = type.GetProperty("IsComposing", BindingFlags.NonPublic | BindingFlags.Instance);
            box = (RichTextBox)Activator.CreateInstance(type, true);
            box.Dock = DockStyle.Fill;
            status = new Label { Dock = DockStyle.Bottom, Height = 60, Font = new Font("Consolas", 9) };
            form = new Form { Text = "Error underline probe (inside Word)", ClientSize = new Size(640, 300), StartPosition = FormStartPosition.CenterScreen, TopMost = true };
            form.Controls.Add(box);
            form.Controls.Add(status);
            check = new Timer { Interval = 500 };
            check.Tick += (s, e) => { check.Stop(); Check(); };
            box.TextChanged += (s, e) =>
            {
                textChangedTotal++;
                if (busy) { textChangedInside++; return; }
                var wasComposing = IsComposing();
                if (!wasComposing) Clear("text");
                else Write("text while composing: left alone");
                check.Stop(); check.Start();
            };
            box.SelectionChanged += (s, e) => { if (!busy && !IsComposing()) Format(() => ResetInsertion(), "selection"); };
            form.FormClosed += (s, e) => { Write("closed"); check.Dispose(); form = null; };
            form.Show();
            IntPtr p; SendMessage(box.Handle, EM_GETOLEINTERFACE, IntPtr.Zero, out p);
            doc = (ITextDocument)Marshal.GetObjectForIUnknown(p); Marshal.Release(p);
            box.Focus();
            Write("shown");
            return logPath;
        }

        public static bool IsOpen() { return form != null; }

        static bool IsComposing() { return (bool)composing.GetValue(box, null); }

        static void Check()
        {
            if (form == null) return;
            if (IsComposing()) { composingSkips++; check.Start(); return; }
            var text = box.Text;
            if (text.Trim().Length == 0) { Report("check: empty"); return; }
            var funcType = typeof(Func<bool>);
            dynamic reading = read.Invoke(null, new object[] { text, (Func<bool>)(() => false), emptyMacros });
            string kind = reading.Kind.ToString();
            checks++;
            if (kind != "Error" && kind != "Approximable") { Report("check: " + kind); return; }
            int p = reading.ErrorPosition;
            if (p >= text.Length) { Report("check: " + kind + " at end, no underline"); return; }
            int end = p + 1;
            if (text[p] == '\\' && p + 1 < text.Length && IsAsciiLetter(text[p + 1])) { end = p + 1; while (end < text.Length && IsAsciiLetter(text[end])) end++; }
            else if (char.IsHighSurrogate(text[p]) && p + 1 < text.Length) end = p + 2;
            var color = kind == "Error" ? Red : Blue;
            Format(() =>
            {
                var r = doc.Range(p, end); var f = r.Font; f.Underline = tomWave | (color << 8);
                Marshal.ReleaseComObject(f); Marshal.ReleaseComObject(r);
                ResetInsertion();
            }, "mark");
            marked = new[] { p, end };
            Report("check: " + kind + " underline " + p + "-" + end);
        }

        static bool IsAsciiLetter(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); }

        static void Clear(string reason)
        {
            Format(() =>
            {
                var r = doc.Range(0, box.TextLength); var f = r.Font; f.Underline = tomNone;
                Marshal.ReleaseComObject(f); Marshal.ReleaseComObject(r);
                ResetInsertion();
            }, "clear");
            marked = null;
            Report(reason + ": cleared");
        }

        static void ResetInsertion()
        {
            var s = doc.Selection; var f = s.Font; f.Underline = tomNone;
            Marshal.ReleaseComObject(f); Marshal.ReleaseComObject(s);
        }

        static void Format(Action action, string what)
        {
            if (busy) return;
            busy = true;
            var mask = (int)SendMessage(box.Handle, EM_GETEVENTMASK, IntPtr.Zero, IntPtr.Zero);
            SendMessage(box.Handle, EM_SETEVENTMASK, IntPtr.Zero, (IntPtr)(mask & ~ENM_CHANGE));
            doc.Undo(tomSuspend);
            try { action(); }
            catch (Exception e) { Write(what + " failed: " + e.GetType().Name + " " + e.Message); }
            finally
            {
                doc.Undo(tomResume);
                SendMessage(box.Handle, EM_SETEVENTMASK, IntPtr.Zero, (IntPtr)mask);
                busy = false;
            }
        }

        static void Report(string reason)
        {
            var line = string.Format("{0} | caret {1},{2} | checks {3}, composing skips {4}, TextChanged total {5} (inside formatting {6}), canUndo {7}, canRedo {8}",
                reason, box.SelectionStart, box.SelectionLength, checks, composingSkips, textChangedTotal, textChangedInside,
                SendMessage(box.Handle, EM_CANUNDO, IntPtr.Zero, IntPtr.Zero) != IntPtr.Zero,
                SendMessage(box.Handle, EM_CANREDO, IntPtr.Zero, IntPtr.Zero) != IntPtr.Zero);
            var map = IsComposing() ? "(composing: not read)" : Underlines();
            status.Text = line + Environment.NewLine + "text: " + map;
            Write(line + " | " + map);
        }

        // [x] marks an underlined character (any underline type).
        static string Underlines()
        {
            var parts = new List<string>();
            var n = Math.Min(box.TextLength, 60);
            for (int i = 0; i < n; i++)
            {
                var r = doc.Range(i, i + 1); var f = r.Font;
                var t = r.Text == "\r" ? "¶" : r.Text;
                parts.Add(f.Underline != tomNone ? "[" + t + "]" : t);
                Marshal.ReleaseComObject(f); Marshal.ReleaseComObject(r);
            }
            return string.Join("", parts);
        }

        static void Write(string line)
        {
            File.AppendAllText(logPath, DateTime.Now.ToString("HH:mm:ss.fff") + " " + line + Environment.NewLine);
        }
    }
}
