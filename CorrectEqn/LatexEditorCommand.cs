#nullable enable
using CorrectEqn.Core;
using System;
using System.Drawing;
using System.Threading.Tasks;
using System.Windows.Forms;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal static class LatexEditorCommand
{
    internal static void Show(Word.Application application)
    {
        try
        {
            var refusal = ConversionTarget.CheckInsertionTarget(application.Selection.Range.Duplicate, LatexOrigin.Editor);
            if (refusal is not null)
            {
                Messages.ShowError(refusal);
                return;
            }
            var checkInputs = ReadCheckInputs(application);
            DebugLog.Write(() => "Editor: opened");
            using var font = new Font("Consolas", 11);
            using var window = new EditorWindow(application, font, checkInputs);
            WordDialog.Show(application, window);
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.ShowError(Messages.Unexpected(exception));
        }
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
        private int revision;
        private bool checking;
        private volatile bool closed;

        internal EditorWindow(Word.Application application, Font editorFont, (bool Covers, LatexMacros Macros)? checkInputs)
        {
            this.application = application;
            this.checkInputs = checkInputs;
            this.Text = UiStrings.Current.EditorWindowTitle;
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
            var insert = new Button { Text = UiStrings.Current.EditorInsertButton, AutoSize = true, TabIndex = 0 };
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
                StartCheck();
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
            !string.IsNullOrWhiteSpace(this.input.Text);

        private void Insert()
        {
            try
            {
                var text = this.input.Text;
                if (string.IsNullOrWhiteSpace(text))
                {
                    DebugLog.Write(() => "Editor: empty text");
                    Messages.Show(this, UiStrings.Current.EditorEmpty, Messages.Caption, MessageBoxIcon.Error);
                }
                else if (LatexSelectionConverter.InsertFromEditor(this.application, text))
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

    private sealed class LatexTextBox : TextBox
    {
        internal LatexTextBox()
        {
            this.Multiline = true;
            this.AcceptsReturn = true;
            this.AcceptsTab = false;
            this.WordWrap = false;
            this.ScrollBars = ScrollBars.Both;
            this.ImeMode = ImeMode.Off;
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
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
                default:
                    return base.ProcessCmdKey(ref msg, keyData);
            }
        }

        protected override void OnKeyPress(KeyPressEventArgs e)
        {
            base.OnKeyPress(e);
            if (e.Handled || this.ReadOnly || e.KeyChar is not ('{' or '}' or '\b')) return;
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
