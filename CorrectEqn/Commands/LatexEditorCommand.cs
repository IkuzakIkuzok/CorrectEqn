#nullable enable
using CorrectEqn.Conversion;
using CorrectEqn.Core;
using CorrectEqn.Core.Editor;
using CorrectEqn.Core.Latex;
using CorrectEqn.Core.Writing;
using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using System;
using System.ComponentModel;
using System.Drawing;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Xml.Linq;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Commands;

internal static class LatexEditorCommand
{
    internal static void Show(Word.Application application)
    {
        try
        {
            var original = application.Selection.Range.Duplicate;
            var refusal = ConversionTarget.CheckEditorTarget(original.Duplicate, out var equation);
            string? initialText = null;
            if (refusal is null && equation is not null)
                refusal = ReadEquation(equation, out initialText);
            if (refusal is not null)
            {
                Messages.ShowError(refusal);
                return;
            }
            var replaced = false;
            try
            {
                equation?.Range.Select();
                var checkInputs = ReadCheckInputs(application);
                DebugLog.Write(() => "Editor: opened");
                using var font = new Font("Consolas", 11, FontStyle.Regular, GraphicsUnit.Point, 0);
                using var window = new EditorWindow(application, font, checkInputs, initialText);
                replaced = WordDialog.Show(application, window) == DialogResult.OK;
            }
            finally
            {
                if (equation is not null && !replaced) original.Select();
            }
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.ShowError(Messages.Unexpected(exception));
        }
    }

    private static string? ReadEquation(Word.OMath equation, out string? initialText)
    {
        initialText = null;
        var range = equation.Range;
        var strings = UiStrings.Current;
        var m = OpenXmlNamespaces.Math;
        var math = XElement.Parse(range.WordOpenXML, LoadOptions.PreserveWhitespace).Descendants(m + "oMath").First();
        var display = equation.Type == Word.WdOMathType.wdOMathDisplay;
        if (display && XElement.Parse(range.Paragraphs[1].Range.WordOpenXML).Descendants(m + "oMathPara")
            .Any(paragraph => paragraph.Elements(m + "oMath").Skip(1).Any()))
            return strings.EditorMultipleEquations;
        if (range.Revisions.Count != 0) return strings.EditorTrackedEquation;
        if (WouldCutComment(range)) return strings.EditorCommentedEquation;

        try
        {
            initialText = OmmlLatexWriter.Write(math, display ? MathMode.Display : MathMode.Inline);
            return null;
        }
        catch (OmmlNotWritableException exception)
        {
            return string.Format(strings.EditorNotWritable, exception.Construct);
        }
    }

    private static bool WouldCutComment(Word.Range range)
    {
        if (range.StoryType != Word.WdStoryType.wdMainTextStory) return false;

        // Range.Comments finds reference marks and can miss scopes that cross the equation's end.
        var comments = range.Document.Comments;
        if (comments.Count == 0) return false;
        var equationStart = range.Start;
        var equationEnd = range.End;
        foreach (Word.Comment comment in comments)
        {
            var scope = comment.Scope;
            if (CommentScope.IsCutByReplacing(scope.Start, scope.End, equationStart, equationEnd)) return true;
        }
        return false;
    }

    private static (bool Covers, LatexMacros Macros)? ReadCheckInputs(Word.Application application)
    {
        try
        {
            var covers = ConversionTarget.CoversWholeParagraphs(application.Selection.Range.Duplicate);
            return MacroFile.TryLoadQuietly(out var macros) ? (covers, macros) : null;
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            return null;
        }
    }

    private sealed class EditorWindow : Form
    {
        private readonly Word.Application application;
        private readonly LatexTextBox input;
        private readonly Label status;
        private readonly Timer checkTimer = new() { Interval = 300 };
        private readonly (bool Covers, LatexMacros Macros)? checkInputs;
        private readonly string? initialText;
        private int revision;
        private bool checking;
        private volatile bool closed;

