#nullable enable
using CorrectEqn.Core;
using System;
using System.Drawing;
using System.Windows.Forms;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal static class LatexEditorCommand
{
    internal static void Show(Word.Application application)
    {
        try
        {
            var refusal = ConversionTarget.CheckInsertionTarget(application.Selection.Range.Duplicate);
            if (refusal is not null)
            {
                Messages.ShowError(refusal);
                return;
            }
            DebugLog.Write(() => "Editor: opened");
            using var font = new Font("Consolas", 11);
            using var window = new EditorWindow(application, font);
            WordDialog.Show(application, window);
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.ShowError(Messages.Unexpected(exception));
        }
    }

    private sealed class EditorWindow : Form
    {
        private readonly Word.Application application;
        private readonly LatexTextBox input;

        internal EditorWindow(Word.Application application, Font editorFont)
        {
            this.application = application;
            this.Text = UiStrings.Current.EditorWindowTitle;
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
            this.Controls.Add(buttons);
            var row = buttons.GetPreferredSize(Size.Empty);
            this.MinimumSize = SizeFromClientSize(new Size(row.Width + this.Padding.Horizontal, row.Height + this.Padding.Vertical + 60));
            this.ActiveControl = this.input;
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
                else if (LatexSelectionConverter.Paste(this.application, text))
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
            if (keyData != (Keys.Control | Keys.A)) return base.ProcessCmdKey(ref msg, keyData);
            SelectAll();
            return true;
        }

        protected override void OnKeyPress(KeyPressEventArgs e)
        {
            base.OnKeyPress(e);
            if (e.Handled || this.ReadOnly || e.KeyChar is not ('{' or '}' or '\b')) return;
            var edit = BraceCompletion.Apply(this.Text, this.SelectionStart, this.SelectionLength, e.KeyChar);
            if (edit is null) return;
            if (this.MaxLength > 0 && this.TextLength - edit.ReplaceLength + edit.Replacement.Length > this.MaxLength) return;

            e.Handled = true;
            Select(edit.ReplaceStart, edit.ReplaceLength);
            if (edit.ReplaceLength != 0 || edit.Replacement.Length != 0)
                this.SelectedText = edit.Replacement;
            Select(edit.SelectionStart, edit.SelectionLength);
        }
    }
}
