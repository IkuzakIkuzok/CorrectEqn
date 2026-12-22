#nullable enable
using CorrectEqn.Core.Editor;
using CorrectEqn.Diagnostics;
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace CorrectEqn.Editor;

internal sealed class EditorHighlighter : IDisposable
{
    private const int EM_GETEVENTMASK = 0x0400 + 59;
    private const int EM_GETOLEINTERFACE = 0x0400 + 60;
    private const int EM_SETEVENTMASK = 0x0400 + 69;
    private const int ENM_CHANGE = 1;
    private const int tomSuspend = -9999995;
    private const int tomResume = -9999994;
    private const int tomAutoColor = -9999997;

    private readonly LatexTextBox box;
    private readonly EditorAppearance appearance;
    private readonly int defaultForeground;
    private readonly int highlight;
    private readonly Timer retry = new() { Interval = 100 };
    private BracketPair? highlighted;
    private bool busy;
    private bool pending;
    private bool needsRecolor;
    private int handleVersion;

    internal EditorHighlighter(LatexTextBox box, EditorAppearance appearance)
    {
        this.box = box;
        this.appearance = appearance;
        this.defaultForeground = appearance.Foreground is { } color ? ColorTranslator.ToWin32(color) : tomAutoColor;
        this.highlight = ColorTranslator.ToWin32(appearance.BracketBackground);
        box.TextChanged += RequestRecolor;
        box.HandleCreated += RequestRecolor;
        box.SelectionChanged += SelectionChanged;
        box.HandleDestroyed += HandleDestroyed;
        this.retry.Tick += RequestRefresh;
    }

    public void Dispose()
    {
        this.box.TextChanged -= RequestRecolor;
        this.box.HandleCreated -= RequestRecolor;
        this.box.SelectionChanged -= SelectionChanged;
        this.box.HandleDestroyed -= HandleDestroyed;
        this.handleVersion++;
        this.retry.Dispose();
    }

    private void HandleDestroyed(object? sender, EventArgs e)
    {
        this.handleVersion++;
        this.pending = false;
        this.highlighted = null;
        this.retry.Stop();
    }

    private void RequestRecolor(object? sender, EventArgs e)
    {
        // Replacing text with the same characters can still change their formatting.
        this.needsRecolor = true;
        RequestRefresh(sender, e);
    }

    private void SelectionChanged(object? sender, EventArgs e)
    {
        // A key can arrive before BeginInvoke, even when replacing a highlighted selection.
        Format(refresh: false);
        RequestRefresh(sender, e);
    }

    private void RequestRefresh(object? sender, EventArgs e)
    {
        if (this.pending || this.busy || !this.box.IsHandleCreated || this.box.IsDisposed) return;
        try
        {
            this.retry.Stop();
            this.pending = true;
            var version = this.handleVersion;
            this.box.BeginInvoke(new Action(() =>
            {
                if (version != this.handleVersion) return;
                this.pending = false;
                Format(refresh: true);
            }));
        }
        catch (Exception exception)
        {
            this.pending = false;
            DebugLog.Exception(exception);
        }
    }

    private void Format(bool refresh)
    {
        if (this.busy || !this.box.IsHandleCreated || this.box.IsDisposed) return;
        this.busy = true;
        try
        {
            if (this.box.IsComposing)
            {
                if (refresh) this.retry.Start();
                return;
            }

            var handle = this.box.Handle;
            var document = GetOleInterface(handle);
            try
            {
                ApplyFormatting(handle, (ITextDocument)document, refresh);
            }
            finally
            {
                Marshal.ReleaseComObject(document);
            }
        }
        catch (Exception exception)
        {
            // TOM can throw COMException. Formatting failures must never interrupt editing.
            DebugLog.Exception(exception);
        }
        finally
        {
            this.busy = false;
        }
    }

    private void ApplyFormatting(IntPtr handle, ITextDocument document, bool refresh)
    {
        var mask = SendMessage(handle, EM_GETEVENTMASK, IntPtr.Zero, IntPtr.Zero);
        SendMessage(handle, EM_SETEVENTMASK, IntPtr.Zero, (IntPtr)(mask.ToInt64() & ~ENM_CHANGE));
        try
        {
            document.Undo(tomSuspend);
            try
            {
                UpdateColors(document, refresh);
            }
            finally
            {
                document.Undo(tomResume);
            }
        }
        finally
        {
            SendMessage(handle, EM_SETEVENTMASK, IntPtr.Zero, mask);
        }
    }

