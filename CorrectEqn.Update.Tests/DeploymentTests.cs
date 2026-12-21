using CorrectEqn.Update;
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using Xunit;

namespace CorrectEqn.Update.Tests;

public sealed class DeploymentTests : IDisposable
{
    private readonly string root = Path.Combine(Path.GetTempPath(), "CorrectEqn.Tests", Guid.NewGuid().ToString("N"));
    private string App => Path.Combine(this.root, "app");
    private static readonly Version Expected = new(1, 8, 0);

    public DeploymentTests() { Directory.CreateDirectory(this.root); }
    public void Dispose() { Directory.Delete(this.root, true); }

    private static string Manifest(string version) => $"<asmv1:assembly xmlns:asmv1=\"urn:schemas-microsoft-com:asm.v1\"><assemblyIdentity name=\"CorrectEqn.vsto\" version=\"{version}\" xmlns=\"urn:schemas-microsoft-com:asm.v1\"/></asmv1:assembly>";
    private static Dictionary<string, byte[]> Contents(string version = "1.8.0.0") => new()
    {
        ["app/setup.exe"] = [0, 1, 255],
        ["app/CorrectEqn.vsto"] = Encoding.UTF8.GetBytes(Manifest(version)),
        ["app/Application Files/CorrectEqn_1_8_0_0/x.dll"] = [3, 2, 1],
        ["install.cmd"] = Encoding.ASCII.GetBytes("installer")
    };

    private static byte[] Package(Dictionary<string, byte[]> contents)
    {
        using var stream = new MemoryStream();
        using (var zip = new ZipArchive(stream, ZipArchiveMode.Create, true))
        {
            foreach (var pair in contents)
            {
                using var target = zip.CreateEntry(pair.Key).Open();
                target.Write(pair.Value, 0, pair.Value.Length);
            }
        }
        return stream.ToArray();
    }

    private void CreateOld()
    {
        Directory.CreateDirectory(this.App);
        File.WriteAllText(Path.Combine(this.App, "old.txt"), "old bytes");
        File.WriteAllText(Path.Combine(this.App, "CorrectEqn.vsto"), Manifest("1.7.0.0"));
    }

    private Dictionary<string, byte[]> Snapshot() => Snapshot(this.App);

    private static Dictionary<string, byte[]> Snapshot(string directory) => Directory.GetFiles(directory, "*", SearchOption.AllDirectories)
        .ToDictionary(path => path.Substring(directory.Length + 1).Replace('\\', '/'), File.ReadAllBytes);

    private static FileStream Hold(string path) => new(path, FileMode.Open, FileAccess.Read, FileShare.Read);

    private static Action<int> ReleasingSleep(List<int> delays, Action release) => ms =>
    {
        delays.Add(ms);
        release();
        Thread.Sleep(ms);
    };

    private void AssertFiles(Dictionary<string, byte[]> expected)
    {
        AssertSnapshot(expected, Snapshot());
        Assert.False(Directory.Exists(this.App + ".new"));
        Assert.False(Directory.Exists(this.App + ".old"));
    }

    private static void AssertSnapshot(Dictionary<string, byte[]> expected, Dictionary<string, byte[]> actual)
    {
        Assert.Equal(expected.Keys.OrderBy(x => x), actual.Keys.OrderBy(x => x));
        foreach (var pair in expected) Assert.Equal(pair.Value, actual[pair.Key]);
    }

    [Theory]
    [InlineData("file:///C:/Users/A%20B/AppData/Local/CorrectEqn/app/CorrectEqn.vsto", true)]
    [InlineData("file:///c:/users/a%20b/appdata/local/correcteqn/app/correcteqn.vsto", true)]
    [InlineData("file:///C:/Users/A%20B/AppData/Local/CorrectEqn/app/CorrectEqn.vsto|vstolocal", false)]
    [InlineData("file:///C:/repo/CorrectEqn/bin/Release/CorrectEqn.vsto|vstolocal", false)]
    [InlineData("file:///C:/Users/A B/AppData/Local/CorrectEqn/app/other.vsto", false)]
    [InlineData(null, false)]
    [InlineData("", false)]
    [InlineData("not a uri", false)]
    public void OnlyInstalledManifestIsRecognized(string? manifest, bool expected) =>
        Assert.Equal(expected, new Deployment(@"C:\Users\A B\AppData\Local\CorrectEqn\app").IsInstalledFrom(manifest));

    [Fact]
    public void StagedVersionHandlesMissingAndMalformedManifest()
    {
        var deployment = new Deployment(this.App);
        Assert.Null(deployment.StagedVersion());
        Directory.CreateDirectory(this.App);
        Assert.Null(deployment.StagedVersion());
        File.WriteAllText(Path.Combine(this.App, "CorrectEqn.vsto"), "invalid XML");
        Assert.Null(deployment.StagedVersion());
        File.WriteAllText(Path.Combine(this.App, "CorrectEqn.vsto"), Manifest("1.8.0.0"));
        Assert.Equal(Expected, deployment.StagedVersion());
    }

