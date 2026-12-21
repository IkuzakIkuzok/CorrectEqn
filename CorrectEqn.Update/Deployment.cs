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
    private static readonly XNamespace Asm = "urn:schemas-microsoft-com:asm.v2";
    private static readonly XNamespace Dsig = "http://www.w3.org/2000/09/xmldsig#";
    private readonly Action<int> sleep;
    private readonly Action<string, string> moveDirectory;
    private readonly Action<string> deleteDirectory;
    private readonly Func<Version?> installedVersion;
    private readonly Func<bool> installerRunning;

    public Deployment(string appDirectory)
        : this(appDirectory, Thread.Sleep, Directory.Move, path => Directory.Delete(path, true),
            () => InstalledVersion.Read(Path.GetFullPath(appDirectory)), VstoInstaller.IsRunning)
    { }

    internal Deployment(string appDirectory, Action<int> sleep, Action<string, string> moveDirectory,
        Action<string> deleteDirectory, Func<Version?> installedVersion, Func<bool> installerRunning)
    {
        this.AppDirectory = Path.GetFullPath(appDirectory);
        this.sleep = sleep;
        this.moveDirectory = moveDirectory;
        this.deleteDirectory = deleteDirectory;
        this.installedVersion = installedVersion;
        this.installerRunning = installerRunning;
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

    private static XElement ReadManifest(string path)
    {
        using var reader = XmlReader.Create(path, new XmlReaderSettings { DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null });
        return XDocument.Load(reader).Root!;
    }

    private static Version? ReadVersion(XElement manifest)
    {
        var identity = manifest.Element(XName.Get("assemblyIdentity", "urn:schemas-microsoft-com:asm.v1"));
        return Version.TryParse((string?)identity?.Attribute("version"), out var version) && version.Build >= 0
            ? ReleaseFeed.ParseVersion(version.ToString(3)) : null;
    }

    private static Version? ReadVersion(string path)
    {
        try { return ReadVersion(ReadManifest(path)); }
        catch (Exception) { return null; }
    }

    internal static Version? CompleteVersion(string folder)
    {
        try
        {
            var root = Path.GetFullPath(folder).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
            var manifest = ReadManifest(Path.Combine(root, "CorrectEqn.vsto"));
            var version = ReadVersion(manifest);
            if (version == null) return null;

            var install = manifest.Descendants(Asm + "dependentAssembly")
                .Single(e => (string?)e.Attribute("dependencyType") == "install" && e.Attribute("codebase") != null);
            var applicationPath = CheckedPath(install, root, root, "");
            if (applicationPath == null) return null;

            var application = ReadManifest(applicationPath);
            var directory = Path.GetDirectoryName(applicationPath)!;
            var suffix = (string?)manifest.Element(Asm + "deployment")?.Attribute("mapFileExtensions") == "true" ? ".deploy" : "";
            var assemblies = application.Descendants(Asm + "dependentAssembly").Where(e => e.Attribute("codebase") != null);
            foreach (var entry in assemblies.Concat(application.Descendants(Asm + "file")))
            {
                if (CheckedPath(entry, directory, root, suffix) == null) return null;
            }
            return version;
        }
        catch (Exception) { return null; }
    }

    private static string? CheckedPath(XElement entry, string directory, string root, string suffix)
    {
        var name = (string?)entry.Attribute(entry.Name == Asm + "file" ? "name" : "codebase");
        if (string.IsNullOrEmpty(name)) return null;
        var path = Path.GetFullPath(Path.Combine(directory, name + suffix));
        if (!path.StartsWith(root, StringComparison.OrdinalIgnoreCase)) return null;

        var hash = entry.Elements(Asm + "hash").Single();
        var transforms = hash.Elements(Dsig + "Transforms").SingleOrDefault();
        if (transforms != null && (string?)transforms.Elements(Dsig + "Transform").Single().Attribute("Algorithm") !=
            "urn:schemas-microsoft-com:HashTransforms.Identity") return null;
        if ((string?)hash.Elements(Dsig + "DigestMethod").Single().Attribute("Algorithm") !=
            "http://www.w3.org/2000/09/xmldsig#sha256") return null;

        using var file = File.OpenRead(path);
        if (file.Length != (long?)entry.Attribute("size")) return null;
        using var sha = SHA256.Create();
        return Convert.ToBase64String(sha.ComputeHash(file)) == hash.Elements(Dsig + "DigestValue").Single().Value ? path : null;
    }

    private void Recover(string backup)
    {
        Version? installed;
        try { installed = this.installedVersion(); }
        catch (Exception) { installed = null; }
        if (installed != null && CompleteVersion(this.AppDirectory) == installed) return;
        if (installed == null || CompleteVersion(backup) != installed)
            throw new UpdateException($"An earlier update did not finish, and the installed version could not be confirmed, so the update was stopped and the folder {backup} was kept. Reinstall CorrectEqn with install.cmd from the release zip, then update again.");

        try
        {
            Retry(() => DeleteDirectory(this.AppDirectory));
            Retry(() => this.moveDirectory(backup, this.AppDirectory));
        }
        catch (Exception ex) { throw new UpdateException("The previous installation folder could not be restored.", ex); }
    }

    public void Install(byte[] package, string? sha256, Version expectedVersion, Func<string, int> runInstaller)
    {
        if (package == null) throw new ArgumentNullException(nameof(package));
        if (expectedVersion == null) throw new ArgumentNullException(nameof(expectedVersion));
        if (runInstaller == null) throw new ArgumentNullException(nameof(runInstaller));
        bool running;
        try { running = this.installerRunning(); }
        catch (Exception) { running = true; }
        if (running)
            throw new UpdateException("VSTOInstaller is running, so the update was stopped and nothing was changed. Update again after it has finished; if it does not finish, restart Windows first.");

        var staging = this.AppDirectory + ".new";
        var backup = this.AppDirectory + ".old";
        if (Directory.Exists(backup)) Recover(backup);
        var backedUp = false;
        var replaced = false;
        var versionUnknown = false;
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
            if (code != 0)
            {
                Version? installed;
                try { installed = this.installedVersion(); }
                catch (Exception) { installed = null; }
                if (installed == null)
                {
                    versionUnknown = true;
                    throw new UpdateException($"VSTOInstaller exited with code {code}, and the installed version could not be confirmed, so the new installation folder and any backup were kept. If the next update stops too, reinstall CorrectEqn with install.cmd from the release zip.");
                }
                if (installed != expectedVersion) throw new UpdateException($"VSTOInstaller exited with code {code}.");
            }
        }
        catch (InstallerUnconfirmedException ex) when (replaced)
        {
            throw new UpdateException($"{ex.Message} The new installation folder and any backup were kept; the next update after VSTOInstaller has finished keeps the folder of the installed version.", ex);
        }
        catch (Exception ex) when (!versionUnknown)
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
