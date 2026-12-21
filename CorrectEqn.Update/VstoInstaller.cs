using System;
using System.Diagnostics;
using System.IO;
using System.Linq;

namespace CorrectEqn.Update;

public static class VstoInstaller
{
    public static bool IsRunning()
    {
        var processes = Process.GetProcessesByName("VSTOInstaller");
        foreach (var process in processes) process.Dispose();
        return processes.Length > 0;
    }

    public static int InstallSilently(string vstoPath)
    {
        try
        {
            var executable = new[] { Environment.SpecialFolder.CommonProgramFiles, Environment.SpecialFolder.CommonProgramFilesX86 }
                .Select(folder => Path.Combine(Environment.GetFolderPath(folder), "Microsoft Shared", "VSTO", "10.0", "VSTOInstaller.exe"))
                .FirstOrDefault(File.Exists) ?? throw new UpdateException("VSTOInstaller.exe was not found.");
            using var process = Process.Start(new ProcessStartInfo(executable, $"/Silent /Install \"{vstoPath}\"")
            {
                UseShellExecute = false, CreateNoWindow = true, WindowStyle = ProcessWindowStyle.Hidden
            }) ?? throw new UpdateException("VSTOInstaller could not start.");
            return WaitForInstaller(process.WaitForExit, () => process.ExitCode);
        }
        catch (InstallerUnconfirmedException) { throw; }
        catch (UpdateException) { throw; }
        catch (Exception ex) { throw new UpdateException("Could not run VSTOInstaller.", ex); }
    }

    internal static int WaitForInstaller(Func<int, bool> waitForExit, Func<int> exitCode)
    {
        try
        {
            if (waitForExit(120000)) return exitCode();
        }
        catch (Exception ex) { throw new InstallerUnconfirmedException(ex); }
        throw new InstallerUnconfirmedException();
    }
}
