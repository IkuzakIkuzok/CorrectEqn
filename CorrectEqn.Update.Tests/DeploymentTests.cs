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
    private string Backup => this.App + ".old";
    private readonly List<int> recoveryDelays = [];
    private readonly List<string> installerCalls = [];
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
        WriteFolder(this.App, "1.7.0");
        File.WriteAllText(Path.Combine(this.App, "old.txt"), "old bytes");
    }

    private const string AssemblyStart = """
        <asmv1:assembly xmlns:asmv1="urn:schemas-microsoft-com:asm.v1" xmlns="urn:schemas-microsoft-com:asm.v2"
            xmlns:dsig="http://www.w3.org/2000/09/xmldsig#">
        """;
    private const string Identity = "urn:schemas-microsoft-com:HashTransforms.Identity";
    private static string ApplicationFiles(string version) => $@"Application Files\CorrectEqn_{version.Replace('.', '_')}_0";
    private static string Dll(string folder, string version) => Path.Combine(folder, ApplicationFiles(version), "CorrectEqn.dll.deploy");
    private static string Codebase(string version) => Path.Combine(ApplicationFiles(version), "CorrectEqn.dll.manifest");

    private static string Hash(string path, bool sha512 = false)
    {
        using HashAlgorithm algorithm = sha512 ? SHA512.Create() : SHA256.Create();
        var method = sha512 ? "http://www.w3.org/2001/04/xmlenc#sha512" : "http://www.w3.org/2000/09/xmldsig#sha256";
        var digest = Convert.ToBase64String(algorithm.ComputeHash(File.ReadAllBytes(path)));
        return $"""
            <hash>
              <dsig:Transforms><dsig:Transform Algorithm="{Identity}" /></dsig:Transforms>
              <dsig:DigestMethod Algorithm="{method}" />
              <dsig:DigestValue>{digest}</dsig:DigestValue>
            </hash>
            """;
    }

    private static void WriteApplication(string folder, string version, bool sha512 = false)
    {
        var dll = Dll(folder, version);
        var dependency = File.Exists(dll) ? $"""
            <dependency>
              <dependentAssembly dependencyType="install" codebase="CorrectEqn.dll" size="{new FileInfo(dll).Length}">
                {Hash(dll, sha512)}
              </dependentAssembly>
            </dependency>
            """ : "";
        File.WriteAllText(Path.Combine(folder, Codebase(version)), $"""
            {AssemblyStart}
              {dependency}
              <dependency><dependentAssembly dependencyType="preRequisite" /></dependency>
            </asmv1:assembly>
            """);
    }

    private static void WriteDeployment(string folder, string version, bool sha512 = false)
    {
        var manifest = Path.Combine(folder, Codebase(version));
        File.WriteAllText(Path.Combine(folder, "CorrectEqn.vsto"), $"""
            {AssemblyStart}
              <asmv1:assemblyIdentity name="CorrectEqn.vsto" version="{version}.0" />
              <deployment mapFileExtensions="true" />
              <dependency>
                <dependentAssembly dependencyType="install" codebase="{Codebase(version)}" size="{new FileInfo(manifest).Length}">
                  {Hash(manifest, sha512)}
                </dependentAssembly>
              </dependency>
            </asmv1:assembly>
            """);
    }

    private static void WriteFolder(string folder, string version)
    {
        Directory.CreateDirectory(Path.Combine(folder, ApplicationFiles(version)));
        File.WriteAllText(Dll(folder, version), "dll " + version);
        WriteApplication(folder, version);
        WriteDeployment(folder, version);
        File.WriteAllText(Path.Combine(folder, "marker.txt"), version);
    }

    private static void ReplaceText(string path, string before, string after)
    {
        var text = File.ReadAllText(path);
        Assert.Contains(before, text);
        File.WriteAllText(path, text.Replace(before, after));
    }

    private byte[] CompletePackage(out Dictionary<string, byte[]> files)
    {
        var folder = Path.Combine(this.root, "package");
        WriteFolder(folder, "1.8.0");
        File.WriteAllText(Path.Combine(folder, "marker.txt"), "package");
        files = Snapshot(folder);
        return Package(files.ToDictionary(pair => "app/" + pair.Key, pair => pair.Value));
    }

    private Deployment RecoveryDeployment(Func<Version?> installedVersion, Action<string, string>? move = null, Action<string>? delete = null)
    {
        void Sleep(int ms)
        {
            this.recoveryDelays.Add(ms);
            Thread.Sleep(ms);
        }
        return new Deployment(this.App, Sleep, move ?? Directory.Move, delete ?? (path => Directory.Delete(path, true)), installedVersion, () => false);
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

    [Fact]
    public void CompleteFolderHasTheStagedVersion()
    {
        WriteFolder(this.App, "1.7.0");
        Assert.Equal(new Version(1, 7, 0), Deployment.CompleteVersion(this.App));
    }

    [Theory]
    [InlineData("missing dll")]
    [InlineData("changed byte")]
    [InlineData("extra byte")]
    public void DllChangesRequireUpdatedManifests(string change)
    {
        WriteFolder(this.App, "1.7.0");
        var dll = Dll(this.App, "1.7.0");
        switch (change)
        {
            case "missing dll": File.Delete(dll); break;
            case "changed byte": File.WriteAllText(dll, "dll 1.7.1"); break;
            case "extra byte": File.AppendAllText(dll, "!"); break;
        }
        Assert.Null(Deployment.CompleteVersion(this.App));
        WriteApplication(this.App, "1.7.0");
        WriteDeployment(this.App, "1.7.0");
        Assert.Equal(new Version(1, 7, 0), Deployment.CompleteVersion(this.App));
    }

    [Fact]
    public void SameLengthApplicationManifestChangeRequiresUpdatedDigest()
    {
        WriteFolder(this.App, "1.7.0");
        ReplaceText(Path.Combine(this.App, Codebase("1.7.0")), "preRequisite", "preRequisitf");
        Assert.Null(Deployment.CompleteVersion(this.App));
        WriteDeployment(this.App, "1.7.0");
        Assert.Equal(new Version(1, 7, 0), Deployment.CompleteVersion(this.App));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void BothManifestsAreRequired(bool deployment)
    {
        WriteFolder(this.App, "1.7.0");
        File.Delete(Path.Combine(this.App, deployment ? "CorrectEqn.vsto" : Codebase("1.7.0")));
        Assert.Null(Deployment.CompleteVersion(this.App));
    }

    [Fact]
    public void UnmappedFilesMustUseTheirOriginalNames()
    {
        WriteFolder(this.App, "1.7.0");
        ReplaceText(Path.Combine(this.App, "CorrectEqn.vsto"), "mapFileExtensions=\"true\"", "");
        Assert.Null(Deployment.CompleteVersion(this.App));
        var dll = Dll(this.App, "1.7.0");
        File.Move(dll, Path.ChangeExtension(dll, null));
        Assert.Equal(new Version(1, 7, 0), Deployment.CompleteVersion(this.App));
    }

    [Fact]
    public void MatchingSha512DigestsAreRejected()
    {
        WriteFolder(this.App, "1.7.0");
        WriteApplication(this.App, "1.7.0", sha512: true);
        WriteDeployment(this.App, "1.7.0", sha512: true);
        Assert.Null(Deployment.CompleteVersion(this.App));
    }

    [Fact]
    public void ApplicationManifestMustBeInsideTheDeploymentFolder()
    {
        WriteFolder(this.App, "1.7.0");
        var deployment = Path.Combine(this.App, "CorrectEqn.vsto");
        var codebase = Codebase("1.7.0");
        var manifest = Path.Combine(this.App, codebase);
        const string outside = @"..\outside.dll";
        File.Copy(manifest, Path.Combine(this.App, outside));
        File.Copy(Dll(this.App, "1.7.0"), Path.Combine(this.root, "CorrectEqn.dll.deploy"));
        ReplaceText(deployment, codebase, outside);
        Assert.Null(Deployment.CompleteVersion(this.App));
        var inside = Path.Combine(ApplicationFiles("1.7.0"), "inside.manifest");
        File.Copy(manifest, Path.Combine(this.App, inside));
        ReplaceText(deployment, outside, inside);
        Assert.Equal(new Version(1, 7, 0), Deployment.CompleteVersion(this.App));
    }

    [Fact]
    public void UnsupportedHashTransformIsRejected()
    {
        WriteFolder(this.App, "1.7.0");
        ReplaceText(Path.Combine(this.App, "CorrectEqn.vsto"), Identity, "urn:schemas-microsoft-com:HashTransforms.ManifestInvariant");
        Assert.Null(Deployment.CompleteVersion(this.App));
    }

    [Fact]
    public void FileEntriesWithoutTransformsStillRequireMatchingSizeAndDigest()
    {
        WriteFolder(this.App, "1.7.0");
        var application = Path.Combine(this.App, Codebase("1.7.0"));
        var file = Path.Combine(this.App, ApplicationFiles("1.7.0"), "extra.deploy");
        File.WriteAllText(file, "abc");
        var hash = Hash(file).Replace($"<dsig:Transforms><dsig:Transform Algorithm=\"{Identity}\" /></dsig:Transforms>", "");
        ReplaceText(application, "</asmv1:assembly>", $"""<file name="extra" size="3">{hash}</file></asmv1:assembly>""");
        WriteDeployment(this.App, "1.7.0");
        Assert.Equal(new Version(1, 7, 0), Deployment.CompleteVersion(this.App));
        File.WriteAllText(file, "abd");
        Assert.Null(Deployment.CompleteVersion(this.App));
        File.WriteAllText(file, "abc");
        ReplaceText(application, "size=\"3\"", "size=\"4\"");
        WriteDeployment(this.App, "1.7.0");
        Assert.Null(Deployment.CompleteVersion(this.App));
    }

    [Theory]
    [InlineData("missing")]
    [InlineData("damaged")]
    [InlineData("uninstalled")]
    public void RecoveredInstallationIsAvailableForRollback(string appState)
    {
        if (appState != "missing") WriteFolder(this.App, "1.8.0");
        if (appState == "damaged") File.Delete(Dll(this.App, "1.8.0"));
        WriteFolder(this.Backup, "1.7.0");
        var original = Snapshot(this.Backup);
        var package = CompletePackage(out var files);
        var deployment = RecoveryDeployment(() => new Version(1, 7, 0));
        var calls = 0;
        var error = Assert.Throws<UpdateException>(() => deployment.Install(package, null, Expected, _ =>
        {
            calls++;
            AssertSnapshot(files, Snapshot());
            AssertSnapshot(original, Snapshot(this.Backup));
            return -300;
        }));
        Assert.Equal("VSTOInstaller exited with code -300.", error.Message);
        Assert.Equal(1, calls);
        AssertFiles(original);
    }

    [Fact]
    public void InstalledAppReplacesLeftoverBackupDuringUpdate()
    {
        WriteFolder(this.App, "1.8.0");
        WriteFolder(this.Backup, "1.7.0");
        var original = Snapshot();
        var package = CompletePackage(out var files);
        var calls = 0;
        RecoveryDeployment(() => Expected).Install(package, null, Expected, _ =>
        {
            calls++;
            AssertSnapshot(original, Snapshot(this.Backup));
            AssertSnapshot(files, Snapshot());
            return 0;
        });
        Assert.Equal(1, calls);
        AssertFiles(files);
    }

    private UpdateException AssertStoppedBeforeInstall(Deployment deployment)
    {
        var package = CompletePackage(out _);
        var original = Directory.Exists(this.App) ? Snapshot() : null;
        var backup = Snapshot(this.Backup);
        var calls = 0;
        var error = Assert.Throws<UpdateException>(() => deployment.Install(package, null, Expected, _ => { calls++; return 0; }));
        Assert.Equal(0, calls);
        AssertSnapshot(backup, Snapshot(this.Backup));
        if (original == null) Assert.False(Directory.Exists(this.App));
        else AssertSnapshot(original, Snapshot());
        Assert.False(Directory.Exists(this.App + ".new"));
        return error;
    }

    [Theory]
    [InlineData(null, "1.7.0", null, false)]
    [InlineData(null, "1.7.0", null, true)]
    [InlineData("1.6.0", "1.6.0", "1.7.0", false)]
    [InlineData("1.7.0", null, null, false)]
    public void UnconfirmedInstallationKeepsAllFolders(string? app, string? backup, string? installed, bool throws)
    {
        if (app != null) WriteFolder(this.App, app);
        if (backup != null) WriteFolder(this.Backup, backup);
        else
        {
            Directory.CreateDirectory(this.Backup);
            File.WriteAllText(Path.Combine(this.Backup, "marker.txt"), "junk");
        }
        Version? ReadInstalled()
        {
            if (throws) throw new InvalidOperationException();
            return installed == null ? null : new Version(installed);
        }
        var error = AssertStoppedBeforeInstall(RecoveryDeployment(ReadInstalled));
        Assert.Equal($"An earlier update did not finish, and the installed version could not be confirmed, so the update was stopped and the folder {this.Backup} was kept. Reinstall CorrectEqn with install.cmd from the release zip, then update again.", error.Message);
    }

    [Fact]
    public void DamagedCopiesOfInstalledVersionLeaveEvenStagingUntouched()
    {
        WriteFolder(this.App, "1.7.0");
        WriteFolder(this.Backup, "1.7.0");
        File.Delete(Dll(this.App, "1.7.0"));
        File.WriteAllText(Dll(this.Backup, "1.7.0"), "dll 1.7.1");
        var staging = Directory.CreateDirectory(this.App + ".new");
        File.WriteAllText(Path.Combine(staging.FullName, "leftover"), "keep");
        var package = CompletePackage(out _);
        var before = Snapshot(this.root);
        var calls = 0;
        var deployment = RecoveryDeployment(() => new Version(1, 7, 0));
        Assert.Throws<UpdateException>(() => deployment.Install(package, null, Expected, _ => { calls++; return 0; }));
        Assert.Equal(0, calls);
        AssertSnapshot(before, Snapshot(this.root));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void FailedRecoveryStopsBeforeExtraction(bool failDelete)
    {
        WriteFolder(this.Backup, "1.7.0");
        if (failDelete)
        {
            WriteFolder(this.App, "1.8.0");
            File.Delete(Dll(this.App, "1.8.0"));
        }
        Exception cause = failDelete ? new UnauthorizedAccessException() : new IOException("exists", unchecked((int)0x800700B7));
        void Move(string source, string destination)
        {
            if (!failDelete && source == this.Backup && destination == this.App) throw cause;
            Directory.Move(source, destination);
        }
        void Delete(string path)
        {
            if (failDelete && path == this.App) throw cause;
            Directory.Delete(path, true);
        }
        var error = AssertStoppedBeforeInstall(RecoveryDeployment(() => new Version(1, 7, 0), Move, Delete));
        Assert.Equal("The previous installation folder could not be restored.", error.Message);
        Assert.Same(cause, error.InnerException);
        Assert.Empty(this.recoveryDelays);
    }

    [Fact]
    public void MissingBackupSkipsInstalledVersionLookup()
    {
        var package = CompletePackage(out var files);
        var reads = 0;
        var calls = 0;
        var deployment = RecoveryDeployment(() => { reads++; return null; });
        deployment.Install(package, null, Expected, _ => { calls++; return 0; });
        Assert.Equal(0, reads);
        Assert.Equal(1, calls);
        AssertFiles(files);
    }

    [Theory]
    [InlineData(false, false, false)]
    [InlineData(true, false, false)]
    [InlineData(true, true, false)]
    [InlineData(false, false, true)]
    public void ValidPackageReplacesOnlyAppAndCallsInstallerAfterReplacement(bool digest, bool uppercase, bool missing)
    {
        if (!missing) CreateOld();
        string[] leftovers = missing ? [".new"] : [".new", ".old"];
        foreach (var suffix in leftovers)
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
        var deployment = new Deployment(this.App, Thread.Sleep, Directory.Move, path => Directory.Delete(path, true), () => new Version(1, 7, 0), () => false);
        deployment.Install(package, digest ? hash : null, Expected, path =>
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
        var deployment = new Deployment(this.App, Thread.Sleep, Directory.Move, path => Directory.Delete(path, true), () => new Version(1, 7, 0), () => false);
        Assert.Throws<UpdateException>(() => deployment.Install(Package(Contents()), null, Expected, _ =>
        {
            calls++;
            if (throws) throw new UpdateException("installer failure");
            return -300;
        }));
        Assert.Equal(1, calls);
        AssertFiles(original);
    }

    private void InstallPackage(byte[] package, Func<int> runInstaller, Func<Version?> installedVersion, Func<bool>? installerRunning = null)
    {
        var deployment = new Deployment(this.App, Thread.Sleep, Directory.Move, path => Directory.Delete(path, true),
            () => { this.installerCalls.Add("version"); return installedVersion(); },
            () => { this.installerCalls.Add("running"); return installerRunning?.Invoke() ?? false; });
        deployment.Install(package, null, Expected, _ => { this.installerCalls.Add("install"); return runInstaller(); });
    }

    private void AssertFolders(Dictionary<string, byte[]> app, Dictionary<string, byte[]>? backup)
    {
        if (backup == null)
        {
            AssertFiles(app);
            return;
        }
        AssertSnapshot(app, Snapshot());
        AssertSnapshot(backup, Snapshot(this.Backup));
        Assert.False(Directory.Exists(this.App + ".new"));
    }

    [Theory]
    [InlineData(false, false)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    public void RunningOrUndetectableInstallerStopsUpdateBeforeRecovery(bool throws, bool hasBackup)
    {
        CreateOld();
        var original = Snapshot();
        if (hasBackup)
        {
            Directory.CreateDirectory(this.Backup);
            File.WriteAllText(Path.Combine(this.Backup, "marker.txt"), "junk");
        }
        var backup = hasBackup ? Snapshot(this.Backup) : null;
        var package = CompletePackage(out _);
        var error = Assert.Throws<UpdateException>(() => InstallPackage(package, () => 0,
            () => new Version(1, 7, 0), () => throws ? throw new InvalidOperationException() : true));

        Assert.Equal("VSTOInstaller is running, so the update was stopped and nothing was changed. Update again after it has finished; if it does not finish, restart Windows first.", error.Message);
        Assert.Equal(["running"], this.installerCalls);
        AssertFolders(original, backup);
    }

    [Fact]
    public void NonzeroExitWithExpectedVersionCountsAsSuccess()
    {
        CreateOld();
        var package = CompletePackage(out var files);
        InstallPackage(package, () => -300, () => new Version(1, 8, 0));

        Assert.Equal(["running", "install", "version"], this.installerCalls);
        AssertFiles(files);
    }

    [Fact]
    public void NonzeroExitWithDifferentVersionRestoresOldFolder()
    {
        CreateOld();
        var original = Snapshot();
        var package = CompletePackage(out _);
        var error = Assert.Throws<UpdateException>(() => InstallPackage(package, () => -300, () => new Version(1, 7, 0)));

        Assert.Equal("VSTOInstaller exited with code -300.", error.Message);
        Assert.Null(error.InnerException);
        Assert.Equal(["running", "install", "version"], this.installerCalls);
        AssertFiles(original);
    }

    [Fact]
    public void ZeroExitSkipsInstalledVersionCheck()
    {
        CreateOld();
        var package = CompletePackage(out var files);
        InstallPackage(package, () => 0, () => new Version(1, 7, 0));

        Assert.Equal(["running", "install"], this.installerCalls);
        AssertFiles(files);
    }

    [Theory]
    [InlineData(true, false)]
    [InlineData(true, true)]
    [InlineData(false, false)]
    public void NonzeroExitWithUnknownVersionKeepsPackageAndAnyBackup(bool hasApp, bool throws)
    {
        if (hasApp) CreateOld();
        var original = hasApp ? Snapshot() : null;
        var package = CompletePackage(out var files);
        var error = Assert.Throws<UpdateException>(() => InstallPackage(package, () => -300,
            () => throws ? throw new InvalidOperationException() : null));

        Assert.Equal("VSTOInstaller exited with code -300, and the installed version could not be confirmed, so the new installation folder and any backup were kept. If the next update stops too, reinstall CorrectEqn with install.cmd from the release zip.", error.Message);
        Assert.Null(error.InnerException);
        Assert.Equal(["running", "install", "version"], this.installerCalls);
        AssertFolders(files, original);
    }

    [Theory]
    [InlineData(true, true)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    [InlineData(false, false)]
    public void UnconfirmedExitKeepsPackageAndAnyBackup(bool hasApp, bool timeout)
    {
        if (hasApp) CreateOld();
        var original = hasApp ? Snapshot() : null;
        var package = CompletePackage(out var files);
        var cause = timeout ? new InstallerUnconfirmedException() : new InstallerUnconfirmedException(new InvalidOperationException());
        var error = Assert.Throws<UpdateException>(() => InstallPackage(package, () => throw cause, () => Expected));

        Assert.Equal($"{cause.Message} The new installation folder and any backup were kept; the next update after VSTOInstaller has finished keeps the folder of the installed version.", error.Message);
        Assert.Same(cause, error.InnerException);
        Assert.Equal(["running", "install"], this.installerCalls);
        AssertFolders(files, original);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void InstallerExceptionRestoresOldFolderWithoutCheckingVersion(bool updateException)
    {
        CreateOld();
        var original = Snapshot();
        var package = CompletePackage(out _);
        Exception cause = updateException ? new UpdateException("installer failure") : new InvalidOperationException();
        var error = Assert.Throws<UpdateException>(() => InstallPackage(package, () => throw cause, () => Expected));

        if (updateException) Assert.Same(cause, error);
        else
        {
            Assert.Equal("Could not install the update package.", error.Message);
            Assert.Same(cause, error.InnerException);
        }
        Assert.Equal(["running", "install"], this.installerCalls);
        AssertFiles(original);
    }

    [Fact]
    public void UnconfirmedExitDistinguishesTimeoutFromException()
    {
        Assert.Equal("VSTOInstaller did not exit within 120 seconds.", new InstallerUnconfirmedException().Message);
        var cause = new InvalidOperationException();
        var error = new InstallerUnconfirmedException(cause);
        Assert.Equal("Could not confirm that VSTOInstaller exited.", error.Message);
        Assert.Same(cause, error.InnerException);
    }

    [Fact]
    public void InstallerWaitReturnsExitCodeAfterOneWait()
    {
        var waits = new List<int>();
        var code = VstoInstaller.WaitForInstaller(ms => { waits.Add(ms); return true; }, () => -300);
        Assert.Equal(-300, code);
        Assert.Equal([120000], waits);
    }

    [Fact]
    public void InstallerTimeoutSkipsExitCode()
    {
        var reads = 0;
        var error = Assert.Throws<InstallerUnconfirmedException>(() =>
            VstoInstaller.WaitForInstaller(_ => false, () => { reads++; return 0; }));
        Assert.Equal("VSTOInstaller did not exit within 120 seconds.", error.Message);
        Assert.Equal(0, reads);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void InstallerWaitPreservesWaitOrExitCodeException(bool waitThrows)
    {
        var cause = new InvalidOperationException();
        var reads = 0;
        var error = Assert.Throws<InstallerUnconfirmedException>(() => VstoInstaller.WaitForInstaller(
            _ => waitThrows ? throw cause : true, () => { reads++; throw cause; }));
        Assert.Same(cause, error.InnerException);
        Assert.Equal(waitThrows ? 0 : 1, reads);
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
            var deployment = new Deployment(this.App, operations.ReleasingSleep(held.Dispose), operations.Move, operations.Delete, () => new Version(1, 7, 0), () => false);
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
        var deployment = new Deployment(this.App, operations.ReleasingSleep(release), operations.Move, operations.Delete, () => null, () => false);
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
        var deployment = new Deployment(this.App, operations.ReleasingSleep(() => held?.Dispose()), operations.Move, operations.Delete, () => new Version(1, 7, 0), () => false);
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
        var deployment = new Deployment(this.App, operations.Delays.Add, operations.Move, operations.Delete, () => null, () => false);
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
        var deployment = new Deployment(this.App, operations.Delays.Add, operations.Move, operations.Delete, () => new Version(1, 7, 0), () => false);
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
        var deployment = new Deployment(this.App, operations.Delays.Add, operations.Move, operations.Delete, () => null, () => false);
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
