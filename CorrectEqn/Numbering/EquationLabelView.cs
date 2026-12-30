#nullable enable
using CorrectEqn.Conversion;
using CorrectEqn.Core;
using CorrectEqn.Core.Numbering;
using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.Numbering;

internal sealed class NumberedRow(string number, string? label, Word.Range numberRange, Word.Range equationRange)
{
    internal string Number { get; } = number;
    internal string? Label { get; } = label;
    internal Word.Range NumberRange { get; } = numberRange;
    internal Word.Range EquationRange { get; } = equationRange;
    public override string ToString() => $"({this.Number})  {this.Label ?? UiStrings.Current.NoLabel}";
}

internal static class EquationLabelView
{
    internal static IReadOnlyList<NumberedRow> ReadRows(Word.Range range)
    {
        var rows = new List<NumberedRow>();
        foreach (Word.OMath equation in range.OMaths)
        {
            var function = FindEquationArray(equation);
            if (function is null) continue;
            // OMathArgs has no enumerator in the interop assembly.
            var arguments = function.EqArray.E;
            var equationRange = equation.Range;
            for (var index = 1; index <= arguments.Count; index++)
            {
                if (ReadRow(arguments.Item(index), equationRange) is { } row) rows.Add(row);
            }
        }
        return rows.OrderBy(row => row.NumberRange.Start).ToList().AsReadOnly();
    }

    private static Word.OMathFunction? FindEquationArray(Word.OMath equation)
    {
        Word.OMathFunction? array = null;
        foreach (Word.OMathFunction function in equation.Functions)
        {
            var type = function.Type;
            if (type == Word.WdOMathFunctionType.wdOMathFunctionText)
            {
                var range = function.Range;
                if (ContainsOnlyShapeAnchors(range) || ContainsOnlyControlMarks(range)) continue;
            }
            if (type != Word.WdOMathFunctionType.wdOMathFunctionEqArray || array is not null) return null;
            array = function;
        }
        return array;
    }

    // Word reports the marks of a control around an equation as text functions.
    private static bool ContainsOnlyControlMarks(Word.Range range)
    {
        var start = range.Start;
        var end = range.End;
        if (start >= end || !string.IsNullOrEmpty(range.Text)) return false;
        var marks = new HashSet<int>();
        foreach (Word.ContentControl control in range.ContentControls)
        {
            var contents = control.Range;
            marks.Add(contents.Start - 1);
            marks.Add(contents.End);
        }
        for (var position = start; position < end; position++)
        {
            if (!marks.Contains(position)) return false;
        }
        return true;
    }

    private static bool ContainsOnlyShapeAnchors(Word.Range range)
    {
        if (range.Text is not null) return false;
        // Each shape anchor occupies one document position.
        var length = range.End - range.Start;
        return length > 0 && range.ShapeRange.Count == length;
    }

    private static NumberedRow? ReadRow(Word.OMath row, Word.Range equationRange)
    {
        var rowRange = row.Range;
        var number = RangeAfterSeparator(row, rowRange);
        if (number is null) return null;
        if (OverlapsMathObject(row, number) || HoldsUndrawnText(row, number)) return null;
        if (!TryNarrowNumber(row, number)) return null;
        var label = FindLabel(rowRange);
        return new NumberedRow(number.Text, label, number, equationRange);
    }

    // Word's separator: the first # in a math text item of the row; normal-text items and boxes are never searched.
    private static Word.Range? RangeAfterSeparator(Word.OMath row, Word.Range rowRange)
    {
        foreach (Word.OMathFunction part in row.Functions)
        {
            if (part.Type != Word.WdOMathFunctionType.wdOMathFunctionText) continue;
            var item = part.Range;
            var number = item.Duplicate;
            // Use document positions: field codes are absent from Range.Text.
            for (var position = item.Start; position < item.End; position++)
            {
                number.SetRange(position, position + 1);
                if (number.Text != "#") continue;
                if (number.End == rowRange.End) return null;
                number.SetRange(number.End, rowRange.End);
                return number;
            }
        }
        return null;
    }

