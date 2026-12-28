using System;
using System.Windows.Forms;
#if TEST_AUTOMATION
using CorrectEqn.Diagnostics;
#endif

namespace CorrectEqn.UI;

internal static class Messages
{
    internal const string Caption = "CorrectEqn";

    internal static void ShowError(string message)
    {
#if TEST_AUTOMATION
        if (MessageRecorder.TryRecord(Caption, message)) return;
#endif
        MessageBox.Show(message, Caption, MessageBoxButtons.OK, MessageBoxIcon.Error);
    }

    internal static void ShowInformation(string message)
    {
#if TEST_AUTOMATION
        if (MessageRecorder.TryRecord(Caption, message)) return;
#endif
        MessageBox.Show(message, Caption, MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    internal static bool Ask(string message, MessageBoxDefaultButton defaultButton = MessageBoxDefaultButton.Button1)
    {
#if TEST_AUTOMATION
        if (MessageRecorder.TryRecord(Caption, message, defaultButton, out var yes)) return yes;
#endif
        return MessageBox.Show(message, Caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question, defaultButton) == DialogResult.Yes;
    }

    internal static bool Ask(IWin32Window owner, string message)
    {
#if TEST_AUTOMATION
        if (MessageRecorder.TryRecord(Caption, message, MessageBoxDefaultButton.Button2, out var yes)) return yes;
#endif
        return MessageBox.Show(owner, message, Caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question,
            MessageBoxDefaultButton.Button2) == DialogResult.Yes;
    }

    internal static void Show(IWin32Window owner, string message, string caption, MessageBoxIcon icon)
    {
#if TEST_AUTOMATION
        if (MessageRecorder.TryRecord(caption, message)) return;
#endif
        MessageBox.Show(owner, message, caption, MessageBoxButtons.OK, icon);
    }

    internal static string Unexpected(Exception exception) => UiStrings.Current.UnexpectedError + "\n" + exception.Message;
}
