using CorrectEqn.Diagnostics;
using CorrectEqn.UI;
using CorrectEqn.Update;
using System;
using System.Diagnostics;

namespace CorrectEqn.Commands;

// Opens the user guide on GitHub (specs 20261211-readme-button, 20261220-docs-split).
internal static class HelpCommand
{
    // A release opens the user guide of its own version; a dev build opens the one on main.
    internal static void Open()
    {
        try
        {
            var release = Deployment.Default.IsInstalledFrom(UpdateCommand.Manifest()) ? UpdateCommand.RunningVersion : null;
            var uri = ReleaseFeed.DocumentUri(UiStrings.Current.HelpFile, release);
            Process.Start(new ProcessStartInfo(uri.AbsoluteUri) { UseShellExecute = true })?.Dispose();
        }
        catch (Exception exception)
        {
            DebugLog.Exception(exception);
            Messages.ShowError(UiStrings.Current.HelpCannotOpen + "\n" + exception.Message);
        }
    }
}
