#nullable enable
using CorrectEqn.Core.Editor;
using CorrectEqn.Diagnostics;
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace CorrectEqn.Editor;

internal sealed class BracketHighlighter : IDisposable
{
    private const int EM_GETEVENTMASK = 0x0400 + 59;
    private const int EM_GETOLEINTERFACE = 0x0400 + 60;
    private const int EM_SETEVENTMASK = 0x0400 + 69;
    private const int ENM_CHANGE = 1;
    private const int tomSuspend = -9999995;
    private const int tomResume = -9999994;
    private const int tomAutoColor = -9999997;

    private readonly LatexTextBox box;
    private readonly int highlight;
    private readonly Timer retry = new() { Interval = 100 };
    private BracketPair? highlighted;
    private bool busy;
    private bool pending;
    private int handleVersion;

    internal BracketHighlighter(LatexTextBox box, Color bracketBackground)
    {
        this.box = box;
        this.highlight = ColorTranslator.ToWin32(bracketBackground);
        box.TextChanged += RequestRefresh;
        box.SelectionChanged += SelectionChanged;
        box.HandleDestroyed += HandleDestroyed;
        this.retry.Tick += RequestRefresh;
    }

    public void Dispose()
    {
        this.box.TextChanged -= RequestRefresh;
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
            var document = GetDocument(handle);
            var mask = SendMessage(handle, EM_GETEVENTMASK, IntPtr.Zero, IntPtr.Zero);
            SendMessage(handle, EM_SETEVENTMASK, IntPtr.Zero, (IntPtr)(mask.ToInt64() & ~ENM_CHANGE));
            try
            {
                document.Undo(tomSuspend);
                try
                {
                    UpdateBackground(document, refresh);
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

    private void UpdateBackground(ITextDocument document, bool refresh)
    {
        var length = this.box.TextLength;
        if (refresh)
        {
            // Undo and redo can restore old backgrounds anywhere in the text.
            document.Range(0, length).Font.BackColor = tomAutoColor;
        }
        else if (this.highlighted is { } previous)
        {
            SetBackground(previous, tomAutoColor);
        }
        this.highlighted = null;
        if (this.box.SelectionLength != 0) return;
        if (refresh && !SystemInformation.HighContrast &&
            BracketMatch.Find(this.box.Text, this.box.SelectionStart) is { } pair)
        {
            SetBackground(pair, this.highlight);
            this.highlighted = pair;
        }
        document.Selection.Font.BackColor = tomAutoColor;

        void SetBackground(BracketPair brackets, int color)
        {
            var openEnd = brackets.OpenStart + brackets.OpenLength;
            var closeEnd = brackets.CloseStart + brackets.CloseLength;
            if (openEnd <= length) document.Range(brackets.OpenStart, openEnd).Font.BackColor = color;
            if (closeEnd <= length) document.Range(brackets.CloseStart, closeEnd).Font.BackColor = color;
        }
    }

    private static ITextDocument GetDocument(IntPtr handle)
    {
        SendMessage(handle, EM_GETOLEINTERFACE, IntPtr.Zero, out var pointer);
        if (pointer == IntPtr.Zero) throw new COMException("RichEdit did not return its OLE interface.");
        try
        {
            return (ITextDocument)Marshal.GetObjectForIUnknown(pointer);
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
    }
}
