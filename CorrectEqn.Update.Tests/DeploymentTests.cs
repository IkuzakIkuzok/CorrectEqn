using CorrectEqn.Update;
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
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

    private Dictionary<string, byte[]> Snapshot() => Directory.GetFiles(this.App, "*", SearchOption.AllDirectories)
        .ToDictionary(path => path.Substring(this.App.Length + 1).Replace('\\', '/'), File.ReadAllBytes);

    private void AssertFiles(Dictionary<string, byte[]> expected)
    {
        var actual = Snapshot();
        Assert.Equal(expected.Keys.OrderBy(x => x), actual.Keys.OrderBy(x => x));
        foreach (var pair in expected) Assert.Equal(pair.Value, actual[pair.Key]);
        Assert.False(Directory.Exists(this.App + ".new"));
        Assert.False(Directory.Exists(this.App + ".old"));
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
    public void NullRequiredInstallArgumentsAreRejected()
    {
        var deployment = new Deployment(this.App);
        Assert.Throws<ArgumentNullException>(() => deployment.Install(null!, null, Expected, _ => 0));
        Assert.Throws<ArgumentNullException>(() => deployment.Install([], null, null!, _ => 0));
        Assert.Throws<ArgumentNullException>(() => deployment.Install([], null, Expected, null!));
    }
}
