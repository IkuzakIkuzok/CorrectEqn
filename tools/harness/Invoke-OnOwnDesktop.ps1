# Run a check without letting its windows take the keyboard focus.
[CmdletBinding(DefaultParameterSetName = 'Run', PositionalBinding = $false)]
param(
    [Parameter(ParameterSetName = 'Run', Mandatory = $true, Position = 0)]
    [string] $Script,
    [Parameter(ParameterSetName = 'Run', ValueFromRemainingArguments = $true)]
    [string[]] $Arguments = @(),
    [Parameter(ParameterSetName = 'Run')]
    [int] $TimeoutSeconds = 1800,
    [Parameter(ParameterSetName = 'CleanUp', Mandatory = $true)]
    [switch] $CleanUp
)

$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using Microsoft.Win32;
using Microsoft.Win32.SafeHandles;

public sealed class CheckDesktop
{
    private const int DesktopRead = 0x0041; // DESKTOP_READOBJECTS | DESKTOP_ENUMERATE
    private const int DesktopCreateWindow = 0x0002;
    private const int StartUseStdHandles = 0x0100;
    private const int CreateNoWindow = 0x08000000;
    private const uint WaitTimeout = 258;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct StartupInfo
    {
        public int size;
        public string reserved, desktop, title;
        public int x, y, width, height, xChars, yChars, fill, flags;
        public short show, reservedSize;
        public IntPtr reservedBytes, input, output, error;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct ProcessInfo
    {
        public IntPtr process, thread;
        public int processId, threadId;
    }

    private delegate bool WindowCallback(IntPtr window, IntPtr parameter);
    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr GetProcessWindowStation();
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool GetUserObjectInformation(IntPtr obj, int index, StringBuilder info, int size, out int needed);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, int flags, int access, IntPtr security);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr OpenDesktop(string name, int flags, bool inherit, int access);
    [DllImport("user32.dll")]
    private static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool EnumDesktopWindows(IntPtr desktop, WindowCallback callback, IntPtr parameter);
    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out int pid);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CreateProcess(string application, StringBuilder command, IntPtr processAttributes,
        IntPtr threadAttributes, bool inherit, int flags, IntPtr environment, string directory,
        ref StartupInfo startup, out ProcessInfo child);
    [DllImport("kernel32.dll")]
    private static extern int GetOEMCP();
    [DllImport("kernel32.dll")]
    private static extern void SetLastError(int error);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool PeekNamedPipe(SafePipeHandle pipe, IntPtr buffer, int size, IntPtr read,
        out int available, IntPtr left);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool TerminateProcess(IntPtr process, int code);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetExitCodeProcess(IntPtr process, out int code);
    [DllImport("kernel32.dll")]
    private static extern bool CloseHandle(IntPtr handle);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
    private static extern int RegQueryInfoKey(SafeRegistryHandle key, IntPtr keyClass, IntPtr length,
        IntPtr reserved, IntPtr subKeys, IntPtr maxSubKey, IntPtr maxClass, IntPtr values, IntPtr maxName,
        IntPtr maxValue, IntPtr security, out long lastWrite);

    private readonly string folder = Path.Combine(Environment.GetEnvironmentVariable("TEMP"), "CorrectEqnChecks");
    private int failures, ended, removed;
    private volatile bool interrupted;

    private void Fail(string message, params object[] args)
    {
        failures++;
        Console.Out.WriteLine("[desktop] " + message, args);
    }

    private static string StationName()
    {
        IntPtr station = GetProcessWindowStation();
        if (station == IntPtr.Zero) throw new Win32Exception();
        var name = new StringBuilder(256);
        int needed;
        if (!GetUserObjectInformation(station, 2, name, name.Capacity * 2, out needed)) // UOI_NAME
            throw new Win32Exception();
        return name.ToString();
    }

    // Escape runs of backslashes before embedded quotes and the closing quote.
    private static string Quote(string value)
    {
        var result = new StringBuilder("\"");
        int slashes = 0;
        foreach (char c in value)
        {
            if (c == '\\') { slashes++; continue; }
            result.Append('\\', c == '"' ? 2 * slashes + 1 : slashes);
            result.Append(c);
            slashes = 0;
        }
        return result.Append('\\', 2 * slashes).Append('"').ToString();
    }

    // Read only bytes already in the pipe. Neither a partial line nor an inherited
    // writer in a descendant can prevent checking the deadline or finishing.
    private sealed class Output
    {
        private readonly Decoder decoder = Encoding.GetEncoding(GetOEMCP()).GetDecoder();
        private readonly byte[] bytes = new byte[4096];
        private readonly char[] chars = new char[4098];
        private readonly StringBuilder line = new StringBuilder();
        private bool afterCR;

        public bool Drain(AnonymousPipeServerStream pipe)
        {
            int available;
            if (!PeekNamedPipe(pipe.SafePipeHandle, IntPtr.Zero, 0, IntPtr.Zero, out available, IntPtr.Zero))
            {
                int error = Marshal.GetLastWin32Error();
                if (error == 109) return false; // ERROR_BROKEN_PIPE
                throw new Win32Exception(error);
            }
            if (available == 0) return false;
            while (available > 0)
            {
                int count = pipe.Read(bytes, 0, Math.Min(bytes.Length, available));
                if (count == 0) break;
                Write(decoder.GetChars(bytes, 0, count, chars, 0, false));
                available -= count;
            }
            return true;
        }

        private void Write(int count)
        {
            for (int i = 0; i < count; i++)
            {
                char c = chars[i];
                if (c == '\r' || c == '\n')
                {
                    if (c != '\n' || !afterCR) Console.Out.WriteLine(line.ToString());
                    line.Clear();
                }
                else line.Append(c);
                afterCR = c == '\r';
            }
        }

        public void Finish()
        {
            Write(decoder.GetChars(bytes, 0, 0, chars, 0, true));
            if (line.Length != 0) Console.Out.WriteLine(line.ToString());
        }
    }

    private void Cancel(object sender, ConsoleCancelEventArgs e)
    {
        e.Cancel = true;
        interrupted = true;
    }

    private int RunScript(string name, string script, string[] arguments, int seconds)
    {
        var exe = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        var command = new StringBuilder(Quote(exe) + " -NoProfile -ExecutionPolicy Bypass -File " + Quote(script));
        foreach (var argument in arguments) command.Append(" " + Quote(argument));

        using (var pipe = new AnonymousPipeServerStream(PipeDirection.In, HandleInheritability.Inheritable))
        {
            var output = new Output();
            var startup = new StartupInfo {
                size = Marshal.SizeOf(typeof(StartupInfo)), desktop = StationName() + @"\" + name,
                flags = StartUseStdHandles, output = pipe.ClientSafePipeHandle.DangerousGetHandle()
            };
            startup.error = startup.output;
            ProcessInfo child;
            if (!CreateProcess(exe, command, IntPtr.Zero, IntPtr.Zero, true, CreateNoWindow,
                IntPtr.Zero, null, ref startup, out child)) throw new Win32Exception();
            try
            {
                var clock = Stopwatch.StartNew();
                pipe.DisposeLocalCopyOfClientHandle();
                bool stopped = false;
                while (true)
                {
                    bool read = output.Drain(pipe);
                    uint wait = WaitForSingleObject(child.process, read ? 0u : 10u);
                    if (wait == 0) break;
                    if (wait != WaitTimeout) throw new Win32Exception();
                    if (!interrupted && clock.Elapsed.TotalSeconds < seconds) continue;

                    if (interrupted) Console.Out.WriteLine("[desktop] Interrupted; ended {0}.", script);
                    else Console.Out.WriteLine("[desktop] {0} did not finish within {1} s; ended it.", script, seconds);
                    if (!TerminateProcess(child.process, 1)) throw new Win32Exception();
                    if (WaitForSingleObject(child.process, uint.MaxValue) != 0) throw new Win32Exception();
                    stopped = true;
                    break;
                }
                output.Drain(pipe);
                output.Finish();
                int code;
                if (!GetExitCodeProcess(child.process, out code)) throw new Win32Exception();
                return stopped ? 1 : code;
            }
            finally
            {
                CloseHandle(child.thread);
                CloseHandle(child.process);
            }
        }
    }

    private static HashSet<int> Owners(IntPtr desktop)
    {
        var owners = new HashSet<int>();
        // Probed: on a desktop with no window the call returns false and leaves the error at 0.
        SetLastError(0);
        bool success = EnumDesktopWindows(desktop, (window, unused) =>
        {
            int pid;
            // A window destroyed during the enumeration belongs to no process.
            if (GetWindowThreadProcessId(window, out pid) != 0) owners.Add(pid);
            return true;
        }, IntPtr.Zero);
        int error = Marshal.GetLastWin32Error();
        if (!success && error != 0) throw new Win32Exception(error);
        return owners;
    }

    private static bool OnUserDesktop(int pid)
    {
        IntPtr desktop = OpenDesktop("Default", 0, false, DesktopRead);
        if (desktop == IntPtr.Zero) throw new Win32Exception();
        try { return Owners(desktop).Contains(pid); }
        finally { CloseDesktop(desktop); }
    }

    private void NotOurs(int pid, string name, string reason)
    {
        Fail("Word ({0}) on {1} is not the check's ({2}); not ended.", pid, name, reason);
    }

    private DateTime? CheckWord(Process word, IntPtr desktop, string name, DateTime bound, bool reportOnly, bool current)
    {
        int pid = word.Id;
        DateTime start;
        IntPtr handle;
        try
        {
            // Hold this process open for the ownership checks, termination and wait.
            // A replacement process with the same pid must never be the target.
            handle = word.Handle;
            word.Refresh();
            if (!String.Equals(word.ProcessName, "WINWORD", StringComparison.OrdinalIgnoreCase) || word.HasExited)
            {
                NotOurs(pid, name, "process changed");
                return null;
            }
            if (!Owners(desktop).Contains(pid))
            {
                NotOurs(pid, name, "no longer has a window there");
                return null;
            }
            if (OnUserDesktop(pid))
            {
                NotOurs(pid, name, "has a window on the user's desktop");
                return null;
            }
            if (reportOnly)
            {
                Console.Out.WriteLine("Word ({0}) is left on the check desktop {1}; run Invoke-OnOwnDesktop.ps1 -CleanUp.", pid, name);
                return null;
            }
            start = word.StartTime.ToUniversalTime();
            if (start < bound)
            {
                NotOurs(pid, name, "started before the runner");
                return null;
            }
        }
        catch (Exception ex)
        {
            Fail("Cannot check Word ({0}) on {1}: {2}; not ended.", pid, name, ex.Message);
            return null;
        }

        if (!TerminateProcess(handle, 1))
        {
            Fail("Could not end Word ({0}): error {1}.", pid, Marshal.GetLastWin32Error());
            return null;
        }
        uint wait = WaitForSingleObject(handle, 10000);
        if (wait != 0)
        {
            string reason = wait == WaitTimeout ? "still running after 10 s" : "error " + Marshal.GetLastWin32Error();
            Fail("Could not end Word ({0}): {1}.", pid, reason);
            return null;
        }
        ended++;
        if (current) Console.Out.WriteLine("[desktop] Ended Word ({0}) left on the check's desktop.", pid);
        else Console.Out.WriteLine("[desktop] Ended Word ({0}) left on the check desktop {1}.", pid, name);
        return start;
    }

    private static string Document(RegistryKey key, string fallback)
    {
        var names = key.GetValueNames();
        Array.Sort(names, StringComparer.OrdinalIgnoreCase);
        foreach (string name in names)
        {
            if (key.GetValueKind(name) != RegistryValueKind.Binary) continue;
            var data = key.GetValue(name) as byte[];
            if (data == null || data.Length < 12) continue;
            uint count = BitConverter.ToUInt32(data, 8);
            if (count > (data.Length - 12) / 2) continue;
            string path = Encoding.Unicode.GetString(data, 12, 2 * (int)count);
            if (Regex.IsMatch(path, @"^(?:[A-Za-z]:\\|\\\\)")) return path;
        }
        return fallback;
    }

    private static void ReportRecovery(DateTime earliest)
    {
        using (var office = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Office"))
        {
            if (office == null) return;
            foreach (string version in office.GetSubKeyNames())
            using (var recovery = office.OpenSubKey(version + @"\Word\Resiliency\DocumentRecovery"))
            {
                if (recovery == null) continue;
                foreach (string name in recovery.GetSubKeyNames())
                using (var key = recovery.OpenSubKey(name))
                {
                    if (key == null) continue;
                    long time;
                    int error = RegQueryInfoKey(key.Handle, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero,
                        IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, out time);
                    if (error != 0) throw new Win32Exception(error);
                    if (DateTime.FromFileTimeUtc(time) >= earliest)
                        Console.Out.WriteLine("[desktop] Word will offer to recover {0} in its next session.", Document(key, name));
                }
            }
        }
    }

    private void RemoveMarker(string name, bool current)
    {
        File.Delete(Path.Combine(folder, name));
        removed++;
        if (!current) Console.Out.WriteLine("[desktop] Removed the marker of {0}.", name);
    }

    private void Inspect(IntPtr desktop, string name, DateTime bound, bool reportOnly, bool current)
    {
        int before = failures;
        try
        {
            var clock = Stopwatch.StartNew();
            var owners = Owners(desktop);
            while (current && owners.Count > 0 && clock.ElapsedMilliseconds < 60000)
            {
                Thread.Sleep(Math.Min(500, Math.Max(0, 60000 - (int)clock.ElapsedMilliseconds)));
                owners = Owners(desktop);
            }

            DateTime? earliest = null;
            foreach (int pid in owners)
            {
                try
                {
                    using (var process = Process.GetProcessById(pid))
                    {
                        string image = process.ProcessName;
                        if (!String.Equals(image, "WINWORD", StringComparison.OrdinalIgnoreCase))
                        {
                            Console.Out.WriteLine("[desktop] {0} ({1}) is still on the check's desktop; not ended.", image, pid);
                            continue;
                        }
                        var start = CheckWord(process, desktop, name, bound, reportOnly, current);
                        if (start.HasValue && (!earliest.HasValue || start < earliest)) earliest = start;
                    }
                }
                catch (Exception ex)
                {
                    Fail("Cannot identify process ({0}) on {1}: {2}; not ended.", pid, name, ex.Message);
                }
            }
            if (earliest.HasValue)
            {
                try { ReportRecovery(earliest.Value); }
                catch (Exception ex) { Fail("Cannot read Word recovery information: {0}", ex.Message); }
            }
            if (!reportOnly && before == failures && Owners(desktop).Count == 0)
                RemoveMarker(name, current);
        }
        catch (Win32Exception ex)
        {
            Fail("Cannot list the windows of {0} (error {1}); nothing ended.", name, ex.NativeErrorCode);
        }
    }

    private void ExamineMarker(string file, bool reportOnly)
    {
        string name = Path.GetFileName(file);
        var match = Regex.Match(name, @"\ACorrectEqnChecks-([0-9]+)-[0-9a-f]{32}\z");
        if (!match.Success) return;
        int pid;
        DateTime start;
        try
        {
            var lines = File.ReadAllLines(file);
            string[] fields = lines.Length == 1 ? lines[0].Split(' ') : new string[0];
            if (fields.Length != 2 || fields[0] != match.Groups[1].Value ||
                !Int32.TryParse(fields[0], NumberStyles.None, CultureInfo.InvariantCulture, out pid) ||
                !DateTime.TryParseExact(fields[1], "o", CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out start) ||
                start.Kind != DateTimeKind.Utc || fields[1] != start.ToString("o"))
                throw new FormatException();
        }
        catch (Exception)
        {
            Fail("Cannot read the marker {0}; kept.", name);
            return;
        }

        try
        {
            Process runner;
            try { runner = Process.GetProcessById(pid); }
            catch (ArgumentException) { runner = null; } // No such process.
            using (runner)
                if (runner != null && runner.StartTime.ToUniversalTime() == start) return;
        }
        catch (Exception)
        {
            Fail("Cannot tell whether the runner of {0} still runs; skipped.", name);
            return;
        }

        IntPtr desktop = OpenDesktop(name, 0, false, DesktopRead);
        if (desktop == IntPtr.Zero)
        {
            int error = Marshal.GetLastWin32Error();
            if (error != 2) Fail("Cannot open {0} (error {1}); its marker is kept.", name, error);
            else if (!reportOnly) RemoveMarker(name, false);
            return;
        }
        try { Inspect(desktop, name, start, reportOnly, false); }
        finally { CloseDesktop(desktop); }
    }

    public int Scan(bool reportOnly)
    {
        string[] files;
        try { files = Directory.GetFiles(folder); }
        catch (DirectoryNotFoundException) { files = new string[0]; }
        catch (Exception ex)
        {
            Fail("Cannot list markers: {0}", ex.Message);
            return 1;
        }
        foreach (string file in files)
        {
            try { ExamineMarker(file, reportOnly); }
            catch (Exception ex) { Fail("Cannot check {0}: {1}", Path.GetFileName(file), ex.Message); }
        }
        if (!reportOnly && ended == 0 && removed == 0 && failures == 0)
            Console.Out.WriteLine("[desktop] No Word is left on a check desktop.");
        return failures == 0 ? 0 : 1;
    }

    public int Run(string script, string[] arguments, int seconds)
    {
        // Findings from previous runs do not affect this check's result.
        new CheckDesktop().Scan(true);
        IntPtr desktop = IntPtr.Zero;
        Console.CancelKeyPress += Cancel;
        try
        {
            int pid;
            DateTime start;
            using (var runner = Process.GetCurrentProcess())
            {
                pid = runner.Id;
                start = runner.StartTime.ToUniversalTime();
            }
            string name = "CorrectEqnChecks-" + pid + "-" + Guid.NewGuid().ToString("N");
            desktop = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, DesktopRead | DesktopCreateWindow, IntPtr.Zero);
            if (desktop == IntPtr.Zero) throw new Win32Exception();
            Directory.CreateDirectory(folder);
            File.WriteAllText(Path.Combine(folder, name), pid + " " + start.ToString("o") + Environment.NewLine);

            int code = RunScript(name, script, arguments, seconds);
            Inspect(desktop, name, start, false, true);
            return failures == 0 && ended == 0 ? code : 1;
        }
        catch (Exception ex)
        {
            Fail("{0}", ex.Message);
            return 1;
        }
        finally
        {
            if (desktop != IntPtr.Zero) CloseDesktop(desktop);
            Console.CancelKeyPress -= Cancel;
        }
    }
}
'@

$runner = [CheckDesktop]::new()
if ($PSCmdlet.ParameterSetName -eq 'CleanUp') { exit $runner.Scan($false) }
exit $runner.Run($Script, $Arguments, $TimeoutSeconds)
