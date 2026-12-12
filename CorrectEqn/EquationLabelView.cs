#nullable enable
using CorrectEqn.Core;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal sealed class NumberedRow(string number, string? label, Word.Range numberRange)
{
    internal string Number { get; } = number;
    internal string? Label { get; } = label;
    internal Word.Range NumberRange { get; } = numberRange;
    public override string ToString() => $"({this.Number})  {this.Label ?? UiStrings.Current.NoLabel}";
}

internal static class EquationLabelView
{
    internal static IReadOnlyList<NumberedRow> ReadRows(Word.Range range)
    {
        var rows = new List<NumberedRow>();
        foreach (Word.OMath equation in range.OMaths)
        {
            if (equation.Functions.Count != 1) continue;
            var function = equation.Functions[1];
            if (function.Type != Word.WdOMathFunctionType.wdOMathFunctionEqArray) continue;
            // OMathArgs has no enumerator in the interop assembly.
            var arguments = function.EqArray.E;
            for (var index = 1; index <= arguments.Count; index++)
            {
                var row = arguments.Item(index);
                var rowRange = row.Range;
                var number = rowRange.Duplicate;
                var start = -1;
                // Use document positions: field codes are absent from Range.Text.
                for (var position = rowRange.Start; position < rowRange.End; position++)
                {
                    number.SetRange(position, position + 1);
                    if (number.Text == "#") start = number.End;
                }
                if (start < 0 || start == rowRange.End) continue;
                number.SetRange(start, rowRange.End);
                var hasMathObject = false;
                foreach (Word.OMathFunction part in row.Functions)
                {
                    if (part.Type != Word.WdOMathFunctionType.wdOMathFunctionText
                        && part.Range.Start < number.End && part.Range.End > number.Start)
                        hasMathObject = true;
                }
                if (hasMathObject) continue;
                if (number.Fields.Count != 0)
                {
                    if (number.Fields.Count != 1) continue;
                    var field = number.Fields[1];
                    if (field.Type != Word.WdFieldType.wdFieldSequence || field.Code.Text != @" SEQ Equation \* ARABIC ") continue;
                    number.SetRange(field.Code.Start - 1, field.Result.End + 1);
                }
                else
                {
                    var text = number.Text;
                    if (string.IsNullOrEmpty(text)) continue;
                    if (text.Length > 2 && text.StartsWith("(", StringComparison.Ordinal) && text.EndsWith(")", StringComparison.Ordinal))
                        number.SetRange(number.Start + 1, number.End - 1);
                }
                string? label = null;
                foreach (Word.Bookmark bookmark in rowRange.Bookmarks)
                {
                    if (bookmark.Range.Start < rowRange.Start || bookmark.Range.End > rowRange.End) continue;
                    label = EquationLabels.LabelOf(bookmark.Name);
                    if (label is not null) break;
                }
                rows.Add(new NumberedRow(number.Text, label, number));
            }
        }
        return rows.OrderBy(row => row.NumberRange.Start).ToList().AsReadOnly();
    }

    internal static string? AddLabel(Word.Application application, NumberedRow row, string label)
    {
        var strings = UiStrings.Current;
        if (row.NumberRange.StoryType == Word.WdStoryType.wdCommentsStory) return strings.LabelInComment;
        if (label.Length == 0) return strings.EmptyLabel;
        if (!EquationLabels.IsReferable(label)) return string.Format(strings.LabelNotReferable, label);
        if (!EquationLabels.TryGetBookmarkName(label, out var name)) return string.Format(strings.LabelTooLong, label);
        var document = row.NumberRange.Document;
        if (document.Bookmarks.Exists(name)) return string.Format(strings.LabelAlreadyUsed, label);
        var undo = application.UndoRecord;
        undo.StartCustomRecord(strings.LabelUndoEntry);
        try
        {
            document.Bookmarks.Add(name, row.NumberRange);
        }
        finally
        {
            undo.EndCustomRecord();
        }
        return null;
    }

