// Runs inside Word through the test automation entry: a modal window owned by Word's window, like the LaTeX editor,
// holding two plain TextBoxes (the find panel's boxes). It logs, for each key that reaches ProcessCmdKey or the box's
// WndProc, which of these detections reports a composition, and logs every change of them on a 50 ms timer:
//   msg  - WM_IME_STARTCOMPOSITION / WM_IME_ENDCOMPOSITION seen by the box
//   imm  - ImmGetCompositionString(GCS_COMPSTR) length of the box's input context (ctx0: no context)
//   open - ImmGetOpenStatus
//   tsf  - compositions in the focused TSF context (TF_GetThreadMgr, GetFocus, GetTop, EnumCompositions)
//   mode - EM_GETIMECOMPMODE sent to the box (a RichEdit message; the editor's own detection)
// Nothing reads a box's text while any detection reports a composition. Keys are never handled: every override
// returns the base result, and the form has no AcceptButton or CancelButton.
using System;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace CorrectEqnProbe
{
    public static class Ime
    {
        static Form form;
        static ProbeBox find;
        static ProbeBox replace;
        static string logPath;
        static string lastState;

        public static string Show(long ownerHandle, string log)
        {
            logPath = log;
            File.WriteAllText(logPath, "# " + DateTime.Now.ToString("s") + " ImeProbe in Word" + Environment.NewLine);
            var start = new Timer { Interval = 100 };
            start.Tick += (s, e) =>
            {
                start.Stop();
                start.Dispose();
                Open(new IntPtr(ownerHandle));
            };
            start.Start();
            return logPath;
        }

        static void Open(IntPtr owner)
        {
            form = new ProbeForm
            {
                Text = "IME probe (inside Word, modal)",
                Font = SystemFonts.MessageBoxFont,
                ClientSize = new Size(560, 300),
                StartPosition = FormStartPosition.CenterScreen,
                ShowInTaskbar = false,
                MinimizeBox = false,
                MaximizeBox = false,
            };
            var steps = new Label
            {
                Dock = DockStyle.Top,
                Height = 150,
                UseMnemonic = false,
                Text = "Find box: switch the IME on (Hankaku/Zenkaku), then in order:\n"
                    + "1. type a, press Enter    2. type ka, press Esc\n"
                    + "3. type kanji, Space, press Enter    4. type kanji, Space, press Esc\n"
                    + "5. switch the IME off; press Enter, then Esc\n"
                    + "6. click Replace box, IME on: type a, press Enter; type ka, press Esc\n"
                    + "7. click Close",
            };
            find = new ProbeBox("find") { Dock = DockStyle.Top, ImeMode = ImeMode.Off };
            replace = new ProbeBox("replace") { Dock = DockStyle.Top, ImeMode = ImeMode.Off };
            var close = new Button { Text = "Close", Dock = DockStyle.Bottom, Height = 32 };
            close.Click += (s, e) => form.Close();
            form.Controls.Add(close);
            form.Controls.Add(replace);
            form.Controls.Add(find);
            form.Controls.Add(steps);
            find.TabIndex = 0;
            replace.TabIndex = 1;
            close.TabIndex = 2;
            form.ActiveControl = find;
            var poll = new Timer { Interval = 50 };
            poll.Tick += (s, e) =>
            {
                var state = State(find) + " | " + State(replace);
                if (state == lastState) return;
                lastState = state;
                Write("state " + state);
            };
            form.Shown += (s, e) =>
            {
                Write("shown; keyboard layout 0x" + GetKeyboardLayout(0).ToInt64().ToString("X"));
                poll.Start();
            };
            find.TextChanged += (s, e) => Write("find TextChanged" + TextOf(find));
            replace.TextChanged += (s, e) => Write("replace TextChanged" + TextOf(replace));
            try
            {
                form.ShowDialog(new Owner(owner));
            }
            catch (Exception exception)
            {
                Write("error " + exception);
            }
            finally
            {
                poll.Stop();
                poll.Dispose();
                form.Dispose();
                form = null;
                Write("closed");
            }
        }

        public static bool IsOpen() { return form != null; }

        static string TextOf(ProbeBox box)
        {
            if (Composing(box)) return " (composing; not read)";
            return " text [" + box.Text + "] selection " + box.SelectionStart + "," + box.SelectionLength;
        }

        static bool Composing(ProbeBox box)
        {
            int length;
            if (box.MessageComposing || (ImmLength(box, out length) && length > 0)) return true;
            try { return TsfCompositions() > 0; }
            catch (Exception) { return true; }
        }

        internal static string State(ProbeBox box)
        {
            if (!box.IsHandleCreated) return box.Label + " (no handle)";
            int length;
            var imm = ImmLength(box, out length) ? length.ToString() : "ctx0";
            var context = ImmGetContext(box.Handle);
            var open = context == IntPtr.Zero ? "-" : (ImmGetOpenStatus(context) ? "1" : "0");
            if (context != IntPtr.Zero) ImmReleaseContext(box.Handle, context);
            var mode = SendMessage(box.Handle, EM_GETIMECOMPMODE, IntPtr.Zero, IntPtr.Zero).ToInt64();
            var tsf = TsfText();
            return box.Label + (box.Focused ? "*" : "") + " msg=" + (box.MessageComposing ? 1 : 0) + " imm=" + imm
                + " open=" + open + " tsf=" + tsf + " mode=" + mode;
        }

        static bool ImmLength(ProbeBox box, out int length)
        {
            length = 0;
            if (!box.IsHandleCreated) return false;
            var context = ImmGetContext(box.Handle);
            if (context == IntPtr.Zero) return false;
            try
            {
                length = ImmGetCompositionStringW(context, GCS_COMPSTR, IntPtr.Zero, 0);
                return true;
            }
            finally
            {
                ImmReleaseContext(box.Handle, context);
            }
        }

        static string TsfText()
        {
            try { return TsfCompositions().ToString(); }
            catch (Exception exception) { return "err(" + exception.GetType().Name + ")"; }
        }

        // Number of compositions in the top context of the thread's focused document manager; -1 when there is none.
        static int TsfCompositions()
        {
            ITfThreadMgr manager;
            if (TF_GetThreadMgr(out manager) != 0 || manager == null) return -1;
            IntPtr document = IntPtr.Zero, top = IntPtr.Zero, composition = IntPtr.Zero, views = IntPtr.Zero;
            try
            {
                if (manager.GetFocus(out document) != 0 || document == IntPtr.Zero) return -1;
                var documentManager = (ITfDocumentMgr)Marshal.GetObjectForIUnknown(document);
                try
                {
                    if (documentManager.GetTop(out top) != 0 || top == IntPtr.Zero) return -1;
                }
                finally
                {
                    Marshal.ReleaseComObject(documentManager);
                }
                var iid = typeof(ITfContextComposition).GUID;
                if (Marshal.QueryInterface(top, ref iid, out composition) != 0) return -1;
                var contextComposition = (ITfContextComposition)Marshal.GetObjectForIUnknown(composition);
                try
                {
                    if (contextComposition.EnumCompositions(out views) != 0 || views == IntPtr.Zero) return -1;
                }
                finally
                {
                    Marshal.ReleaseComObject(contextComposition);
                }
                var enumerator = (IEnumITfCompositionView)Marshal.GetObjectForIUnknown(views);
                try
                {
                    var count = 0;
                    IntPtr view;
                    uint fetched;
                    while (enumerator.Next(1, out view, out fetched) == 0 && fetched == 1)
                    {
                        count++;
                        Marshal.Release(view);
                    }
                    return count;
                }
                finally
                {
                    Marshal.ReleaseComObject(enumerator);
                }
            }
            finally
            {
                if (views != IntPtr.Zero) Marshal.Release(views);
                if (composition != IntPtr.Zero) Marshal.Release(composition);
                if (top != IntPtr.Zero) Marshal.Release(top);
                if (document != IntPtr.Zero) Marshal.Release(document);
                Marshal.ReleaseComObject(manager);
            }
        }

        internal static void Write(string line)
        {
            File.AppendAllText(logPath, DateTime.Now.ToString("HH:mm:ss.fff") + " " + line + Environment.NewLine, Encoding.UTF8);
        }

        const int GCS_COMPSTR = 0x0008;
        const int EM_GETIMECOMPMODE = 0x0400 + 122;

        [DllImport("imm32.dll")] static extern IntPtr ImmGetContext(IntPtr hwnd);
        [DllImport("imm32.dll")] static extern bool ImmReleaseContext(IntPtr hwnd, IntPtr context);
        [DllImport("imm32.dll")] static extern int ImmGetCompositionStringW(IntPtr context, int index, IntPtr buffer, int length);
        [DllImport("imm32.dll")] static extern bool ImmGetOpenStatus(IntPtr context);
        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr hwnd, int message, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll")] static extern IntPtr GetKeyboardLayout(uint thread);
        [DllImport("msctf.dll")] static extern int TF_GetThreadMgr(out ITfThreadMgr manager);

        sealed class Owner : IWin32Window
        {
            public Owner(IntPtr handle) { Handle = handle; }
            public IntPtr Handle { get; private set; }
        }
    }

    public sealed class ProbeForm : Form
    {
        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            Ime.Write("form ProcessCmdKey " + keyData + " (msg 0x" + msg.Msg.ToString("X") + ", wParam 0x" + msg.WParam.ToInt64().ToString("X") + ")");
            return base.ProcessCmdKey(ref msg, keyData);
        }

        protected override bool ProcessDialogKey(Keys keyData)
        {
            Ime.Write("form ProcessDialogKey " + keyData);
            return base.ProcessDialogKey(keyData);
        }
    }

    public sealed class ProbeBox : TextBox
    {
        public ProbeBox(string label) { Label = label; }
        public string Label { get; private set; }
        public bool MessageComposing { get; private set; }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            Ime.Write(Label + " ProcessCmdKey " + keyData + " (msg 0x" + msg.Msg.ToString("X") + ", wParam 0x"
                + msg.WParam.ToInt64().ToString("X") + ") " + Ime.State(this));
            return base.ProcessCmdKey(ref msg, keyData);
        }

        protected override void WndProc(ref Message m)
        {
            switch (m.Msg)
            {
                case 0x010D: // WM_IME_STARTCOMPOSITION
                    MessageComposing = true;
                    Ime.Write(Label + " WM_IME_STARTCOMPOSITION");
                    break;
                case 0x010F: // WM_IME_COMPOSITION
                    Ime.Write(Label + " WM_IME_COMPOSITION lParam 0x" + m.LParam.ToInt64().ToString("X"));
                    break;
                case 0x0100: // WM_KEYDOWN
                    Ime.Write(Label + " WM_KEYDOWN vk 0x" + m.WParam.ToInt64().ToString("X") + " " + Ime.State(this));
                    break;
                case 0x0102: // WM_CHAR
                    Ime.Write(Label + " WM_CHAR 0x" + m.WParam.ToInt64().ToString("X"));
                    break;
            }
            base.WndProc(ref m);
            if (m.Msg == 0x010E) // WM_IME_ENDCOMPOSITION
            {
                MessageComposing = false;
                Ime.Write(Label + " WM_IME_ENDCOMPOSITION");
            }
        }
    }

    [ComImport, Guid("aa80e801-2021-11d2-93e0-0060b067b86e"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ITfThreadMgr
    {
        [PreserveSig] int Activate(out uint clientId);
        [PreserveSig] int Deactivate();
        [PreserveSig] int CreateDocumentMgr(out IntPtr documentManager);
        [PreserveSig] int EnumDocumentMgrs(out IntPtr enumerator);
        [PreserveSig] int GetFocus(out IntPtr documentManager);
    }

    [ComImport, Guid("aa80e7f4-2021-11d2-93e0-0060b067b86e"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ITfDocumentMgr
    {
        [PreserveSig] int CreateContext(uint clientId, uint flags, IntPtr unknown, out IntPtr context, out uint cookie);
        [PreserveSig] int Push(IntPtr context);
        [PreserveSig] int Pop(uint flags);
        [PreserveSig] int GetTop(out IntPtr context);
    }

    [ComImport, Guid("D40C8AAE-AC92-4FC7-9A11-0EE0E23AA39B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ITfContextComposition
    {
        [PreserveSig] int StartComposition(uint cookie, IntPtr range, IntPtr sink, out IntPtr composition);
        [PreserveSig] int EnumCompositions(out IntPtr enumerator);
    }

    [ComImport, Guid("5EFD22BA-7838-46CB-88E2-CADB14124F8F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IEnumITfCompositionView
    {
        [PreserveSig] int Clone(out IntPtr enumerator);
        [PreserveSig] int Next(uint count, out IntPtr view, out uint fetched);
    }
}
