#nullable enable
using CorrectEqn.Conversion;
using CorrectEqn.Core;
using CorrectEqn.Core.Editor;
using CorrectEqn.UI;
using System;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;

namespace CorrectEqn.Editor;

internal sealed class EditorFindPanel : UserControl
{
    private readonly LatexTextBox input;
    private readonly EditorConditions conditions;
    private readonly Font fieldFont;
    private readonly Label findLabel = new() { AutoSize = true };
    private readonly Label replacementLabel = new() { AutoSize = true };
    private readonly Field find = new() { TabIndex = 0 };
    private readonly Field replacement = new() { TabIndex = 1 };
    private readonly CheckBox matchCase = new() { TabIndex = 2, Checked = true };
    private readonly RadioButton text = new() { TabIndex = 3, Checked = true };
    private readonly RadioButton structure = new() { TabIndex = 4 };
    private readonly Label message = new() { AutoEllipsis = true, UseMnemonic = false };
    private readonly Button[] actions;
    private readonly Button close;

    internal bool IsOpen { get; private set; }
    private bool Composing => this.find.Composing || this.replacement.Composing || this.input.IsComposing;

    internal EditorFindPanel(LatexTextBox input, EditorAppearance appearance, EditorConditions conditions, Font font)
    {
        this.input = input;
        this.conditions = conditions;
        this.Visible = false;
        this.TabStop = false;
        this.Font = font;
        this.fieldFont = new Font(appearance.FontFamily, font.SizeInPoints, FontStyle.Regular, GraphicsUnit.Point, appearance.CharSet);
        this.find.Font = this.replacement.Font = this.fieldFont;
        var ui = UiStrings.Current;
        this.findLabel.Text = this.find.AccessibleName = ui.EditorFindWhat;
        this.replacementLabel.Text = this.replacement.AccessibleName = ui.EditorReplaceWith;
        this.matchCase.Text = ui.EditorMatchCase;
        this.text.Text = ui.EditorTextMode;
        this.structure.Text = ui.EditorStructureMode;
        this.actions =
        [
            MakeButton(5, ui.EditorFindPrevious, () => Find(true)),
            MakeButton(6, ui.EditorFindNext, () => Find(false)),
            MakeButton(7, ui.EditorReplaceOne, () => Replace(false)),
            MakeButton(8, ui.EditorReplaceAll, () => Replace(true)),
        ];
        this.close = MakeButton(9, ui.EditorCloseFind, ClosePanel);
        this.Controls.AddRange([this.findLabel, this.find, this.replacementLabel, this.replacement,
            this.matchCase, this.text, this.structure, .. this.actions, this.close, this.message]);
        this.find.TextChanged += (_, _) =>
        {
            this.message.Text = "";
            foreach (var button in this.actions) button.Enabled = this.find.TextLength > 0;
        };
        foreach (var button in this.actions) button.Enabled = false;
        this.replacement.TextChanged += (_, _) => this.message.Text = "";
        this.matchCase.CheckedChanged += (_, _) => this.message.Text = "";
        this.structure.CheckedChanged += (_, _) =>
        {
            this.message.Text = "";
            this.matchCase.Enabled = !this.structure.Checked;
        };
        Resize += (_, _) => Arrange();
        Arrange();
    }

    private static Button MakeButton(int index, string label, Action click)
    {
        var button = new Button { TabIndex = index, Text = label };
        button.Click += (_, _) => click();
        return button;
    }

    // Keep the fields aligned, then wrap the options and the buttons independently.
    private void Arrange()
    {
        var width = this.ClientSize.Width;
        var column = Math.Max(this.findLabel.PreferredWidth, this.replacementLabel.PreferredWidth) + 6;
        var y = 0;
        PlaceField(this.findLabel, this.find);
        PlaceField(this.replacementLabel, this.replacement);
        PlaceRow([this.matchCase, this.text, this.structure]);
        PlaceRow([.. this.actions, this.close]);
        this.message.SetBounds(0, y, width, this.Font.Height + 4);
        this.Height = this.message.Bottom + 4;

        void PlaceField(Label label, Field field)
        {
            label.Location = new Point(0, y + 2);
            if (width < column + 60) y = label.Bottom + 2;
            var x = width < column + 60 ? 0 : column;
            field.SetBounds(x, y, Math.Max(1, width - x), field.PreferredHeight);
            y = field.Bottom + 4;
        }

        void PlaceRow(Control[] controls)
        {
            var x = 0;
            var bottom = y;
            foreach (var control in controls)
            {
                var size = control.GetPreferredSize(Size.Empty);
                if (x > 0 && x + size.Width > width)
                {
                    x = 0;
                    y = bottom;
                }
                control.SetBounds(x, y, size.Width, size.Height);
                x = control.Right + 6;
                bottom = Math.Max(bottom, control.Bottom + 4);
            }
            y = bottom;
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) this.fieldFont.Dispose();
        base.Dispose(disposing);
    }

    internal bool HandleKey(Keys key, Control? active)
    {
        switch (key)
        {
            case Keys.Control | Keys.H:
            case Keys.Control | Keys.Shift | Keys.H:
                if (this.Composing) return this.input.IsComposing;
                var field = this.find;
                if (active == this.input && this.input.SelectionLength > 0)
                {
                    var selected = this.input.SelectedText;
                    if (selected.IndexOfAny(['\r', '\n', '\v']) < 0)
                    {
                        this.find.Text = selected;
                        field = this.replacement;
                    }
                }
                if ((key & Keys.Shift) != 0) this.structure.Checked = true;
                else this.text.Checked = true;
                ShowPanel();
                field.Select();
                field.SelectAll();
                return true;
            case Keys.F3:
            case Keys.Shift | Keys.F3:
                if (this.Composing) return this.input.IsComposing;
                Find(key != Keys.F3);
                return true;
            case Keys.Escape when this.IsOpen:
                if (this.find.Composing || this.replacement.Composing) return false;
                ClosePanel();
                return true;
            case Keys.Enter or (Keys.Shift | Keys.Enter) when active == this && this.ActiveControl == this.find:
                if (this.Composing) return false;
                Find(key != Keys.Enter);
                return true;
            case Keys.Enter when active == this && this.ActiveControl == this.replacement:
                if (this.Composing) return false;
                Replace(false);
                return true;
            default:
                return false;
        }
    }

