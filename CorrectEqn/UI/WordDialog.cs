#nullable enable
using CorrectEqn.Diagnostics;
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Word = Microsoft.Office.Interop.Word;

namespace CorrectEqn.UI;

internal static class WordDialog
{
    internal static IWin32Window OwnerOf(Word.Application application) =>
        new WordWindow(new IntPtr(application.ActiveWindow.Hwnd));

    internal static DialogResult Show(Word.Application application, Form dialog)
    {
        try
        {
            return dialog.ShowDialog(OwnerOf(application));
        }
        finally
        {
            ReturnFocus(application);
        }
    }

    // After a modal WinForms window closes, Word leaves the keyboard focus on its frame window instead of the
    // document pane, so keys typed next reach nothing (docs/WORD-BEHAVIOR.md "Focus after a modal window").
    private static void ReturnFocus(Word.Application application)
    {
        try
        {
            application.ActiveWindow.SetFocus();
        }
        catch (COMException exception)
        {
            DebugLog.Write(() => $"Focus: SetFocus failed: {exception.Message}");
        }
    }

    private sealed class WordWindow(IntPtr handle) : IWin32Window
    {
        public IntPtr Handle { get; } = handle;
    }
}
