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

    private sealed class ObservedOperations(Func<string, string?, bool> isTarget, Action<string, string>? move = null)
    {
        // A null destination identifies a deletion. Match at the time of the attempt, before the phase can change.
        private readonly List<(string Source, string? Destination, bool Target, Exception? Error)> attempts = [];
        public List<int> Delays { get; } = [];
        public Exception?[] TargetErrors => [.. this.attempts.Where(a => a.Target).Select(a => a.Error)];

        public void Move(string source, string destination) =>
            Observe(source, destination, () => (move ?? Directory.Move)(source, destination));

        public void Delete(string path) => Observe(path, null, () => Directory.Delete(path, true));

        private void Observe(string source, string? destination, Action operation)
        {
            var target = isTarget(source, destination);
            try { operation(); }
            catch (Exception ex)
            {
                this.attempts.Add((source, destination, target, ex));
                throw;
            }
            this.attempts.Add((source, destination, target, null));
        }

        public Action<int> ReleasingSleep(Action release) => ms =>
        {
            this.Delays.Add(ms);
            if (this.attempts.LastOrDefault() is { Target: true, Error: not null }) release();
            Thread.Sleep(ms);
        };

        public void AssertRetriedAfterFailure()
        {
            var errors = this.TargetErrors;
            Assert.True(errors.Length >= 2);
            var first = Assert.IsType<IOException>(errors.First(), exactMatch: false);
            Assert.Contains(first.HResult, new[] { unchecked((int)0x80070005), unchecked((int)0x80070020) });
            Assert.Null(errors.Last());
            Assert.All(this.Delays, ms => Assert.Equal(100, ms));
        }

        public void AssertRetriesExhausted()
        {
            var errors = this.TargetErrors;
            Assert.Equal(21, errors.Length);
            Assert.All(errors, error => Assert.NotNull(error));
        }
    }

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

        var operations = new ObservedOperations((source, destination) => source == this.App + ".new" && destination == this.App, Move);
        try { AssertInstallAfterRelease(operations, () => held?.Dispose()); }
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
        var operations = new ObservedOperations((source, destination) => source == backup.FullName && destination is null);
        var held = Hold(path);
        try
        {
            var deployment = new Deployment(this.App, operations.ReleasingSleep(held.Dispose), operations.Move, operations.Delete);
            var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), new string('0', 64), Expected, _ => 0));
            Assert.Equal("The package SHA-256 digest does not match the release.", error.Message);
            operations.AssertRetriedAfterFailure();
        }
        finally { held.Dispose(); }
        AssertFiles(original);
    }

    [Theory]
    [InlineData("app.new", "leftover", null)]
    [InlineData("app", "old.txt", "app.old")]
    public void HeldExistingFileDelaysInstallationUntilReleased(string folder, string file, string? destinationFolder)
    {
        CreateOld();
        var directory = Path.Combine(this.root, folder);
        var path = Path.Combine(directory, file);
        if (file == "leftover")
        {
            Directory.CreateDirectory(directory);
            File.WriteAllText(path, "discard");
        }
        var target = destinationFolder is null ? null : Path.Combine(this.root, destinationFolder);
        var operations = new ObservedOperations((source, destination) => source == directory && destination == target);
        var held = Hold(path);
        try { AssertInstallAfterRelease(operations, held.Dispose); }
        finally { held.Dispose(); }
    }

    private void AssertInstallAfterRelease(ObservedOperations operations, Action release)
    {
        var contents = Contents();
        var calls = 0;
        var deployment = new Deployment(this.App, operations.ReleasingSleep(release), operations.Move, operations.Delete);
        deployment.Install(Package(contents), null, Expected, _ => { calls++; return 0; });
        operations.AssertRetriedAfterFailure();
        Assert.Equal(1, calls);
        AssertFiles(contents.Where(p => p.Key.StartsWith("app/", StringComparison.Ordinal)).ToDictionary(p => p.Key.Substring(4), p => p.Value));
    }

    [Theory]
    [InlineData("app", "setup.exe", null)]
    [InlineData("app.old", "old.txt", "app")]
    public void HeldFileDelaysRollbackUntilReleased(string folder, string file, string? destinationFolder)
    {
        CreateOld();
        var original = Snapshot();
        var directory = Path.Combine(this.root, folder);
        var target = destinationFolder is null ? null : Path.Combine(this.root, destinationFolder);
        var calls = 0;
        FileStream? held = null;
        var operations = new ObservedOperations((source, destination) => calls > 0 && source == directory && destination == target);
        var deployment = new Deployment(this.App, operations.ReleasingSleep(() => held?.Dispose()), operations.Move, operations.Delete);
        try
        {
            var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), null, Expected, _ =>
            {
                calls++;
                held ??= Hold(Path.Combine(directory, file));
                return -300;
            }));
            Assert.Equal("VSTOInstaller exited with code -300.", error.Message);
            operations.AssertRetriedAfterFailure();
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
        var operations = new ObservedOperations((source, destination) => source == this.App && destination == this.App + ".old");
        var calls = 0;
        var deployment = new Deployment(this.App, operations.Delays.Add, operations.Move, operations.Delete);
        var held = Hold(Path.Combine(this.App, "old.txt"));
        try
        {
            var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), null, Expected, _ => { calls++; return 0; }));
            Assert.Equal("Could not install the update package.", error.Message);
            Assert.IsType<IOException>(error.InnerException);
            operations.AssertRetriesExhausted();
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
        var operations = new ObservedOperations((source, destination) => source == backup && destination == this.App);
        var deployment = new Deployment(this.App, operations.Delays.Add, operations.Move, operations.Delete);
        FileStream? held = null;
        try
        {
            var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), null, Expected, _ =>
            {
                held ??= Hold(Path.Combine(backup, "old.txt"));
                return -300;
            }));
            Assert.Equal("The update failed and the installation folder could not be restored.", error.Message);
            Assert.IsType<AggregateException>(error.InnerException);
            operations.AssertRetriesExhausted();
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
        var calls = 0;
        bool IsBackup(string source, string? destination) => source == this.App && destination == this.App + ".old";
        var operations = new ObservedOperations(IsBackup, (source, destination) =>
        {
            if (IsBackup(source, destination)) throw cause;
            Directory.Move(source, destination);
        });
        var deployment = new Deployment(this.App, operations.Delays.Add, operations.Move, operations.Delete);
        var error = Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), null, Expected, _ => { calls++; return 0; }));
        Assert.Equal("Could not install the update package.", error.Message);
        Assert.Same(cause, error.InnerException);
        Assert.Same(cause, Assert.Single(operations.TargetErrors));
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