    [Theory]
    [InlineData(false, false, false)]
    [InlineData(true, false, false)]
    [InlineData(true, true, false)]
    [InlineData(false, false, true)]
    public void ValidPackageReplacesOnlyAppAndCallsInstallerAfterReplacement(bool digest, bool uppercase, bool missing)
    {
        if (!missing) CreateOld();
        foreach (var suffix in new[] { ".new", ".old" })
        {
            Directory.CreateDirectory(this.App + suffix);
            File.WriteAllText(Path.Combine(this.App + suffix, "leftover"), "discard");
        }
        var contents = Contents();
        var package = Package(contents);
        using var sha = SHA256.Create();
        var hash = BitConverter.ToString(sha.ComputeHash(package)).Replace("-", "");
        if (!uppercase) hash = hash.ToLowerInvariant();
        var called = 0;
        new Deployment(this.App).Install(package, digest ? hash : null, Expected, path =>
        {
            called++;
            Assert.Equal(Path.Combine(this.App, "CorrectEqn.vsto"), path);
            Assert.Equal(Expected, new Deployment(this.App).StagedVersion());
            Assert.False(File.Exists(Path.Combine(this.App, "old.txt")));
            Assert.Equal(contents["app/setup.exe"], File.ReadAllBytes(Path.Combine(this.App, "setup.exe")));
            return 0;
        });
        Assert.Equal(1, called);
        Assert.Equal(Expected, new Deployment(this.App).StagedVersion());
        AssertFiles(contents.Where(p => p.Key.StartsWith("app/", StringComparison.Ordinal)).ToDictionary(p => p.Key.Substring(4), p => p.Value));
        Assert.False(File.Exists(Path.Combine(this.root, "install.cmd")));
    }

