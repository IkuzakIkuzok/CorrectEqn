// Runs inside Word through the test automation entry: a modeless window holding the prototype LatexTextBox (with its
// highlighter and plain copy and cut), logging what the copy and cut handlers did and the composition state.
// Nothing here reads the text box while a composition is open.
using System;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

namespace CorrectEqnProbe
{
    public static class Copy
    {
        static Form form;
        static RichTextBox box;
        static PropertyInfo composing;
        static string logPath;

        public static string Show(string log)
        {
            logPath = log;
            File.WriteAllText(logPath, "# " + DateTime.Now.ToString("s") + " CopyProbe in Word" + Environment.NewLine);
            Type type = null;
            foreach (var assembly in AppDomain.CurrentDomain.GetAssemblies())
                if (assembly.GetName().Name == "CorrectEqn") type = assembly.GetType("CorrectEqn.Editor.LatexTextBox", true);
            if (type == null) throw new InvalidOperationException("CorrectEqn is not loaded.");
            composing = type.GetProperty("IsComposing", BindingFlags.NonPublic | BindingFlags.Instance);
            type.GetField("CopyProbe", BindingFlags.NonPublic | BindingFlags.Static).SetValue(null, new Action<string>(Write));
            box = (RichTextBox)Activator.CreateInstance(type, true);
            box.Font = new Font("Consolas", 11, FontStyle.Regular, GraphicsUnit.Point, 0);
            box.Dock = DockStyle.Fill;
            form = new Form { Text = "Copy probe (inside Word)", ClientSize = new Size(640, 240), StartPosition = FormStartPosition.CenterScreen, TopMost = true };
            form.Controls.Add(box);
            box.TextChanged += (s, e) => Write("TextChanged" + State());
            form.FormClosed += (s, e) => { Write("closed"); form = null; };
            form.Show();
            box.Focus();
            Write("shown");
            return logPath;
        }

        public static bool IsOpen() { return form != null; }

        static string State()
        {
            if ((bool)composing.GetValue(box, null)) return " (composing; not read)";
            return " text [" + box.Text.Replace("\n", "\\n") + "] selection " + box.SelectionStart + "," + box.SelectionLength;
        }

        static void Write(string line)
        {
            File.AppendAllText(logPath, DateTime.Now.ToString("HH:mm:ss.fff") + " " + line + Environment.NewLine);
        }
    }
}
