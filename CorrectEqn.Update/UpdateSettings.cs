using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.Serialization.Json;

namespace CorrectEqn.Update;

public sealed class UpdateSettings(string filePath)
{
    private readonly object gate = new();

    public static UpdateSettings Default { get; } = new(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CorrectEqn", "update.json"));
    public string FilePath { get; } = filePath;
    public bool CheckAtStartup
    {
        get { lock (this.gate) return !Read().TryGetValue("checkAtStartup", out var value) || value is not bool enabled || enabled; }
        set => Write("checkAtStartup", value, true);
    }

    public DateTime? LastCheckUtc
    {
        get
        {
            lock (this.gate)
            {
                return Read().TryGetValue("lastCheckUtc", out var value) && value is string text &&
                    DateTime.TryParseExact(text, "o", CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var date)
                    ? date.ToUniversalTime() : null;
            }
        }
        set => Write("lastCheckUtc", value?.ToUniversalTime().ToString("o", CultureInfo.InvariantCulture), false);
    }

    public Version? LatestVersion
    {
        get { lock (this.gate) return Read().TryGetValue("latestVersion", out var value) && value is string text ? ReleaseFeed.ParseVersion(text) : null; }
        set => Write("latestVersion", value?.ToString(3), false);
    }

    private static DataContractJsonSerializer Serializer() => new(typeof(Dictionary<string, object?>), new DataContractJsonSerializerSettings { UseSimpleDictionaryFormat = true });

    private Dictionary<string, object?> Read()
    {
        try
        {
            using var stream = new FileStream(this.FilePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            return (Dictionary<string, object?>?)Serializer().ReadObject(stream) ?? [];
        }
        catch (Exception) { return []; }
    }

    private void Write(string name, object? value, bool reportFailure)
    {
        lock (this.gate)
        {
            var temporary = this.FilePath + "." + Guid.NewGuid().ToString("N") + ".tmp";
            var backup = temporary + ".bak";
            try
            {
                var values = Read();
                values[name] = value;
                Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(this.FilePath))!);
                using (var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                    Serializer().WriteObject(stream, values);
                // Own the replacement's backup name as well, so concurrent replaces
                // cannot leave Windows-generated ~RF files behind.
                if (File.Exists(this.FilePath)) File.Replace(temporary, this.FilePath, backup);
                else File.Move(temporary, this.FilePath);
            }
            catch (Exception ex)
            {
                if (reportFailure) throw new UpdateException("Could not write the update settings.", ex);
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
}
