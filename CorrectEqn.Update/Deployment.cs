using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.Cryptography;
using System.Threading;
using System.Xml;
using System.Xml.Linq;

namespace CorrectEqn.Update;

public sealed class Deployment
{
    private readonly Action<int> sleep;
    private readonly Action<string, string> moveDirectory;
    private readonly Action<string> deleteDirectory;

    public Deployment(string appDirectory)
        : this(appDirectory, Thread.Sleep, Directory.Move, path => Directory.Delete(path, true)) { }

    internal Deployment(string appDirectory, Action<int> sleep, Action<string, string> moveDirectory,
        Action<string> deleteDirectory)
    {
        this.AppDirectory = Path.GetFullPath(appDirectory);
        this.sleep = sleep;
        this.moveDirectory = moveDirectory;
        this.deleteDirectory = deleteDirectory;
    }

    public static Deployment Default { get; } = new(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CorrectEqn", "app"));
    public string AppDirectory { get; }
    public bool IsInstalledFrom(string? manifestValue)
    {
        try
        {
            return !string.IsNullOrEmpty(manifestValue) && !manifestValue!.Contains("|") &&
                Uri.TryCreate(manifestValue, UriKind.Absolute, out var uri) && uri.IsFile &&
                string.Equals(Path.GetFullPath(uri.LocalPath), Path.Combine(this.AppDirectory, "CorrectEqn.vsto"), StringComparison.OrdinalIgnoreCase);
        }
        catch (Exception) { return false; }
    }

    public Version? StagedVersion() => ReadVersion(Path.Combine(this.AppDirectory, "CorrectEqn.vsto"));

    private static Version? ReadVersion(string path)
    {
        try
        {
            using var reader = XmlReader.Create(path, new XmlReaderSettings { DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null });
            var identity = XDocument.Load(reader).Root?.Element(XName.Get("assemblyIdentity", "urn:schemas-microsoft-com:asm.v1"));
            return Version.TryParse((string?)identity?.Attribute("version"), out var version) && version.Build >= 0
                ? ReleaseFeed.ParseVersion(version.ToString(3)) : null;
        }
        catch (Exception) { return null; }
    }

    public void Install(byte[] package, string? sha256, Version expectedVersion, Func<string, int> runInstaller)
    {
        if (package == null) throw new ArgumentNullException(nameof(package));
        if (expectedVersion == null) throw new ArgumentNullException(nameof(expectedVersion));
        if (runInstaller == null) throw new ArgumentNullException(nameof(runInstaller));
        var staging = this.AppDirectory + ".new";
        var backup = this.AppDirectory + ".old";
        var backedUp = false;
        var replaced = false;
        try
        {
            Retry(() => DeleteDirectory(staging));
            Retry(() => DeleteDirectory(backup));
            using (var hash = SHA256.Create())
            {
                if (sha256 != null && !string.Equals(BitConverter.ToString(hash.ComputeHash(package)).Replace("-", ""), sha256, StringComparison.OrdinalIgnoreCase))
                    throw new UpdateException("The package SHA-256 digest does not match the release.");
            }
            Directory.CreateDirectory(staging);
            using (var stream = new MemoryStream(package))
            using (var zip = new ZipArchive(stream, ZipArchiveMode.Read))
            {
                foreach (var entry in zip.Entries)
                {
                    var name = entry.FullName.Replace('\\', '/');
                    if (name.StartsWith("/", StringComparison.Ordinal) || name.Contains(":") || name.Split('/').Contains(".."))
                        throw new UpdateException("The package contains an unsafe entry path.");
                    if (!name.StartsWith("app/", StringComparison.Ordinal)) continue;
                    var relative = name.Substring(4);
                    if (relative.Length == 0) continue;
                    var destination = Path.GetFullPath(Path.Combine(staging, relative));
                    if (!destination.StartsWith(staging + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
                        throw new UpdateException("The package entry leaves the staging directory.");
                    if (name.EndsWith("/", StringComparison.Ordinal)) Directory.CreateDirectory(destination);
                    else
                    {
                        Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
                        entry.ExtractToFile(destination);
                    }
                }
            }
            if (ReadVersion(Path.Combine(staging, "CorrectEqn.vsto")) != expectedVersion)
                throw new UpdateException("The package deployment manifest is missing or has the wrong version.");
            if (Directory.Exists(this.AppDirectory))
            {
                Retry(() => this.moveDirectory(this.AppDirectory, backup));
                backedUp = true;
            }
            Retry(() => this.moveDirectory(staging, this.AppDirectory));
            replaced = true;
            var code = runInstaller(Path.Combine(this.AppDirectory, "CorrectEqn.vsto"));
            if (code != 0) throw new UpdateException($"VSTOInstaller exited with code {code}.");
        }
        catch (Exception ex)
        {
            try
            {
                if (replaced) Retry(() => DeleteDirectory(this.AppDirectory));
                if (backedUp) Retry(() => this.moveDirectory(backup, this.AppDirectory));
            }
            catch (Exception rollback) { throw new UpdateException("The update failed and the installation folder could not be restored.", new AggregateException(ex, rollback)); }
            if (ex is UpdateException) throw;
            throw new UpdateException("Could not install the update package.", ex);
        }
        finally { TryDeleteDirectory(staging); }
        TryDeleteDirectory(backup);
    }

    private void Retry(Action operation)
    {
        const int accessDenied = unchecked((int)0x80070005);
        const int sharingViolation = unchecked((int)0x80070020);
        for (var retries = 0; ; retries++)
        {
            try
            {
                operation();
                return;
            }
            catch (IOException ex) when (retries < 20 && ex.HResult is accessDenied or sharingViolation)
            {
                this.sleep(100);
            }
        }
    }

    private void DeleteDirectory(string path)
    {
        if (Directory.Exists(path)) this.deleteDirectory(path);
    }

    private void TryDeleteDirectory(string path)
    {
        try { DeleteDirectory(path); }
        catch (Exception) { }
    }
}
