#nullable enable
using CorrectEqn.Core.Editor;
using System;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;

namespace CorrectEqn.Editor;

internal sealed class EditorCompletionList : ListBox
{
    private const int WM_MOUSEACTIVATE = 0x0021;
    private const int MA_NOACTIVATE = 3;
    private const int WM_LBUTTONDOWN = 0x0201;
    private const int WM_LBUTTONDBLCLK = 0x0203;

    private readonly LatexTextBox input;
    private LatexVocabulary? vocabulary;
    private CompletionContext? context;

    internal EditorCompletionList(LatexTextBox input)
    {
        this.input = input;
        SetStyle(ControlStyles.Selectable, false);
        this.TabStop = false;
        this.Visible = false;
        this.IntegralHeight = false;
        this.BorderStyle = BorderStyle.FixedSingle;
        this.Font = input.Font;
        input.TextChanged += (_, _) => UpdateList();
        input.SelectionChanged += (_, _) => UpdateList();
        input.Leave += (_, _) => Dismiss();
        input.HScroll += (_, _) => Dismiss();
        input.VScroll += (_, _) => Dismiss();
        input.Resize += (_, _) => Dismiss();
    }

    internal void SetVocabulary(LatexVocabulary vocabulary)
    {
        this.vocabulary = vocabulary;
        UpdateList();
    }

    internal void Dismiss()
    {
        this.context = null;
        Hide();
    }

    private void UpdateList()
    {
        if (this.vocabulary is null || !this.input.IsHandleCreated || FindForm()?.ActiveControl != this.input
            || this.input.IsComposing)
        {
            Dismiss();
            return;
        }

        var next = LatexCompletion.Find(this.input.Text, this.input.SelectionStart, this.input.SelectionLength, this.vocabulary);
        if (next is null || !Place(next))
        {
            Dismiss();
            return;
        }

        this.context = next;
        BeginUpdate();
        try
        {
            this.Items.Clear();
            this.Items.AddRange([.. next.Names]);
            this.SelectedIndex = 0;
        }
        finally
        {
            EndUpdate();
        }
        Show();
    }

    private bool Place(CompletionContext next)
    {
        // Measure the native list's rows and borders even on the first use.
        if (!this.IsHandleCreated) CreateHandle();
        var client = this.input.ClientSize;
        var start = this.input.GetPositionFromCharIndex(next.Start);
        var bottom = start.Y + this.input.Font.Height;
        var borders = this.Height - this.ClientSize.Height;
        var wanted = Math.Min(8, next.Names.Count);
        var below = (client.Height - bottom - borders) / this.ItemHeight;
        var above = (start.Y - borders) / this.ItemHeight;
        var useBelow = below >= wanted || below >= above;
        var rows = Math.Min(wanted, useBelow ? below : above);
        if (rows <= 0 || client.Width <= 0 || bottom <= 0 || start.Y >= client.Height) return false;

        var height = (rows * this.ItemHeight) + borders;
        var width = next.Names.Max(name => TextRenderer.MeasureText(name, this.Font).Width)
            + (2 * SystemInformation.BorderSize.Width);
        if (rows < next.Names.Count) width += SystemInformation.VerticalScrollBarWidth;
        width = Math.Min(width, client.Width);
        var x = Math.Max(0, Math.Min(start.X, client.Width - width));
        var y = useBelow ? bottom : start.Y - height;
        var origin = this.Parent.PointToClient(this.input.PointToScreen(Point.Empty));
        SetBounds(origin.X + x, origin.Y + y, width, height);
        return true;
    }

    internal bool HandleKey(Keys key)
    {
        if (this.context is null) return false;
        if (this.input.IsComposing)
        {
            Dismiss();
            return false;
        }
        switch (key)
        {
            case Keys.Down:
                this.SelectedIndex = Math.Min(this.Items.Count - 1, this.SelectedIndex + 1);
                return true;
            case Keys.Up:
                this.SelectedIndex = Math.Max(0, this.SelectedIndex - 1);
                return true;
            case Keys.Tab:
            case Keys.Enter:
                Accept(this.SelectedIndex);
                return true;
            case Keys.Escape:
                Dismiss();
                return true;
            default:
                return false;
        }
    }

    private void Accept(int index)
    {
        if (this.context is not { } current || this.input.IsComposing) return;
        var edit = LatexCompletion.Accept(this.input.Text, this.input.SelectionStart, current, current.Names[index]);
        this.input.TryApplyEdit(edit);
        UpdateList();
    }

    protected override void WndProc(ref Message m)
    {
        // The native list box would take keyboard focus on mouse down, even with TabStop off.
        if (m.Msg == WM_MOUSEACTIVATE)
        {
            m.Result = (IntPtr)MA_NOACTIVATE;
            return;
        }
        if (m.Msg is WM_LBUTTONDOWN or WM_LBUTTONDBLCLK)
        {
            var index = IndexFromPoint(new Point((int)m.LParam));
            if (index != NoMatches) Accept(index);
            return;
        }
        base.WndProc(ref m);
    }
}
