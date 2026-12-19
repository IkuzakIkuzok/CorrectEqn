using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.CompilerServices;
using System.Text;

namespace CorrectEqn.Diagnostics;

internal static class DebugLog
{
    [Conditional("DEBUG")]
    internal static void Write(Func<string> message) => Write(message, rotate: false);

    // The first entry of a conversion. Only here may the log be rotated, so that one conversion's entries stay in one
    // file; the other entries may take the file somewhat past the limit.
    [Conditional("DEBUG")]
    internal static void WriteConversionStart(Func<string> message) => Write(message, rotate: true);

    private static void Write(Func<string> message, bool rotate)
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
            Append(text, rotate);
        }
        catch (Exception)
        {
            // Diagnostics must never affect the add-in.
        }
    }

    [Conditional("DEBUG")]
    internal static void Exception(Exception exception, [CallerMemberName] string where = "")
    {
        Write(() => $"Exception in {where}:\r\n{exception}");
    }

    // Document text on one log line: paragraph marks as ¶, line breaks as ↵, tabs as →, other control characters as U+XXXX.
    // Only called inside the message functions, so Release builds never call it.
    internal static string OneLine(string text)
    {
        var builder = new StringBuilder(text.Length);
        foreach (var character in text)
        {
            if (character >= ' ')
            {
                builder.Append(character);
                continue;
            }
            builder.Append(character switch
            {
                '\r' or '\n' => "¶",
                '\v' => "↵",
                '\t' => "→",
                _ => $"U+{(int)character:X4}",
            });
        }
        return builder.ToString();
    }

    // No lock across Word processes: each entry is one short shared append, and a write that loses a race is dropped.
    private static void Append(string message, bool rotate)
    {
        var folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CorrectEqn");
        Directory.CreateDirectory(folder);
        var path = Path.Combine(folder, "debug.log");
        try
        {
            if (rotate && File.Exists(path) && new FileInfo(path).Length > 1024 * 1024)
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
