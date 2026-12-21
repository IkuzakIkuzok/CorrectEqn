using Microsoft.Win32;
using System;
using System.Collections.Generic;
using System.IO;

namespace CorrectEqn.Update;

internal static class InstalledVersion
{
    internal static Version? Read(string appDirectory)
    {
        try
        {
            using var uninstall = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall");
            if (uninstall == null) return null;
            var entries = new List<(string? UninstallString, string? DisplayVersion)>();
            foreach (var name in uninstall.GetSubKeyNames())
            {
                using var entry = uninstall.OpenSubKey(name);
                if (entry == null) return null;
                entries.Add((entry.GetValue("UninstallString") as string, entry.GetValue("DisplayVersion") as string));
            }
            return Find(entries, appDirectory);
        }
        catch (Exception) { return null; }
    }

    internal static Version? Find(IEnumerable<(string? UninstallString, string? DisplayVersion)> entries, string appDirectory)
    {
        var manifest = Path.Combine(appDirectory, "CorrectEqn.vsto");
        Version? result = null;
        foreach (var (command, displayVersion) in entries)
        {
            if (command == null || !Matches(command, manifest)) continue;
            if (result != null || !Version.TryParse(displayVersion, out var version) || version.Build < 0) return null;
            result = ReleaseFeed.ParseVersion(version.ToString(3));
            if (result == null) return null;
        }
        return result;
    }

    private static bool Matches(string command, string manifest)
    {
        const string option = "/Uninstall";
        var start = 0;
        while (true)
        {
            var index = command.IndexOf(option, start, StringComparison.OrdinalIgnoreCase);
            if (index < 0) return false;
            start = index + option.Length;
            if (start == command.Length || !char.IsWhiteSpace(command[start])) continue;
            if (!Uri.TryCreate(command.Substring(start).Trim(), UriKind.Absolute, out var uri) || !uri.IsFile) continue;
            try
            {
                if (string.Equals(Path.GetFullPath(uri.LocalPath), manifest, StringComparison.OrdinalIgnoreCase)) return true;
            }
            catch (Exception) { /* An invalid local path cannot name this installation. */ }
        }
    }
}
