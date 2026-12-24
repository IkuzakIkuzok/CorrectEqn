using System;
using System.Windows.Forms;

namespace CorrectEqn.UI;

internal static class Messages
{
    internal const string Caption = "CorrectEqn";

    internal static void ShowError(string message) =>
        MessageBox.Show(message, Caption, MessageBoxButtons.OK, MessageBoxIcon.Error);

    internal static void ShowInformation(string message) =>
        MessageBox.Show(message, Caption, MessageBoxButtons.OK, MessageBoxIcon.Information);

    internal static bool Ask(string message, MessageBoxDefaultButton defaultButton = MessageBoxDefaultButton.Button1) =>
        MessageBox.Show(message, Caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question, defaultButton) == DialogResult.Yes;

    internal static bool Ask(IWin32Window owner, string message) =>
        MessageBox.Show(owner, message, Caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question,
            MessageBoxDefaultButton.Button2) == DialogResult.Yes;

    internal static void Show(IWin32Window owner, string message, string caption, MessageBoxIcon icon) =>
        MessageBox.Show(owner, message, caption, MessageBoxButtons.OK, icon);

    internal static string Unexpected(Exception exception) => UiStrings.Current.UnexpectedError + "\n" + exception.Message;
}