        internal EditorWindow(Word.Application application, Font editorFont, (bool Covers, LatexMacros Macros)? checkInputs, string? initialText)
        {
            this.application = application;
            this.checkInputs = checkInputs;
            this.initialText = initialText;
            this.Text = initialText is null ? UiStrings.Current.EditorWindowTitle : UiStrings.Current.EditorEditTitle;
            this.Icon = AppIcon.Icon;
            this.Font = SystemFonts.MessageBoxFont;
            this.AutoScaleMode = AutoScaleMode.Font;
            this.StartPosition = FormStartPosition.CenterParent;
            this.ShowInTaskbar = false;
            this.MinimizeBox = false;
            this.MaximizeBox = false;
            this.FormBorderStyle = FormBorderStyle.Sizable;
            this.ClientSize = new Size(560, 260);
            this.Padding = new Padding(8);

            this.input = new LatexTextBox { Font = editorFont, Dock = DockStyle.Fill, TabIndex = 0 };
            this.status = new Label
            {
                Dock = DockStyle.Bottom,
                Height = this.Font.Height + 6,
                TextAlign = ContentAlignment.MiddleLeft,
                AutoEllipsis = true,
                UseMnemonic = false,
            };
            if (checkInputs is null)
                this.status.Text = UiStrings.Current.EditorCheckUnavailable;
            else
            {
                this.input.TextChanged += (_, _) => ScheduleCheck();
                this.checkTimer.Tick += (_, _) => StartCheck();
            }
            var insert = new Button
            {
                Text = initialText is null ? UiStrings.Current.EditorInsertButton : UiStrings.Current.EditorReplaceButton,
                AutoSize = true,
                TabIndex = 0,
            };
            insert.Click += (_, _) => Insert();
            var close = new Button
            {
                Text = UiStrings.Current.Close,
                AutoSize = true,
                DialogResult = DialogResult.Cancel,
                TabIndex = 1,
            };
            this.CancelButton = close;
            var buttons = new FlowLayoutPanel
            {
                Dock = DockStyle.Bottom,
                AutoSize = true,
                FlowDirection = FlowDirection.RightToLeft,
                WrapContents = false,
                TabIndex = 1,
            };
            buttons.Controls.Add(close);
            buttons.Controls.Add(insert);
            this.Controls.Add(this.input);
            this.Controls.Add(this.status);
            this.Controls.Add(buttons);
            var row = buttons.GetPreferredSize(Size.Empty);
            this.MinimumSize = SizeFromClientSize(new Size(row.Width + this.Padding.Horizontal,
                row.Height + this.status.Height + this.Padding.Vertical + 60));
            if (initialText is not null)
            {
                this.input.Text = initialText;
                this.input.Select(this.input.TextLength, 0);
            }
            this.ActiveControl = this.input;
        }

        private void ScheduleCheck()
        {
            if (this.closed) return;
            this.revision++;
            this.checkTimer.Stop();
            this.checkTimer.Start();
        }

        private void StartCheck()
        {
            this.checkTimer.Stop();
            if (this.closed || this.checking || this.checkInputs is not { } inputs) return;
            if (this.input.IsComposing)
            {
                // Word sends no notification when composition ends.
                this.checkTimer.Start();
                return;
            }
            var text = this.input.Text;
            if (string.IsNullOrWhiteSpace(text))
            {
                this.status.Text = "";
                return;
            }
            var version = this.revision;
            this.checking = true;
            _ = Task.Run(() =>
            {
                EquationReading? reading = null;
                Exception? failure = null;
                try
                {
                    reading = EquationSource.Read(text, () => inputs.Covers, inputs.Macros);
                }
                catch (Exception exception)
                {
                    failure = exception;
                }
                if (this.closed) return;
                try
                {
                    BeginInvoke(new Action(() => FinishCheck(version, text, reading, failure)));
                }
                catch (InvalidOperationException) when (this.closed)
                {
                    // The window closed between the flag check and BeginInvoke.
                }
            });
        }

        private void FinishCheck(int version, string text, EquationReading? reading, Exception? failure)
        {
            if (this.closed) return;
            this.checking = false;
            if (failure is not null) DebugLog.Exception(failure);
            if (version != this.revision)
            {
                ScheduleCheck();
                return;
            }
            if (reading?.Error is null)
            {
                this.status.Text = "";
                return;
            }
            var (line, column) = EquationSource.LineAndColumn(text, reading.ErrorPosition);
            var format = reading.Kind == EquationReadingKind.Approximable
                ? UiStrings.Current.EditorApproximationAt : UiStrings.Current.EditorErrorAt;
            this.status.Text = string.Format(format, line, column, LatexErrorText.Message(reading.Error, LatexOrigin.Editor));
        }

        protected override void OnFormClosed(FormClosedEventArgs e)
        {
            this.closed = true;
            this.checkTimer.Stop();
            base.OnFormClosed(e);
        }

