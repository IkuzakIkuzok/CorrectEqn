#nullable enable
using CorrectEqn.Core.Editor;
using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using System;
using System.ComponentModel;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace CorrectEqn.Editor;

internal sealed class LatexTextBox : RichTextBox
{
    private const int EM_GETIMECOMPMODE = 0x047A;
    private const int WM_IME_STARTCOMPOSITION = 0x010D;
    private const int EM_SETOPTIONS = 0x0400 + 77;
    private const int ECOOP_AND = 3;
    private const int ECO_AUTOWORDSELECTION = 1;
    private const int EM_GETLANGOPTIONS = 0x0400 + 121;
    private const int EM_SETLANGOPTIONS = 0x0400 + 120;
    private const int IMF_AUTOFONT = 0x2;
    private const int EM_SETCHARFORMAT = 0x0444;
    private const int SCF_DEFAULT = 0;
    private const int SCF_ALL = 4;
    private const int CFM_COLOR = 0x40000000;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct CHARFORMAT2W
    {
        public int cbSize, dwMask, dwEffects, yHeight, yOffset, crTextColor;
        public byte bCharSet, bPitchAndFamily;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string szFaceName;
        public short wWeight, sSpacing;
        public int crBackColor, lcid, dwReserved;
        public short sStyle, wKerning;
        public byte bUnderlineType, bAnimation, bRevAuthor, bUnderlineColor;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wParam, ref CHARFORMAT2W format);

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

    private readonly EditorAppearance appearance;
    private readonly Font editorFont;
    private readonly ImeCompositionState composition;
    private readonly EditorHighlighter highlighter;

    internal bool IsComposing => this.composition.IsComposing;
    internal EditorCompletionList? Completion { get; set; }
    internal Action<IDataObject> SetClipboard { get; set; } = data => Clipboard.SetDataObject(data, true);

    // Word uses TSF, which does not send the WM_IME composition messages.
    private bool QueryImeComposition() =>
        SendMessage(this.Handle, EM_GETIMECOMPMODE, IntPtr.Zero, IntPtr.Zero) != IntPtr.Zero;

    internal LatexTextBox() : this(EditorAppearance.Default) { }

    internal LatexTextBox(EditorAppearance appearance)
    {
        this.appearance = appearance;
        this.composition = new ImeCompositionState(() => this.IsHandleCreated && QueryImeComposition());
        this.editorFont = appearance.CreateFont();
        this.HideSelection = false;
        this.Font = this.editorFont;
        this.Multiline = true;
        this.AcceptsTab = false;
        this.WordWrap = false;
        this.ScrollBars = RichTextBoxScrollBars.Both;
        this.DetectUrls = false;
        this.ImeMode = ImeMode.Off;
        this.ContextMenuStrip = EditorContextMenu.Create(this, UiStrings.Current);
        this.highlighter = new EditorHighlighter(this, appearance);
    }

    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        // WinForms toggles automatic word selection on with ECOOP_XOR when it creates the handle.
        SendMessage(this.Handle, EM_SETOPTIONS, (IntPtr)ECOOP_AND, (IntPtr)(~ECO_AUTOWORDSELECTION));
        if (this.appearance.CharSet != 0)
        {
            var options = (int)SendMessage(this.Handle, EM_GETLANGOPTIONS, IntPtr.Zero, IntPtr.Zero);
            SendMessage(this.Handle, EM_SETLANGOPTIONS, IntPtr.Zero, (IntPtr)(options & ~IMF_AUTOFONT));
        }
        if (SystemInformation.HighContrast) return;
        if (this.appearance.Background is { } background) this.BackColor = background;
        if (this.appearance.Foreground is { } foreground)
        {
            // Setting ForeColor can lose the font when RichEdit creates or recreates the handle.
            var format = new CHARFORMAT2W
            {
                cbSize = Marshal.SizeOf<CHARFORMAT2W>(),
                dwMask = CFM_COLOR,
                crTextColor = ColorTranslator.ToWin32(foreground),
                szFaceName = "",
            };
            SendMessage(this.Handle, EM_SETCHARFORMAT, (IntPtr)SCF_ALL, ref format);
            SendMessage(this.Handle, EM_SETCHARFORMAT, (IntPtr)SCF_DEFAULT, ref format);
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            this.highlighter.Dispose();
            this.ContextMenuStrip?.Dispose();
            this.editorFont.Dispose();
        }
        base.Dispose(disposing);
    }

    protected override void WndProc(ref Message m)
    {
        this.composition.Enter(m.Msg);
        try
        {
            if (m.Msg == WM_IME_STARTCOMPOSITION) this.Completion?.Dismiss();
            base.WndProc(ref m);
            this.composition.Handled(m.Msg);
        }
        finally
        {
            this.composition.Exit();
        }
    }

    protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
    {
        if (this.Completion?.HandleKey(keyData) == true) return true;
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
            case Keys.Control | Keys.C:
            case Keys.Control | Keys.Insert:
                CopyPlain();
                return true;
            case Keys.Control | Keys.X:
            case Keys.Shift | Keys.Delete:
                CutPlain();
                return true;
            case Keys.Control | Keys.V:
            case Keys.Shift | Keys.Insert:
                PasteFromClipboard();
                return true;
            case Keys.Control | Keys.Shift | Keys.Z:
                Redo();
                return true;
        }
        return base.ProcessCmdKey(ref msg, keyData) || EditorShortcuts.IsBlocked(keyData);
    }

    internal void UnderlineError(int start, int length, bool approximate) =>
        this.highlighter.UnderlineError(start, length, approximate);

    internal void CopyPlain() => CopySelection(cut: false);

    internal void CutPlain() => CopySelection(cut: true);

    private void CopySelection(bool cut)
    {
        if (this.IsComposing || (cut && this.ReadOnly) || this.SelectionLength == 0) return;
        var text = this.SelectedText.Replace("\n", "\r\n");
        var data = new DataObject();
        data.SetData(DataFormats.UnicodeText, false, text);
        try
        {
            this.SetClipboard(data);
        }
        catch (ExternalException exception)
        {
            DebugLog.Exception(exception);
            return;
        }
        if (cut) this.SelectedText = "";
    }

    internal void PasteFromClipboard()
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

    internal bool TryApplyEdit(BraceEdit? edit)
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