    // Word draws no # or & in a math text item after the separator.
    private static bool HoldsUndrawnText(Word.OMath row, Word.Range number)
    {
        foreach (Word.OMathFunction part in row.Functions)
        {
            if (part.Type != Word.WdOMathFunctionType.wdOMathFunctionText) continue;
            var item = part.Range;
            var start = Math.Max(item.Start, number.Start);
            var end = Math.Min(item.End, number.End);
            if (start >= end) continue;
            // Positions are relative to the story: Document.Range would address the main text.
            var piece = number.Duplicate;
            piece.SetRange(start, end);
            var text = piece.Text;
            if (text is not null && (text.IndexOf('#') >= 0 || text.IndexOf('&') >= 0)) return true;
        }
        return false;
    }

    private static bool OverlapsMathObject(Word.OMath row, Word.Range number)
    {
        foreach (Word.OMathFunction part in row.Functions)
        {
            if (part.Type is not (Word.WdOMathFunctionType.wdOMathFunctionText or Word.WdOMathFunctionType.wdOMathFunctionNormalText)
                && part.Range.Start < number.End && part.Range.End > number.Start)
                return true;
        }
        return false;
    }

    private static bool TryNarrowNumber(Word.OMath row, Word.Range number)
    {
        if (number.Fields.Count != 0)
        {
            if (number.Fields.Count != 1) return false;
            var field = number.Fields[1];
            if (!EquationFields.IsEquationSequence(field)) return false;
            number.SetRange(field.Code.Start - 1, field.Result.End + 1);
            return true;
        }

        var text = number.Text;
        if (string.IsNullOrEmpty(text)) return false;
        // Parentheses in normal text belong to a \tag* number.
        if (text.Length > 2 && text.StartsWith("(", StringComparison.Ordinal) && text.EndsWith(")", StringComparison.Ordinal)
            && InMathText(row, number.Start) && InMathText(row, number.End - 1))
            number.SetRange(number.Start + 1, number.End - 1);
        return true;
    }

    private static bool InMathText(Word.OMath row, int position)
    {
        foreach (Word.OMathFunction part in row.Functions)
        {
            if (part.Type == Word.WdOMathFunctionType.wdOMathFunctionText && part.Range.Start <= position && position < part.Range.End)
                return true;
        }
        return false;
    }

    private static string? FindLabel(Word.Range rowRange)
    {
        foreach (Word.Bookmark bookmark in rowRange.Bookmarks)
        {
            if (bookmark.Range.Start < rowRange.Start || bookmark.Range.End > rowRange.End) continue;
            var label = EquationLabels.LabelOf(bookmark.Name);
            if (label is not null) return label;
        }
        return null;
    }

