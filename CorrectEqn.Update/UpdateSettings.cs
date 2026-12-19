using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.Serialization.Json;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace CorrectEqn.Update;

public sealed class UpdateSettings(string filePath)
{
    private readonly object gate = new();

    public static UpdateSettings Default { get; } = new(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CorrectEqn", "update.json"));
    public string FilePath { get; } = filePath;
    public bool CheckAtStartup
    {
        get => Read(values => !values.TryGetValue("checkAtStartup", out var value) || value is not bool enabled || enabled, true);
        set => Write("checkAtStartup", value, true);
    }

    public DateTime? LastCheckUtc
    {
        get => Read<DateTime?>(values => values.TryGetValue("lastCheckUtc", out var value) && value is string text &&
            DateTime.TryParseExact(text, "o", CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var date)
            ? date.ToUniversalTime() : null, null);
        set => Write("lastCheckUtc", value?.ToUniversalTime().ToString("o", CultureInfo.InvariantCulture), false);
    }

    public Version? LatestVersion
    {
        get => Read(values => values.TryGetValue("latestVersion", out var value) && value is string text ? ReleaseFeed.ParseVersion(text) : null, null);
        set => Write("latestVersion", value?.ToString(3), false);
    }

    private static DataContractJsonSerializer Serializer() => new(typeof(Dictionary<string, object?>), new DataContractJsonSerializerSettings { UseSimpleDictionaryFormat = true });

    private static string MutexName(string fullPath)
    {
        using var sha256 = SHA256.Create();
        var hash = sha256.ComputeHash(Encoding.UTF8.GetBytes(fullPath.ToUpperInvariant()));
        return @"Local\CorrectEqn.UpdateSettings." + BitConverter.ToString(hash).Replace("-", "");
    }

    private void WithLock(Action<string, Dictionary<string, object?>> operation, bool reportFailure)
    {
        lock (this.gate)
        {
            try
            {
                var path = Path.GetFullPath(this.FilePath);
                using var mutex = new Mutex(false, MutexName(path));
                try
                {
                    if (!mutex.WaitOne(TimeSpan.FromSeconds(5))) throw new TimeoutException();
                }
                catch (AbandonedMutexException) { } // The waiting thread now owns the mutex.

                try { operation(path, ReadMembers(path)); }
                finally { mutex.ReleaseMutex(); }
            }
            catch (Exception ex)
            {
                if (reportFailure) throw new UpdateException("Could not write the update settings.", ex);
            }
        }
    }

    private static Dictionary<string, object?> ReadMembers(string path)
    {
        using var buffer = new MemoryStream();
        FileStream file;
        try { file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete); }
        catch (FileNotFoundException) { return []; }
        catch (DirectoryNotFoundException) { return []; }

        // Only a fully read file can be treated as malformed and rewritten.
        using (file) file.CopyTo(buffer);
        buffer.Position = 0;
        try { return (Dictionary<string, object?>?)Serializer().ReadObject(buffer) ?? []; }
        catch (Exception) { return []; }
    }

    private T Read<T>(Func<Dictionary<string, object?>, T> parse, T fallback)
    {
        var result = fallback;
        WithLock((_, values) => result = parse(values), false);
        return result;
    }

    private void Write(string name, object? value, bool reportFailure)
    {
        WithLock((path, values) =>
        {
            values[name] = value;
            Save(path, values);
        }, reportFailure);
    }

    private static void Save(string path, Dictionary<string, object?> values)
    {
        var temporary = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        var backup = temporary + ".bak";
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            using (var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                Serializer().WriteObject(stream, values);
            if (!File.Exists(path))
            {
                File.Move(temporary, path);
                return;
            }
            // Own the replacement's backup name as well, so a failed replace
            // cannot leave Windows-generated ~RF files behind.
            try { File.Replace(temporary, path, backup); }
            catch
            {
                // Windows may have already renamed the original to the backup.
                if (!File.Exists(path) && File.Exists(backup))
                {
                    try { File.Move(backup, path); }
                    catch (Exception) { }
                }
                throw;
            }
        }
        finally
        {
            try { File.Delete(temporary); }
            catch (Exception) { }
            try { File.Delete(backup); }
            catch (Exception) { }
        }
    }
}
