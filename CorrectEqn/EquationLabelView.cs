using CorrectEqn.Core;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn;

internal static class EquationLabelView
{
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

            var rows = new List<LabelRow>();
            foreach (Word.OMath equation in equations)
            {
                foreach (Word.Bookmark bookmark in equation.Range.Bookmarks)
                {
                    var label = EquationLabels.LabelOf(bookmark.Name);
                    if (label is null) continue;
                    var range = bookmark.Range;
                    rows.Add(new LabelRow(range.Start, range.Text, label));
                }
            }

            if (rows.Count == 0)
            {
                MessageBox.Show(owner, UiStrings.Current.NoLabelsInEquation, UiStrings.Current.LabelsWindowTitle,
                    MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            using var window = new LabelsWindow(rows.OrderBy(row => row.Start));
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

    private sealed class LabelRow(int start, string number, string label)
    {
        internal int Start { get; } = start;
        internal string Label { get; } = label;
        public override string ToString() => $"({number})  {this.Label}";
    }

    private sealed class LabelsWindow : Form
    {
        private readonly ListBox list;

        internal LabelsWindow(IEnumerable<LabelRow> rows)
        {
            this.Text = UiStrings.Current.LabelsWindowTitle;
            this.Font = SystemFonts.MessageBoxFont;
            this.AutoScaleMode = AutoScaleMode.Font;
            this.StartPosition = FormStartPosition.CenterParent;
            this.FormBorderStyle = FormBorderStyle.FixedDialog;
            this.MinimizeBox = false;
            this.MaximizeBox = false;
            this.ShowInTaskbar = false;
            this.ClientSize = new Size(440, 220);

            this.list = new ListBox
            {
                Dock = DockStyle.Fill, IntegralHeight = false, HorizontalScrollbar = true,
            };
            foreach (var row in rows) this.list.Items.Add(row);
            this.list.SelectedIndex = 0;
            this.list.MouseDoubleClick += (_, e) =>
            {
                if (this.list.IndexFromPoint(e.Location) != ListBox.NoMatches)
                    Copy(EquationReferenceStyle.Parenthesized);
            };

            var copyEqref = new Button { Text = UiStrings.Current.CopyEqref, AutoSize = true };
            var copyRef = new Button { Text = UiStrings.Current.CopyRef, AutoSize = true };
            var close = new Button { Text = UiStrings.Current.Close, AutoSize = true, DialogResult = DialogResult.Cancel };
            copyEqref.Click += (_, _) => Copy(EquationReferenceStyle.Parenthesized);
            copyRef.Click += (_, _) => Copy(EquationReferenceStyle.Number);
            this.AcceptButton = copyEqref;
            this.CancelButton = close;

            var buttons = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, WrapContents = false };
            buttons.Controls.AddRange([copyEqref, copyRef, close]);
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
                if (this.list.SelectedItem is not LabelRow row) return;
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
}