        protected override void Dispose(bool disposing)
        {
            this.closed = true;
            if (disposing) this.checkTimer.Dispose();
            base.Dispose(disposing);
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (keyData != (Keys.Control | Keys.Enter)) return base.ProcessCmdKey(ref msg, keyData);
            Insert();
            return true;
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            base.OnFormClosing(e);
            if (e.Cancel || !AsksBeforeClosing(e.CloseReason)) return;
            try
            {
                if (Messages.Ask(this, UiStrings.Current.EditorDiscardQuestion)) return;
            }
            catch (Exception exception)
            {
                DebugLog.Exception(exception);
                Messages.Show(this, Messages.Unexpected(exception), Messages.Caption, MessageBoxIcon.Error);
            }
            e.Cancel = true;
            this.input.Focus();
        }

        // A successful insertion and the end of the session close without asking; any other close would lose the text.
        private bool AsksBeforeClosing(CloseReason reason) =>
            this.DialogResult != DialogResult.OK &&
            reason is not (CloseReason.WindowsShutDown or CloseReason.TaskManagerClosing) &&
            (this.initialText is null ? !string.IsNullOrWhiteSpace(this.input.Text) : this.input.Text != this.initialText);

        private void Insert()
        {
            try
            {
                var text = this.input.Text;
                if (string.IsNullOrWhiteSpace(text))
                {
                    DebugLog.Write(() => "Editor: empty text");
                    var message = this.initialText is null ? UiStrings.Current.EditorEmpty : UiStrings.Current.EditorEmptyReplacement;
                    Messages.Show(this, message, Messages.Caption, MessageBoxIcon.Error);
                }
                else if (LatexSelectionConverter.InsertFromEditor(this.application, text, this.initialText is not null))
                {
                    this.DialogResult = DialogResult.OK;
                    return;
                }
                this.input.Focus();
            }
            catch (Exception exception)
            {
                DebugLog.Exception(exception);
                Messages.Show(this, Messages.Unexpected(exception), Messages.Caption, MessageBoxIcon.Error);
            }
        }
    }

    private sealed class LatexTextBox : RichTextBox
    {
        private const int WM_IME_STARTCOMPOSITION = 0x010D;
        private const int WM_IME_ENDCOMPOSITION = 0x010E;
        private const int EM_GETIMECOMPMODE = 0x047A;

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern IntPtr LoadLibrary(string name);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wParam, IntPtr lParam);

        // RichEdit 4.1 keeps ASCII in Consolas even immediately after Japanese text.
        private static readonly Lazy<string> richEditClass = new(() =>
        {
            if (LoadLibrary("msftedit.dll") == IntPtr.Zero) throw new Win32Exception();
            return "RICHEDIT50W";
        });

        protected override CreateParams CreateParams
        {
            get
            {
                var parameters = base.CreateParams;
                parameters.ClassName = richEditClass.Value;
                return parameters;
            }
        }

        private bool immComposing;
        private int wndProcDepth;
        private bool composingAtEntry;

        internal bool IsComposing => this.IsHandleCreated &&
            (this.immComposing || (this.wndProcDepth > 0 && this.composingAtEntry) || QueryImeComposition());

        // Word uses TSF, which does not send the WM_IME composition messages.
        private bool QueryImeComposition() =>
            SendMessage(this.Handle, EM_GETIMECOMPMODE, IntPtr.Zero, IntPtr.Zero) != IntPtr.Zero;