    [Theory]
    [InlineData("hash")]
    [InlineData("version")]
    [InlineData("missing")]
    [InlineData("not zip")]
    [InlineData("app/../evil.txt")]
    [InlineData("../evil.txt")]
    [InlineData("/evil.txt")]
    [InlineData("C:/evil.txt")]
    [InlineData("app/..\\evil.txt")]
    public void InvalidPackagesLeaveFilesUnchangedWithoutCallingInstaller(string failure)
    {
        CreateOld();
        var original = Snapshot();
        var contents = Contents(failure == "version" ? "1.7.0.0" : "1.8.0.0");
        if (failure == "missing") contents.Remove("app/CorrectEqn.vsto");
        if (failure.Contains("evil")) contents[failure] = [1];
        var package = failure == "not zip" ? [1, 2, 3] : Package(contents);
        var calls = 0;
        Assert.Throws<UpdateException>(() => new Deployment(this.App).Install(package, failure == "hash" ? new string('0', 64) : null, Expected, _ => { calls++; return 0; }));
        Assert.Equal(0, calls);
        AssertFiles(original);
        Assert.Equal([this.App], Directory.GetDirectories(this.root));
        Assert.Empty(Directory.GetFiles(this.root));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void InstallerFailureRestoresOriginalBytes(bool throws)
    {
        CreateOld();
        var original = Snapshot();
        var calls = 0;
        Assert.Throws<UpdateException>(() => new Deployment(this.App).Install(Package(Contents()), null, Expected, _ =>
        {
            calls++;
            if (throws) throw new UpdateException("installer failure");
            return -300;
        }));
        Assert.Equal(1, calls);
        AssertFiles(original);
    }

    [Fact]
    public void HeldStagedFileDelaysReplacementUntilReleased()
    {
        CreateOld();
        FileStream? held = null;
        void Move(string source, string destination)
        {
            if (source == this.App + ".new") held ??= Hold(Path.Combine(source, "setup.exe"));
            Directory.Move(source, destination);
        }

        try { AssertInstallAfterRelease(() => held?.Dispose(), Move); }
        finally { held?.Dispose(); }
    }

    [Fact]
    public void HeldLeftoverBackupIsDeletedBeforeDigestValidation()
    {
        CreateOld();
        var original = Snapshot();
        var backup = Directory.CreateDirectory(this.App + ".old");
        var path = Path.Combine(backup.FullName, "leftover");
        File.WriteAllText(path, "discard");
        var delays = new List<int>();
        var held = Hold(path);
        try
        {
            var deployment = new Deployment(this.App, ReleasingSleep(delays, held.Dispose), Directory.Move);
            var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), new string('0', 64), Expected, _ => 0));
            Assert.Equal("The package SHA-256 digest does not match the release.", error.Message);
            Assert.Equal([100], delays);
        }
        finally { held.Dispose(); }
        AssertFiles(original);
    }

    [Theory]
    [InlineData("app.new", "leftover")]
    [InlineData("app", "old.txt")]
    public void HeldExistingFileDelaysInstallationUntilReleased(string folder, string file)
    {
        CreateOld();
        var directory = Path.Combine(this.root, folder);
        var path = Path.Combine(directory, file);
        if (file == "leftover")
        {
            Directory.CreateDirectory(directory);
            File.WriteAllText(path, "discard");
        }
        var held = Hold(path);
        try { AssertInstallAfterRelease(held.Dispose, Directory.Move); }
        finally { held.Dispose(); }
    }

    private void AssertInstallAfterRelease(Action release, Action<string, string> move)
    {
        var contents = Contents();
        var delays = new List<int>();
        var calls = 0;
        var deployment = new Deployment(this.App, ReleasingSleep(delays, release), move);
        deployment.Install(Package(contents), null, Expected, _ => { calls++; return 0; });
        Assert.Equal([100], delays);
        Assert.Equal(1, calls);
        AssertFiles(contents.Where(p => p.Key.StartsWith("app/", StringComparison.Ordinal)).ToDictionary(p => p.Key.Substring(4), p => p.Value));
    }

    [Theory]
    [InlineData("app", "setup.exe")]
    [InlineData("app.old", "old.txt")]
    public void HeldFileDelaysRollbackUntilReleased(string folder, string file)
    {
        CreateOld();
        var original = Snapshot();
        var delays = new List<int>();
        var beforeRollback = 0;
        var calls = 0;
        FileStream? held = null;
        var deployment = new Deployment(this.App, ReleasingSleep(delays, () => held?.Dispose()), Directory.Move);
        try
        {
            var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), null, Expected, _ =>
            {
                calls++;
                held = Hold(Path.Combine(this.root, folder, file));
                beforeRollback = delays.Count;
                return -300;
            }));
            Assert.Equal("VSTOInstaller exited with code -300.", error.Message);
            Assert.Equal([100], delays.Skip(beforeRollback));
            Assert.Equal(0, beforeRollback);
            Assert.Equal(1, calls);
        }
        finally { held?.Dispose(); }
        AssertFiles(original);
    }

    [Fact]
    public void PersistentHoldOnOriginalStopsInstallationAfterTwentyRetries()
    {
        CreateOld();
        var original = Snapshot();
        var delays = new List<int>();
        var calls = 0;
        var deployment = new Deployment(this.App, delays.Add, Directory.Move);
        var held = Hold(Path.Combine(this.App, "old.txt"));
        try
        {
            var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), null, Expected, _ => { calls++; return 0; }));
            Assert.Equal("Could not install the update package.", error.Message);
            Assert.IsType<IOException>(error.InnerException);
            Assert.Equal(Enumerable.Repeat(100, 20), delays);
            Assert.Equal(0, calls);
        }
        finally { held.Dispose(); }
        AssertFiles(original);
    }

    [Fact]
    public void PersistentHoldOnBackupLeavesOriginalFilesInBackupAfterTwentyRetries()
    {
        CreateOld();
        var original = Snapshot();
        var backup = this.App + ".old";
        var delays = new List<int>();
        var beforeRollback = 0;
        var deployment = new Deployment(this.App, delays.Add, Directory.Move);
        FileStream? held = null;
        try
        {
            var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), null, Expected, _ =>
            {
                held = Hold(Path.Combine(backup, "old.txt"));
                beforeRollback = delays.Count;
                return -300;
            }));
            Assert.Equal("The update failed and the installation folder could not be restored.", error.Message);
            Assert.IsType<AggregateException>(error.InnerException);
            Assert.Equal(Enumerable.Repeat(100, 20), delays.Skip(beforeRollback));
            Assert.Equal(0, beforeRollback);
            Assert.False(Directory.Exists(this.App));
            Assert.False(Directory.Exists(this.App + ".new"));
        }
        finally { held?.Dispose(); }
        AssertSnapshot(original, Snapshot(backup));
    }

    [Theory]
    [InlineData("exists")]
    [InlineData("missing")]
    [InlineData("unauthorized")]
    public void NonTransientBackupFailureIsNotRetried(string failure)
    {
        CreateOld();
        var original = Snapshot();
        Exception cause = failure switch
        {
            "exists" => new IOException("exists", unchecked((int)0x800700B7)),
            "missing" => new DirectoryNotFoundException(),
            "unauthorized" => new UnauthorizedAccessException(),
            _ => throw new ArgumentOutOfRangeException(nameof(failure))
        };
        var delays = new List<int>();
        var calls = 0;
        var deployment = new Deployment(this.App, delays.Add, (source, destination) =>
        {
            if (source == this.App && destination == this.App + ".old") throw cause;
            Directory.Move(source, destination);
        });
        var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), null, Expected, _ => { calls++; return 0; }));
        Assert.Equal("Could not install the update package.", error.Message);
        Assert.Same(cause, error.InnerException);
        Assert.Empty(delays);
        Assert.Equal(0, calls);
        AssertFiles(original);
    }

    [Fact]
    public void NullRequiredInstallArgumentsAreRejected()
    {
        var deployment = new Deployment(this.App);
        Assert.Throws<ArgumentNullException>(() => deployment.Install(null!, null, Expected, _ => 0));
        Assert.Throws<ArgumentNullException>(() => deployment.Install([], null, null!, _ => 0));
        Assert.Throws<ArgumentNullException>(() => deployment.Install([], null, Expected, null!));
    }
}
