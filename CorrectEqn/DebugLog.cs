using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Text;

namespace CorrectEqn;

internal static class DebugLog
{
    [Conditional("DEBUG")]
    internal static void Write(Func<string> message)
    {
        try
        {
            string text;
            try
            {
                text = message();
            }
            catch (Exception exception)
            {
                text = $"(message failed: {exception.GetType().FullName})";
            }
            Append(text);
        }
        catch (Exception)
        {
            // Diagnostics must never affect the add-in.
        }
    }

    [Conditional("DEBUG")]
    internal static void Exception(string where, Exception exception)
    {
        Write(() => $"Exception in {where}:\r\n{exception}");
    }

    // No lock across Word processes: each entry is one short shared append, and a write that loses a race is dropped.
    private static void Append(string message)
    {
        var folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CorrectEqn");
        Directory.CreateDirectory(folder);
        var path = Path.Combine(folder, "debug.log");
        try
        {
            if (File.Exists(path) && new FileInfo(path).Length > 1024 * 1024)
            {
                File.Delete(path + ".old");
                File.Move(path, path + ".old");
            }
        }
        catch (Exception)
        {
            // Append even when rotation is unavailable.
        }
        using var process = Process.GetCurrentProcess();
        var stamp = DateTimeOffset.Now.ToString("yyyy-MM-dd'T'HH:mm:ss.fffzzz", CultureInfo.InvariantCulture);
        var entry = $"{stamp} [pid {process.Id}] {message}\r\n";
        entry = entry.Replace("\r\n", "\n").Replace('\r', '\n').Replace("\n", "\r\n");
        var bytes = new UTF8Encoding(false).GetBytes(entry);
        using var stream = new FileStream(path, FileMode.Append, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete);
        stream.Write(bytes, 0, bytes.Length);
    }
}