        internal LatexTextBox()
        {
            this.Multiline = true;
            this.AcceptsTab = false;
            this.WordWrap = false;
            this.ScrollBars = RichTextBoxScrollBars.Both;
            this.DetectUrls = false;
            this.ImeMode = ImeMode.Off;
            this.ContextMenuStrip = CreateEditorMenu(UiStrings.Current);
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) this.ContextMenuStrip?.Dispose();
            base.Dispose(disposing);
        }

        protected override void WndProc(ref Message m)
        {
            // SendMessage itself reenters WndProc.
            this.wndProcDepth++;
            try
            {
                // Word can briefly report no composition while handling a key.
                if (this.wndProcDepth == 1)
                    this.composingAtEntry = this.IsHandleCreated && QueryImeComposition();

                if (m.Msg == WM_IME_STARTCOMPOSITION) this.immComposing = true;
                base.WndProc(ref m);
                if (m.Msg == WM_IME_ENDCOMPOSITION) this.immComposing = false;
            }
            finally
            {
                this.wndProcDepth--;
                if (this.wndProcDepth == 0) this.composingAtEntry = false;
            }
        }

        private ContextMenuStrip CreateEditorMenu(UiStrings strings)
        {
            var menu = new ContextMenuStrip();
            ToolStripItem AddEdit(string label, Action edit) => menu.Items.Add(label, null, (_, _) =>
            {
                if (!this.ReadOnly) edit();
            });

            var undo = AddEdit(strings.EditorMenuUndo, Undo);
            var redo = AddEdit(strings.EditorMenuRedo, Redo);
            menu.Items.Add(new ToolStripSeparator());
            var cut = AddEdit(strings.EditorMenuCut, Cut);
            var copy = menu.Items.Add(strings.EditorMenuCopy, null, (_, _) => Copy());
            var paste = AddEdit(strings.EditorMenuPaste, PasteFromClipboard);
            var delete = AddEdit(strings.EditorMenuDelete, () => this.SelectedText = "");
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(strings.EditorMenuSelectAll, null, (_, _) => SelectAll());
            menu.Opening += (_, e) =>
            {
                if (this.IsComposing)
                {
                    e.Cancel = true;
                    return;
                }
                undo.Enabled = this.CanUndo;
                redo.Enabled = this.CanRedo;
                cut.Enabled = copy.Enabled = delete.Enabled = this.SelectionLength > 0;
                try
                {
                    paste.Enabled = Clipboard.ContainsText();
                }
                catch (ExternalException exception)
                {
                    DebugLog.Exception(exception);
                    paste.Enabled = false;
                }
            };
            return menu;
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            // A cancelled menu would leave F10 to put the window into its menu mode.
            if ((keyData is (Keys.Shift | Keys.F10) or Keys.Apps) && this.IsComposing) return true;
            switch (keyData)
            {
                case Keys.Control | Keys.A:
                    SelectAll();
                    return true;
                case Keys.Control | Keys.Tab:
                case Keys.Control | Keys.Shift | Keys.Tab:
                    return base.ProcessDialogKey(keyData & ~Keys.Control);
                case Keys.Tab:
                    TryApplyEdit(EditorIndent.Tab(this.Text, this.SelectionStart, this.SelectionLength));
                    return true;
                case Keys.Shift | Keys.Tab:
                    TryApplyEdit(EditorIndent.ShiftTab(this.Text, this.SelectionStart, this.SelectionLength));
                    return true;
                case Keys.Enter:
                    TryApplyEdit(EditorIndent.Enter(this.Text, this.SelectionStart, this.SelectionLength));
                    return true;
                case Keys.Control | Keys.V:
                case Keys.Shift | Keys.Insert:
                    PasteFromClipboard();
                    return true;
                case Keys.Control | Keys.Shift | Keys.Z:
                    Redo();
                    return true;
            }
            return base.ProcessCmdKey(ref msg, keyData) || IsBlockedShortcut(keyData);
        }

        private static bool IsBlockedShortcut(Keys keyData)
        {
            // AltGr sends Ctrl+Alt on layouts that use it to type characters.
            if ((keyData & (Keys.Control | Keys.Alt)) != Keys.Control) return false;
            var key = keyData & Keys.KeyCode;
            if (key == Keys.Z || ((keyData & Keys.Shift) == 0 && key is Keys.A or Keys.C or Keys.X or Keys.V or Keys.Y))
                return false;
            return key is >= Keys.A and <= Keys.Z or >= Keys.D0 and <= Keys.D9 or >= Keys.NumPad0 and <= Keys.Divide
                or >= Keys.OemSemicolon and <= Keys.Oemtilde or >= Keys.OemOpenBrackets and <= Keys.OemBackslash;
        }

        private void PasteFromClipboard()
        {
            try
            {
                PastePlain(Clipboard.GetDataObject());
            }
            catch (ExternalException exception)
            {
                DebugLog.Exception(exception);
            }
        }

        internal void PastePlain(IDataObject? data)
        {
            if (this.ReadOnly || data is null) return;
            if (data.GetDataPresent(DataFormats.UnicodeText, true) && data.GetData(DataFormats.UnicodeText, true) is string text)
            {
                this.SelectedText = text;
            }
        }

        protected override void OnKeyPress(KeyPressEventArgs e)
        {
            base.OnKeyPress(e);
            if (e.Handled || this.ReadOnly || e.KeyChar is not ('{' or '}' or '(' or '[' or '\b')) return;
            e.Handled = TryApplyEdit(BraceCompletion.Apply(this.Text, this.SelectionStart, this.SelectionLength, e.KeyChar));
        }

        private bool TryApplyEdit(BraceEdit? edit)
        {
            if (this.ReadOnly || edit is null) return false;
            if (this.MaxLength > 0 && this.TextLength - edit.ReplaceLength + edit.Replacement.Length > this.MaxLength) return false;
            Select(edit.ReplaceStart, edit.ReplaceLength);
            if (edit.ReplaceLength != 0 || edit.Replacement.Length != 0)
                this.SelectedText = edit.Replacement;
            Select(edit.SelectionStart, edit.SelectionLength);
            return true;
        }
    }
}