    private static void SetUpDialog(Form dialog, string title, Size clientSize)
    {
        dialog.Text = title;
        dialog.Icon = AppIcon.Icon;
        dialog.Font = SystemFonts.MessageBoxFont;
        dialog.AutoScaleMode = AutoScaleMode.Font;
        dialog.StartPosition = FormStartPosition.CenterParent;
        dialog.FormBorderStyle = FormBorderStyle.FixedDialog;
        dialog.MinimizeBox = false;
        dialog.MaximizeBox = false;
        dialog.ShowInTaskbar = false;
        dialog.ClientSize = clientSize;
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

    internal static string? RenameLabel(Word.Application application, NumberedRow row, string label)
    {
        if (string.Equals(label, row.Label, StringComparison.Ordinal)) return null;
        var strings = UiStrings.Current;
        if (label.Length == 0) return strings.EmptyLabel;
        if (!EquationLabels.IsReferable(label)) return string.Format(strings.LabelNotReferable, label);
        if (!EquationLabels.TryGetBookmarkName(label, out var name)) return string.Format(strings.LabelTooLong, label);
        var document = row.NumberRange.Document;
        var bookmarks = document.Bookmarks;
        if (bookmarks.Exists(name)) return string.Format(strings.LabelAlreadyUsed, label);
        if (document.TrackRevisions) return strings.RenameWhileTracking;
        if (ConversionTarget.HasUnstablePageBreak(document)) return strings.UnstablePageBreak;

        // ReadRows obtained the label from a valid bookmark name.
        EquationLabels.TryGetBookmarkName(row.Label!, out var oldName);
        var targets = new List<(Word.Field Field, bool Page)>();
        var refusal = FindRenameTargets(document, row, oldName!, targets);
        if (refusal is not null) return refusal;

        var code = EquationFields.ReferenceCode(name, page: false);
        var pageCode = EquationFields.ReferenceCode(name, page: true);
        var undo = application.UndoRecord;
        undo.StartCustomRecord(strings.RenameUndoEntry);
        try
        {
            bookmarks.Add(name, bookmarks[oldName].Range);
            // The result already shows the right number. Updating the field here is expensive.
            foreach (var (field, page) in targets) field.Code.Text = page ? pageCode : code;
            bookmarks[oldName].Delete();
        }
        finally
        {
            undo.EndCustomRecord();
        }
        return null;
    }

    private static string? FindRenameTargets(Word.Document document, NumberedRow row, string oldName,
        List<(Word.Field Field, bool Page)> targets)
    {
        var trackedChanges = false;
        var otherFields = false;
        var targetCode = EquationFields.ReferenceCode(oldName, page: false);
        var pageTargetCode = EquationFields.ReferenceCode(oldName, page: true);
        foreach (var story in EquationFields.Stories(document))
        {
            var firstTarget = targets.Count;
            foreach (Word.Field field in story.Fields)
            {
                var code = field.Code.Text ?? "";
                var type = field.Type;
                if (type == Word.WdFieldType.wdFieldRef && code == targetCode)
                    targets.Add((field, false));
                else if (type == Word.WdFieldType.wdFieldPageRef && code == pageTargetCode)
                    targets.Add((field, true));
                else if (EquationFieldCodes.MentionsBookmark(code, oldName))
                    otherFields = true;
            }

            trackedChanges |= HasTrackedChanges(story, row.EquationRange, targets, firstTarget);
        }
        if (trackedChanges) return string.Format(UiStrings.Current.RenameTrackedChanges, row.Label);
        return otherFields ? string.Format(UiStrings.Current.RenameOtherFields, row.Label, oldName) : null;
    }

    private static bool HasTrackedChanges(Word.Range story, Word.Range equation, List<(Word.Field Field, bool Page)> targets, int firstTarget)
    {
        var containsEquation = equation.InStory(story);
        if (!containsEquation && firstTarget == targets.Count) return false;
        var revisions = story.Revisions;
        if (revisions.Count == 0) return false;

        // Positions are local to a story. Reading Revisions on every field range is prohibitively slow.
        var spans = new List<(int Start, int End)>();
        foreach (Word.Revision revision in revisions)
        {
            var range = revision.Range;
            spans.Add((range.Start, range.End));
        }
        bool Overlaps(int start, int end) => spans.Any(span => span.Start < end && span.End > start);

        if (containsEquation && Overlaps(equation.Start, equation.End)) return true;
        for (var i = firstTarget; i < targets.Count; i++)
        {
            var field = targets[i].Field;
            if (Overlaps(field.Code.Start - 1, field.Result.End + 1)) return true;
        }
        return false;
    }

    internal static void Show(Word.Application application)
    {
        try
        {
            var equations = application.Selection.Range.OMaths;
            var owner = WordDialog.OwnerOf(application);
            if (equations.Count == 0)
            {
                Messages.Show(owner, UiStrings.Current.NoEquationAtCursor, UiStrings.Current.LabelsWindowTitle,
                    MessageBoxIcon.Error);
                return;
            }

            var rows = ReadRows(application.Selection.Range);

            if (rows.Count == 0)
            {
                Messages.Show(owner, UiStrings.Current.NoNumberedEquation, UiStrings.Current.LabelsWindowTitle,
                    MessageBoxIcon.Information);
                return;
            }

            using var window = new LabelsWindow(application, rows);
            WordDialog.Show(application, window);
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.ShowError(Messages.Unexpected(exception));
        }
    }

    private sealed class LabelsWindow : Form
    {
        private readonly ListBox list;

        internal LabelsWindow(Word.Application application, IEnumerable<NumberedRow> rows)
        {
            SetUpDialog(this, UiStrings.Current.LabelsWindowTitle, new Size(600, 220));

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
            var rename = new Button { Text = UiStrings.Current.RenameLabelButton, AutoSize = true };
            var close = new Button { Text = UiStrings.Current.Close, AutoSize = true, DialogResult = DialogResult.Cancel };
            copyEqref.Click += (_, _) => Copy(EquationReferenceStyle.Parenthesized);
            copyRef.Click += (_, _) => Copy(EquationReferenceStyle.Number);
            add.Click += EditLabel;
            rename.Click += EditLabel;
            void EditLabel(object? sender, EventArgs e)
            {
                if (this.list.SelectedItem is not NumberedRow row) return;
                if (row.Label is not null && IsTracking(row)) return;
                using var dialog = new LabelDialog(application, row);
                if (dialog.ShowDialog(this) != DialogResult.OK) return;
                var index = this.list.SelectedIndex;
                this.list.Items[index] = new NumberedRow(row.Number, dialog.Label, row.NumberRange, row.EquationRange);
                this.list.SelectedIndex = index;
                UpdateButtons();
                if (row.Label is not null) this.list.Focus();
            }
            this.list.SelectedIndexChanged += (_, _) => UpdateButtons();
            void UpdateButtons()
            {
                var row = this.list.SelectedItem as NumberedRow;
                copyEqref.Enabled = copyRef.Enabled = rename.Enabled = row?.Label is not null;
                add.Enabled = row is not null && row.Label is null;
                this.AcceptButton = add.Enabled ? add : copyEqref;
            }
            UpdateButtons();
            this.CancelButton = close;

            var buttons = new FlowLayoutPanel { Dock = DockStyle.Fill, AutoSize = true, WrapContents = false };
            buttons.Controls.AddRange([copyEqref, copyRef, add, rename, close]);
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

        // Refuses a rename before its dialog opens; RenameLabel checks again.
        private bool IsTracking(NumberedRow row)
        {
            string message;
            try
            {
                if (!row.NumberRange.Document.TrackRevisions) return false;
                message = UiStrings.Current.RenameWhileTracking;
            }
            catch (Exception exception)
            {
                DebugLog.Exception(exception);
                message = Messages.Unexpected(exception);
            }
            Messages.Show(this, message, UiStrings.Current.RenameLabelTitle, MessageBoxIcon.Error);
            return true;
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
                DebugLog.Exception(exception);
                Messages.Show(this, Messages.Unexpected(exception),
                    UiStrings.Current.LabelsWindowTitle, MessageBoxIcon.Error);
            }
        }
    }

    private sealed class LabelDialog : Form
    {
        private readonly TextBox entry = new() { Dock = DockStyle.Fill };
        internal string Label => this.entry.Text;

        internal LabelDialog(Word.Application application, NumberedRow row)
        {
            var strings = UiStrings.Current;
            var rename = row.Label is not null;
            var title = rename ? strings.RenameLabelTitle : strings.AddLabelTitle;
            var promptText = rename ? string.Format(strings.RenameLabelPrompt, row.Number, row.Label)
                : string.Format(strings.AddLabelPrompt, row.Number);
            var width = rename ? Math.Max(360, TextRenderer.MeasureText(promptText, SystemFonts.MessageBoxFont,
                Size.Empty, TextFormatFlags.NoPrefix).Width + 32) : 360;
            SetUpDialog(this, title, new Size(width, 135)); // two prompt lines
            var ok = new Button { Text = UiStrings.Current.Ok, AutoSize = true };
            var cancel = new Button { Text = UiStrings.Current.Cancel, AutoSize = true, DialogResult = DialogResult.Cancel };
            ok.Click += (_, _) =>
            {
                string? message;
                try
                {
                    message = rename ? RenameWithWaitCursor(application, row) : AddLabel(application, row, this.Label);
                }
                catch (Exception exception)
                {
                    DebugLog.Exception(exception);
                    message = Messages.Unexpected(exception);
                }
                if (message is null)
                {
                    this.DialogResult = DialogResult.OK;
                    Close();
                    return;
                }
                Messages.Show(this, message, this.Text, MessageBoxIcon.Error);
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
                Text = promptText.Replace("\n", Environment.NewLine),
                Multiline = true, ReadOnly = true, BorderStyle = BorderStyle.None, TabStop = false,
                BackColor = this.BackColor, Dock = DockStyle.Fill, Height = (this.Font.Height * 2) + 4,
            };
            layout.Controls.Add(prompt, 0, 0);
            layout.Controls.Add(this.entry, 0, 1);
            layout.Controls.Add(buttons, 0, 2);
            this.Controls.Add(layout);
            this.ActiveControl = this.entry;
            if (rename)
            {
                this.entry.Text = row.Label;
                this.entry.SelectAll();
            }
        }

        private string? RenameWithWaitCursor(Word.Application application, NumberedRow row)
        {
            var cursor = Cursor.Current;
            try
            {
                this.UseWaitCursor = true;
                Cursor.Current = Cursors.WaitCursor;
                return RenameLabel(application, row, this.Label);
            }
            finally
            {
                this.UseWaitCursor = false;
                Cursor.Current = cursor;
            }
        }
    }
}