    private void ShowPanel()
    {
        if (this.IsOpen) return;
        // A hidden docked control can still have its initial width. Measure before raising the minimum height.
        this.Width = this.input.Width;
        this.IsOpen = true;
        this.find.ImeMode = this.replacement.ImeMode = ImeMode.Off;
        this.Visible = true;
        Arrange();
        FindForm()?.PerformLayout();
    }

    private void ClosePanel()
    {
        if (this.Composing) return;
        this.IsOpen = false;
        this.message.Text = "";
        this.Visible = false;
        this.input.Select();
        FindForm()?.PerformLayout();
    }

    private LatexFindOptions Options => new(this.structure.Checked ? LatexFindMode.Structure : LatexFindMode.Text,
        this.matchCase.Checked, this.conditions.CoversWholeParagraphs, this.conditions.Macros);

    private void Find(bool previous, bool afterReplace = false)
    {
        if (this.Composing || this.find.TextLength == 0) return;
        var result = LatexFind.Find(this.input.Text, this.find.Text, this.Options);
        if (Failed(result.Failure, result.FailurePosition)) return;
        this.message.Text = "";
        if (result.Matches.Count == 0)
        {
            if (!afterReplace) NotFound();
            return;
        }
        var start = this.input.SelectionStart;
        var end = start + this.input.SelectionLength;
        var span = previous ? result.Matches.LastOrDefault(m => m.Start < start)
            : result.Matches.FirstOrDefault(m => m.Start >= end);
        if (span.Length == 0)
        {
            span = previous ? result.Matches.Last() : result.Matches.First();
            if (this.IsOpen && !afterReplace)
                this.message.Text = previous ? UiStrings.Current.EditorFromEnd : UiStrings.Current.EditorFromStart;
        }
        this.input.Select(span.Start, span.Length);
        this.input.ScrollToCaret();
    }

    private void Replace(bool all)
    {
        if (this.Composing || this.find.TextLength == 0) return;
        var source = this.input.Text;
        var pattern = this.find.Text;
        var options = this.Options;
        var selection = new TextSpan(this.input.SelectionStart, this.input.SelectionLength);
        if (!all && !LatexFind.Find(source, pattern, options).Matches.Contains(selection))
        {
            Find(false);
            return;
        }
        var result = all ? LatexFind.ReplaceAll(source, pattern, this.replacement.Text, options)
            : LatexFind.ReplaceOne(source, pattern, this.replacement.Text, selection, options);
        if (Failed(result.Failure, result.FailurePosition)) return;
        if (result.Replaced > 0)
        {
            this.input.Select(result.Edit.Start, result.Edit.Length);
            this.input.SelectedText = result.EditText;
            this.input.Select(result.End, 0);
            this.input.ScrollToCaret();
        }
        else if (result.Skipped == 0)
        {
            NotFound();
            return;
        }
        var ui = UiStrings.Current;
        if (all)
        {
            this.message.Text = string.Format(ui.EditorReplaced, result.Replaced)
                + (result.Skipped == 0 ? "" : string.Format(ui.EditorSkipped, result.Skipped));
        }
        else
        {
            Find(false, afterReplace: true);
            if (result.Skipped > 0) this.message.Text = ui.EditorUnsafe;
        }
    }

    private void NotFound()
    {
        ShowPanel();
        this.message.Text = UiStrings.Current.EditorNotFound;
    }

    private bool Failed(LatexFindFailure failure, int position)
    {
        if (failure == LatexFindFailure.None) return false;
        ShowPanel();
        var ui = UiStrings.Current;
        var source = failure switch
        {
            LatexFindFailure.FindUnreadable => this.find.Text,
            LatexFindFailure.ReplacementUnreadable => this.replacement.Text,
            _ => this.input.Text,
        };
        var (line, column) = EquationSource.LineAndColumn(source, position);
        this.message.Text = failure switch
        {
            LatexFindFailure.FindUnreadable => string.Format(ui.EditorFindUnreadable, column),
            LatexFindFailure.ReplacementUnreadable => string.Format(ui.EditorReplacementUnreadable, column),
            LatexFindFailure.TextUnreadable => string.Format(ui.EditorTextUnreadable, line, column),
            _ => ui.EditorNotAnEquation,
        };
        return true;
    }

    // A plain TextBox has no RichEdit composition query. Only track messages sent to this field.
    private sealed class Field : TextBox
    {
        internal bool Composing { get; private set; }

        // Windows dialogs select an edit field's text when Tab moves into it.
        protected override void Select(bool directed, bool forward)
        {
            base.Select(directed, forward);
            if (directed) SelectAll();
        }

        protected override void WndProc(ref Message m)
        {
            const int WM_IME_STARTCOMPOSITION = 0x010D;
            const int WM_IME_ENDCOMPOSITION = 0x010E;
            if (m.Msg == WM_IME_STARTCOMPOSITION) this.Composing = true;
            base.WndProc(ref m);
            if (m.Msg == WM_IME_ENDCOMPOSITION) this.Composing = false;
        }
    }
}