    internal static void Show(Word.Application application)
    {
        try
        {
            var equations = application.Selection.Range.OMaths;
            var owner = new WordWindow(new IntPtr(application.ActiveWindow.Hwnd));
            if (equations.Count == 0)
            {
                MessageBox.Show(owner, UiStrings.Current.NoEquationAtCursor, UiStrings.Current.LabelsWindowTitle,
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }

            var rows = ReadRows(application.Selection.Range);

            if (rows.Count == 0)
            {
                MessageBox.Show(owner, UiStrings.Current.NoNumberedEquation, UiStrings.Current.LabelsWindowTitle,
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            using var window = new LabelsWindow(application, rows);
            window.ShowDialog(owner);
        }
        catch (Exception exception)
        {
            DebugLog.Exception("Show", exception);
            LatexSelectionConverter.ShowError(UiStrings.Current.UnexpectedError + "\n" + exception.Message);
        }
    }

    private sealed class WordWindow(IntPtr handle) : IWin32Window
    {
        public IntPtr Handle { get; } = handle;
    }

    private sealed class LabelsWindow : Form
    {
        private readonly ListBox list;

        internal LabelsWindow(Word.Application application, IEnumerable<NumberedRow> rows)
        {
            this.Text = UiStrings.Current.LabelsWindowTitle;
            this.Font = SystemFonts.MessageBoxFont;
            this.AutoScaleMode = AutoScaleMode.Font;
            this.StartPosition = FormStartPosition.CenterParent;
            this.FormBorderStyle = FormBorderStyle.FixedDialog;
            this.MinimizeBox = false;
            this.MaximizeBox = false;
            this.ShowInTaskbar = false;
            this.ClientSize = new Size(540, 220);

            this.list = new ListBox
            {
                Dock = DockStyle.Fill, IntegralHeight = false, HorizontalScrollbar = true,
            };
            foreach (var row in rows) this.list.Items.Add(row);
            this.list.SelectedIndex = 0;
            this.list.MouseDoubleClick += (_, e) =>
            {
                if (this.list.IndexFromPoint(e.Location) != ListBox.NoMatches)
                    this.AcceptButton?.PerformClick();
            };

            var copyEqref = new Button { Text = UiStrings.Current.CopyEqref, AutoSize = true };
            var copyRef = new Button { Text = UiStrings.Current.CopyRef, AutoSize = true };
            var add = new Button { Text = UiStrings.Current.AddLabelButton, AutoSize = true };
            var close = new Button { Text = UiStrings.Current.Close, AutoSize = true, DialogResult = DialogResult.Cancel };
            copyEqref.Click += (_, _) => Copy(EquationReferenceStyle.Parenthesized);
            copyRef.Click += (_, _) => Copy(EquationReferenceStyle.Number);
            add.Click += (_, _) =>
            {
                if (this.list.SelectedItem is not NumberedRow row || row.Label is not null) return;
                using var dialog = new AddLabelDialog(application, row);
                if (dialog.ShowDialog(this) != DialogResult.OK) return;
                var index = this.list.SelectedIndex;
                this.list.Items[index] = new NumberedRow(row.Number, dialog.Label, row.NumberRange);
                this.list.SelectedIndex = index;
                UpdateButtons();
            };
            this.list.SelectedIndexChanged += (_, _) => UpdateButtons();
            void UpdateButtons()
            {
                var row = this.list.SelectedItem as NumberedRow;
                copyEqref.Enabled = copyRef.Enabled = row?.Label is not null;
                add.Enabled = row is not null && row.Label is null;
                this.AcceptButton = add.Enabled ? add : copyEqref;
            }
            UpdateButtons();
            this.CancelButton = close;

            var buttons = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, WrapContents = false };
            buttons.Controls.AddRange([copyEqref, copyRef, add, close]);
            var layout = new TableLayoutPanel
            {
                Dock = DockStyle.Fill, Padding = new Padding(10), ColumnCount = 1, RowCount = 2,
            };
            layout.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
            layout.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            layout.Controls.Add(this.list, 0, 0);
            layout.Controls.Add(buttons, 0, 1);
            this.Controls.Add(layout);
            this.ActiveControl = this.list;
        }

        private void Copy(EquationReferenceStyle style)
        {
            try
            {
                if (this.list.SelectedItem is not NumberedRow row || row.Label is null) return;
                Clipboard.SetText(EquationReference.Format(row.Label, style), TextDataFormat.UnicodeText);
                Close();
            }
            catch (Exception exception)
            {
                DebugLog.Exception("Copy", exception);
                MessageBox.Show(this, UiStrings.Current.UnexpectedError + "\n" + exception.Message,
                    UiStrings.Current.LabelsWindowTitle, MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }

    private sealed class AddLabelDialog : Form
    {
        private readonly TextBox entry = new() { Dock = DockStyle.Fill };
        internal string Label => this.entry.Text;

        internal AddLabelDialog(Word.Application application, NumberedRow row)
        {
            this.Text = UiStrings.Current.AddLabelTitle;
            this.Font = SystemFonts.MessageBoxFont;
            this.AutoScaleMode = AutoScaleMode.Font;
            this.StartPosition = FormStartPosition.CenterParent;
            this.FormBorderStyle = FormBorderStyle.FixedDialog;
            this.MinimizeBox = false;
            this.MaximizeBox = false;
            this.ShowInTaskbar = false;
            this.ClientSize = new Size(360, 135); // two prompt lines
            var ok = new Button { Text = UiStrings.Current.Ok, AutoSize = true };
            var cancel = new Button { Text = UiStrings.Current.Cancel, AutoSize = true, DialogResult = DialogResult.Cancel };
            ok.Click += (_, _) =>
            {
                string? message;
                try
                {
                    message = AddLabel(application, row, this.Label);
                }
                catch (Exception exception)
                {
                    DebugLog.Exception("AddLabel", exception);
                    message = UiStrings.Current.UnexpectedError + "\n" + exception.Message;
                }
                if (message is null)
                {
                    this.DialogResult = DialogResult.OK;
                    Close();
                    return;
                }
                MessageBox.Show(this, message, this.Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
                this.entry.Focus();
                this.entry.SelectAll();
            };
            this.AcceptButton = ok;
            this.CancelButton = cancel;
            var buttons = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill, WrapContents = false };
            buttons.Controls.AddRange([ok, cancel]);
            var layout = new TableLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(10), ColumnCount = 1, RowCount = 3 };
            // A read-only text box, not a Label: Label draws math italic tag letters (U+1D400 and up) as empty boxes,
            // while the native edit control falls back to a font that has them, as the window's list box does.
            var prompt = new TextBox
            {
                Text = string.Format(UiStrings.Current.AddLabelPrompt, row.Number).Replace("\n", Environment.NewLine),
                Multiline = true, ReadOnly = true, BorderStyle = BorderStyle.None, TabStop = false,
                BackColor = this.BackColor, Dock = DockStyle.Fill, Height = (this.Font.Height * 2) + 4,
            };
            layout.Controls.Add(prompt, 0, 0);
            layout.Controls.Add(this.entry, 0, 1);
            layout.Controls.Add(buttons, 0, 2);
            this.Controls.Add(layout);
            this.ActiveControl = this.entry;
        }
    }
}
