# Run a check and log foreground changes and visible dialogs. Only read titles from the check.
param(
    [Parameter(Mandatory = $true)]
    [string] $Script,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]] $Arguments = @()
)

$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public sealed class ForegroundProbe
{
    private delegate bool EnumWindowsProc(IntPtr window, IntPtr parameter);
    [DllImport("user32.dll")] private static extern bool EnumWindows(EnumWindowsProc proc, IntPtr parameter);
    [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr window, out int pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr window, StringBuilder name, int size);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr window, StringBuilder title, int size);

    private readonly HashSet<int> existingWord = new HashSet<int>();
    private readonly HashSet<IntPtr> dialogs = new HashSet<IntPtr>();
    private IntPtr? foreground;
    private int childId, changes, dialogCount;

    private static string ClassName(IntPtr window)
    {
        var name = new StringBuilder(256);
        GetClassName(window, name, name.Capacity);
        return name.ToString();
    }

    private bool Log(string kind, IntPtr window, string className)
    {
        var time = DateTime.Now.ToString("HH:mm:ss.fff", CultureInfo.InvariantCulture);
        if (window == IntPtr.Zero)
        {
            Console.WriteLine(time + " foreground other Idle(0) []");
            return false;
        }
        int pid;
        GetWindowThreadProcessId(window, out pid);
        string name;
        try
        {
            using (var process = Process.GetProcessById(pid)) name = process.ProcessName;
        }
        catch (ArgumentException) { name = "exited"; }
        catch (InvalidOperationException) { name = "exited"; }
        var check = pid == childId || (name.Equals("WINWORD", StringComparison.OrdinalIgnoreCase) && !existingWord.Contains(pid));
        var line = String.Format("{0} {1} {2} {3}({4}) [{5}]", time, kind, check ? "check" : "other", name, pid, className);
        if (check)
        {
            var title = new StringBuilder(1024);
            GetWindowText(window, title, title.Capacity);
            line += " [" + title + "]";
        }
        Console.WriteLine(line);
        return check;
    }

    private void Poll()
    {
        var current = GetForegroundWindow();
        if (current != foreground)
        {
            if (Log("foreground", current, ClassName(current)) && foreground.HasValue) changes++;
            foreground = current;
        }
        EnumWindows((window, _) =>
        {
            if (IsWindowVisible(window) && !dialogs.Contains(window) && ClassName(window) == "#32770"
                && dialogs.Add(window) && Log("dialog", window, "#32770")) dialogCount++;
            return true;
        }, IntPtr.Zero);
    }

    // Windows command line quoting. Double backslashes before a quote, including the closing quote.
    private static string Quote(string value)
    {
        var result = new StringBuilder("\"");
        var slashes = 0;
        foreach (var c in value)
        {
            if (c == '\\') { slashes++; continue; }
            result.Append('\\', c == '"' ? 2 * slashes + 1 : slashes);
            result.Append(c);
            slashes = 0;
        }
        return result.Append('\\', 2 * slashes).Append('"').ToString();
    }

    public int Run(string script, string[] arguments)
    {
        var command = "-NoProfile -ExecutionPolicy Bypass -File " + Quote(script);
        foreach (var argument in arguments) command += " " + Quote(argument);
        var info = new ProcessStartInfo("powershell.exe", command)
        {
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        foreach (var word in Process.GetProcessesByName("WINWORD"))
            using (word) existingWord.Add(word.Id);
        using (var child = Process.Start(info))
        {
            childId = child.Id;
            Console.WriteLine("child " + childId);
            child.OutputDataReceived += (sender, e) => { if (e.Data != null) Console.WriteLine(e.Data); };
            child.ErrorDataReceived += (sender, e) => { if (e.Data != null) Console.Error.WriteLine(e.Data); };
            child.BeginOutputReadLine();
            child.BeginErrorReadLine();
            do { Poll(); } while (!child.WaitForExit(5));
            child.WaitForExit(); // Flush both output streams before the summary.
            Thread.Sleep(1000);
            Poll();
            Console.WriteLine("{0} foreground changes, {1} dialogs of the check", changes, dialogCount);
            return child.ExitCode;
        }
    }
}
'@
$probe = [ForegroundProbe]::new()
exit $probe.Run($Script, $Arguments)