    private void UpdateColors(ITextDocument document, bool refresh)
    {
        var length = this.box.TextLength;
        var highContrast = SystemInformation.HighContrast;
        string? text = null;
        if (refresh)
        {
            if (this.needsRecolor && !highContrast)
            {
                text = this.box.Text;
                Recolor(document, text);
                this.needsRecolor = false;
            }
            // Undo and redo can restore old backgrounds anywhere in the text.
            SetColors(document.Range(0, length), background: tomAutoColor);
        }
        else if (this.highlighted is { } previous)
        {
            SetBackground(previous, tomAutoColor);
        }
        this.highlighted = null;
        if (this.box.SelectionLength != 0) return;
        if (refresh && !highContrast &&
            BracketMatch.Find(text ?? this.box.Text, this.box.SelectionStart) is { } pair)
        {
            SetBackground(pair, this.highlight);
            this.highlighted = pair;
        }
        SetColors(document.Selection, foreground: highContrast ? null : this.defaultForeground, background: tomAutoColor);

        void SetBackground(BracketPair brackets, int color)
        {
            var openEnd = brackets.OpenStart + brackets.OpenLength;
            var closeEnd = brackets.CloseStart + brackets.CloseLength;
            if (openEnd <= length) SetColors(document.Range(brackets.OpenStart, openEnd), background: color);
            if (closeEnd <= length) SetColors(document.Range(brackets.CloseStart, closeEnd), background: color);
        }
    }

    private void Recolor(ITextDocument document, string text)
    {
        document.Freeze();
        try
        {
            SetColors(document.Range(0, text.Length), foreground: this.defaultForeground);
            foreach (var span in LatexHighlight.Scan(text))
            {
                var color = span.Kind switch
                {
                    HighlightKind.Command => this.appearance.CommandForeground,
                    HighlightKind.Environment => this.appearance.EnvironmentForeground,
                    HighlightKind.Syntax => this.appearance.SyntaxForeground,
                    HighlightKind.Comment => this.appearance.CommentForeground,
                    _ => throw new InvalidOperationException(),
                };
                var foreground = ColorTranslator.ToWin32(color);
                SetColors(document.Range(span.Start, span.Start + span.Length), foreground: foreground);
            }
        }
        finally
        {
            document.Unfreeze();
        }
    }

    // Take ownership of the range (including the insertion point). RichEdit updates every live range on edits.
    private static void SetColors(ITextRange range, int? foreground = null, int? background = null)
    {
        try
        {
            var font = range.Font;
            try
            {
                if (foreground is { } fore) font.ForeColor = fore;
                if (background is { } back) font.BackColor = back;
            }
            finally
            {
                Marshal.ReleaseComObject(font);
            }
        }
        finally
        {
            Marshal.ReleaseComObject(range);
        }
    }

    private static object GetOleInterface(IntPtr handle)
    {
        SendMessage(handle, EM_GETOLEINTERFACE, IntPtr.Zero, out var pointer);
        if (pointer == IntPtr.Zero) throw new COMException("RichEdit did not return its OLE interface.");
        try
        {
            return Marshal.GetObjectForIUnknown(pointer);
        }
        finally
        {
            Marshal.Release(pointer);
        }
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wParam, out IntPtr lParam);

    // TOM dual interfaces in vtable order, through the last member we use.
    [ComImport, Guid("8CC497C0-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
    private interface ITextDocument
    {
        string Name { get; }
        ITextRange Selection { get; }
        int StoryCount { get; }
        object StoryRanges { get; }
        int Saved { get; set; }
        float DefaultTabStop { get; set; }
        void New();
        void Open(ref object value, int flags, int codePage);
        void Save(ref object value, int flags, int codePage);
        int Freeze();
        int Unfreeze();
        void BeginEditCollection();
        void EndEditCollection();
        int Undo(int count);
        int Redo(int count);
        ITextRange Range(int start, int end);
    }

    [ComImport, Guid("8CC497C2-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
    private interface ITextRange
    {
        string Text { get; set; }
        int Char { get; set; }
        ITextRange Duplicate { get; }
        ITextRange FormattedText { get; set; }
        int Start { get; set; }
        int End { get; set; }
        ITextFont Font { get; set; }
    }

    [ComImport, Guid("8CC497C3-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
    private interface ITextFont
    {
        ITextFont Duplicate { get; set; }
        int CanChange();
        int IsEqual(ITextFont font);
        void Reset(int value);
        int Style { get; set; }
        int AllCaps { get; set; }
        int Animation { get; set; }
        int BackColor { get; set; }
        int Bold { get; set; }
        int Emboss { get; set; }
        int ForeColor { get; set; }
    }
}
