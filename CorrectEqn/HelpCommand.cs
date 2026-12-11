using CorrectEqn.Update;
using System;
using System.Diagnostics;

namespace CorrectEqn;

// Opens the README on GitHub (spec 20261211-readme-button).
internal static class HelpCommand
{
    // A release opens the README of its own version; a dev build opens the one on main.
    internal static void Open()
    {
        try
        {
            var release = Deployment.Default.IsInstalledFrom(UpdateCommand.Manifest()) ? UpdateCommand.RunningVersion : null;
            var uri = ReleaseFeed.ReadmeUri(UiStrings.Current.HelpReadmeFile, release);
            Process.Start(new ProcessStartInfo(uri.AbsoluteUri) { UseShellExecute = true })?.Dispose();
        }
        catch (Exception exception)
        {
            DebugLog.Exception("Open", exception);
            LatexSelectionConverter.ShowError(UiStrings.Current.HelpCannotOpen + "\n" + exception.Message);
        }
    }
}
