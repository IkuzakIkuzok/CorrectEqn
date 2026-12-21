// Runs inside Word through the test automation entry: a modeless window with two of the add-in's LatexTextBox (with
// its bracket highlighter), styled as an appearance setting would style them:
//   B: BIZ UDゴシック 11 pt, charset 128, IMF_AUTOFONT cleared;
//   C: Malgun Gothic 11 pt, charset 129, IMF_AUTOFONT cleared (east-asian-variants.ps1).
// (The first run, result-appearance-word.log, had A: Consolas, charset 0, options unchanged, and
// B: BIZ UDゴシック, charset 128, IMF_DUALFONT cleared.)
// both with BackColor #1E1E1E and ForeColor #D4D4D4, set after the handle exists (font-order.ps1).
// After each TextChanged outside a composition the runs of font name and colours (read through TOM, so the
// selection is never moved) are logged. Nothing is read while a composition is open.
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

    public static class Appearance
    {
        const int EM_GETOLEINTERFACE = 0x0400 + 60, EM_SETLANGOPTIONS = 0x0400 + 120, EM_GETLANGOPTIONS = 0x0400 + 121;
        const int IMF_AUTOFONT = 0x2, Auto = -9999997;
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, out IntPtr l);

        static Form form;
        static PropertyInfo composing;
        static string logPath;

        public static string Show(string log)
        {
            logPath = log;
            File.WriteAllText(logPath, "# " + DateTime.Now.ToString("s") + " AppearanceProbe in Word" + Environment.NewLine);
            Type type = null;
            foreach (var assembly in AppDomain.CurrentDomain.GetAssemblies())
                if (assembly.GetName().Name == "CorrectEqn") type = assembly.GetType("CorrectEqn.Editor.LatexTextBox", true);
            if (type == null) throw new InvalidOperationException("CorrectEqn is not loaded.");
            composing = type.GetProperty("IsComposing", BindingFlags.NonPublic | BindingFlags.Instance);
            form = new Form { Text = "Appearance probe (inside Word)", ClientSize = new Size(640, 360), StartPosition = FormStartPosition.CenterScreen, TopMost = true };
            var layout = new TableLayoutPanel { Dock = DockStyle.Fill, RowCount = 4, ColumnCount = 1 };
            layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            layout.RowStyles.Add(new RowStyle(SizeType.Percent, 50));
            layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            layout.RowStyles.Add(new RowStyle(SizeType.Percent, 50));
            form.Controls.Add(layout);
            var a = Add(type, layout, "B: BIZ UDゴシック", new Font("BIZ UDゴシック", 11, FontStyle.Regular, GraphicsUnit.Point, 128));
            var b = Add(type, layout, "C: Malgun Gothic", new Font("Malgun Gothic", 11, FontStyle.Regular, GraphicsUnit.Point, 129));
            form.FormClosed += (s, e) => { Write("closed"); form = null; };
            form.Show();
            Style(a, "B");
            Style(b, "C");
            a.Focus();
            Write("shown");
            return logPath;
        }

        public static bool IsOpen() { return form != null; }

        static RichTextBox Add(Type type, TableLayoutPanel layout, string label, Font font)
        {
            layout.Controls.Add(new Label { Text = label, AutoSize = true });
            var box = (RichTextBox)Activator.CreateInstance(type, true);
            box.Font = font;
            box.Dock = DockStyle.Fill;
            layout.Controls.Add(box);
            return box;
        }

        static void Style(RichTextBox box, string name)
        {
            var options = (int)SendMessage(box.Handle, EM_GETLANGOPTIONS, IntPtr.Zero, IntPtr.Zero);
            SendMessage(box.Handle, EM_SETLANGOPTIONS, IntPtr.Zero, (IntPtr)(options & ~IMF_AUTOFONT));
            box.BackColor = Color.FromArgb(0x1E, 0x1E, 0x1E);
            box.ForeColor = Color.FromArgb(0xD4, 0xD4, 0xD4);
            Write(name + " styled: language options 0x" + options.ToString("X") + " -> 0x" +
                ((int)SendMessage(box.Handle, EM_GETLANGOPTIONS, IntPtr.Zero, IntPtr.Zero)).ToString("X"));
            box.TextChanged += (s, e) => Write(name + " TextChanged " + Formats(box));
        }

        static string Hex(int c) { return c == Auto ? "auto" : "#" + (c & 0xFF).ToString("X2") + ((c >> 8) & 0xFF).ToString("X2") + ((c >> 16) & 0xFF).ToString("X2"); }

        static string Formats(RichTextBox box)
        {
            if ((bool)composing.GetValue(box, null)) return "(composing; not read)";
            try
            {
                IntPtr p; SendMessage(box.Handle, EM_GETOLEINTERFACE, IntPtr.Zero, out p);
                var doc = (ITextDocument)Marshal.GetObjectForIUnknown(p); Marshal.Release(p);
                var text = box.Text; var runs = new List<string>(); string last = null; string chars = "";
                for (int i = 0; i <= text.Length; i++)
                {
                    string key = null;
                    if (i < text.Length)
                    {
                        var f = doc.Range(i, i + 1).Font;
                        key = f.Name + " fg " + Hex(f.ForeColor) + " bg " + Hex(f.BackColor);
                    }
                    if (key != last && last != null) { runs.Add("[" + chars.Replace("\n", "\\n") + "] " + last); chars = ""; }
                    if (i < text.Length) chars += text[i];
                    last = key;
                }
                return string.Join(" | ", runs);
            }
            catch (Exception exception) { return "read failed: " + exception.Message; }
        }

        static void Write(string line)
        {
            File.AppendAllText(logPath, DateTime.Now.ToString("HH:mm:ss.fff") + " " + line + Environment.NewLine);
        }
    }
}
