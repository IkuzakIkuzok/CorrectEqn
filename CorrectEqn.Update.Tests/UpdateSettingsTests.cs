using CorrectEqn.Update;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.Serialization.Json;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Xunit;

namespace CorrectEqn.Update.Tests;

public sealed class UpdateSettingsTests : IDisposable
{
    private readonly string root = Path.Combine(Path.GetTempPath(), "CorrectEqn.Tests", Guid.NewGuid().ToString("N"));
    private string SettingsPath => Path.Combine(this.root, "settings", "update.json");
    private static readonly DateTime Now = new(2026, 12, 11, 12, 0, 0, DateTimeKind.Utc);
    public UpdateSettingsTests() { Directory.CreateDirectory(this.root); }
    public void Dispose() { Directory.Delete(this.root, true); }

    [Theory]
    [InlineData(null, true)]
    [InlineData("2026-12-10T12:00:01Z", false)]
    [InlineData("2026-12-10T12:00:00Z", true)]
    [InlineData("2026-12-01T00:00:00Z", true)]
    [InlineData("2026-12-11T13:00:00Z", true)]
    public void ScheduleUses24HoursAndHandlesClockRollback(string? last, bool due)
    {
        Assert.Equal(TimeSpan.FromHours(24), UpdateSchedule.Interval);
        Assert.Equal(due, UpdateSchedule.IsDue(last == null ? null : DateTime.Parse(last).ToUniversalTime(), Now));
    }

    private static void AssertDefaults(UpdateSettings settings)
    {
        Assert.True(settings.CheckAtStartup);
        Assert.Null(settings.LastCheckUtc);
        Assert.Null(settings.LatestVersion);
    }

    private Dictionary<string, object> ReadJson()
    {
        using var stream = File.OpenRead(this.SettingsPath);
        return (Dictionary<string, object>)new DataContractJsonSerializer(typeof(Dictionary<string, object>),
            new DataContractJsonSerializerSettings { UseSimpleDictionaryFormat = true }).ReadObject(stream);
    }

    [Fact]
    public void SettingsPersistAcrossInstancesWithoutLosingOtherMembers()
    {
        var settings = new UpdateSettings(this.SettingsPath);
        Assert.Equal(this.SettingsPath, settings.FilePath);
        AssertDefaults(settings);
        settings.CheckAtStartup = false;
        Assert.False(new UpdateSettings(this.SettingsPath).CheckAtStartup);
        settings.LastCheckUtc = Now;
        settings.LatestVersion = new Version(1, 8, 0);
        var other = new UpdateSettings(this.SettingsPath);
        Assert.False(other.CheckAtStartup);
        Assert.Equal(Now, other.LastCheckUtc);
        Assert.Equal(DateTimeKind.Utc, other.LastCheckUtc!.Value.Kind);
        Assert.Equal(new Version(1, 8, 0), other.LatestVersion);
        Assert.Equal(["checkAtStartup", "lastCheckUtc", "latestVersion"], ReadJson().Keys.OrderBy(x => x));
        Assert.Equal(["update.json"], Directory.GetFiles(Path.GetDirectoryName(this.SettingsPath)!).Select(Path.GetFileName));
        other.CheckAtStartup = true;
        Assert.True(settings.CheckAtStartup);
    }

    [Theory]
    [InlineData("not JSON")]
    [InlineData("[]")]
    [InlineData("{\"checkAtStartup\":\"no\",\"lastCheckUtc\":\"yesterday\",\"latestVersion\":\"v1.8.0\"}")]
    [InlineData("{\"lastCheckUtc\":5}")]
    [InlineData("")]
    public void InvalidSettingsDefaultAndCanBeRewritten(string json)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(this.SettingsPath)!);
        File.WriteAllText(this.SettingsPath, json);
        var settings = new UpdateSettings(this.SettingsPath);
        AssertDefaults(settings);
        settings.LatestVersion = new Version(1, 8, 0);
        Assert.Equal(new Version(1, 8, 0), new UpdateSettings(this.SettingsPath).LatestVersion);
        Assert.Equal("1.8.0", ReadJson()["latestVersion"]);
        Assert.Equal(["update.json"], Directory.GetFiles(Path.GetDirectoryName(this.SettingsPath)!).Select(Path.GetFileName));
    }

    [Fact]
    public void WrongMemberTypeDoesNotDiscardValidMembers()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(this.SettingsPath)!);
        File.WriteAllText(this.SettingsPath, "{\"checkAtStartup\":false,\"lastCheckUtc\":5,\"latestVersion\":\"1.8.0\"}");
        var settings = new UpdateSettings(this.SettingsPath);
        Assert.False(settings.CheckAtStartup);
        Assert.Null(settings.LastCheckUtc);
        Assert.Equal(new Version(1, 8, 0), settings.LatestVersion);
    }

    [Fact]
    public void FailedWritesHaveSpecifiedErrorsAndCleanTemporaryFiles()
    {
        Directory.CreateDirectory(this.SettingsPath);
        var settings = new UpdateSettings(this.SettingsPath);
        AssertDefaults(settings);
        Assert.Throws<UpdateException>(() => settings.CheckAtStartup = false);
        settings.LastCheckUtc = Now;
        settings.LatestVersion = new Version(1, 8, 0);
        Assert.Empty(Directory.GetFiles(this.root, "*", SearchOption.AllDirectories));
    }

    [Fact]
    public async Task IndependentWritersAndReaderKeepCompleteJsonAndCleanTemporaryFiles()
    {
        var first = new UpdateSettings(this.SettingsPath);
        var second = new UpdateSettings(this.SettingsPath);
        var reader = new UpdateSettings(this.SettingsPath);
        first.LastCheckUtc = Now;
        first.LatestVersion = new Version(1, 8, 0);
        var next = Now.AddHours(1);
        var version = new Version(1, 9, 0);
        void AssertComplete(UpdateSettings settings)
        {
            Assert.True(settings.CheckAtStartup);
            Assert.Contains(settings.LastCheckUtc, new DateTime?[] { Now, next });
            Assert.Contains(settings.LatestVersion, new[] { new Version(1, 8, 0), version });
        }

        await Task.WhenAll(
            Task.Run(() => { for (var i = 0; i < 200; i++) { first.LastCheckUtc = Now; first.LatestVersion = new Version(1, 8, 0); } }),
            Task.Run(() => { for (var i = 0; i < 200; i++) { second.LastCheckUtc = next; second.LatestVersion = version; } }),
            Task.Run(() => { for (var i = 0; i < 400; i++) AssertComplete(reader); }));
        Assert.NotEmpty(ReadJson());
        AssertComplete(new UpdateSettings(this.SettingsPath));
        Assert.Equal(["update.json"], Directory.GetFiles(Path.GetDirectoryName(this.SettingsPath)!).Select(Path.GetFileName));
    }

    [Fact]
    public void UnreadableSettingsReturnDefaultsAndCannotBeOverwritten()
    {
        var settings = new UpdateSettings(this.SettingsPath)
        {
            CheckAtStartup = false,
            LastCheckUtc = Now,
            LatestVersion = new Version(1, 8, 0)
        };
        var original = File.ReadAllBytes(this.SettingsPath);
        using (File.Open(this.SettingsPath, FileMode.Open, FileAccess.Read, FileShare.Delete))
        {
            AssertDefaults(settings);
            settings.LastCheckUtc = Now.AddHours(1);
            settings.LatestVersion = new Version(1, 9, 0);
            var error = Assert.Throws<UpdateException>(() => settings.CheckAtStartup = true);
            Assert.Equal("Could not write the update settings.", error.Message);
            Assert.NotNull(error.InnerException);
        }
        Assert.Equal(original, File.ReadAllBytes(this.SettingsPath));
        Assert.Equal(["update.json"], Directory.GetFiles(Path.GetDirectoryName(this.SettingsPath)!).Select(Path.GetFileName));
    }

    private string SettingsMutexName()
    {
        var path = Path.GetFullPath(this.SettingsPath).ToUpperInvariant();
        using var sha256 = SHA256.Create();
        var hash = sha256.ComputeHash(Encoding.UTF8.GetBytes(path));
        return @"Local\CorrectEqn.UpdateSettings." + string.Concat(hash.Select(b => b.ToString("X2")));
    }

    [Fact]
    public void MutexTimeoutAppliesAcrossPathCasingAndPreservesSettings()
    {
        _ = new UpdateSettings(this.SettingsPath) { CheckAtStartup = false, LastCheckUtc = Now };
        var original = File.ReadAllBytes(this.SettingsPath);
        var name = SettingsMutexName();
        using var acquired = new ManualResetEventSlim();
        using var release = new ManualResetEventSlim();
        var owner = new Thread(() =>
        {
            using var mutex = new Mutex(false, name);
            mutex.WaitOne();
            acquired.Set();
            // Bound the test even if a regression makes the settings wait indefinitely.
            release.Wait(TimeSpan.FromSeconds(35));
            mutex.ReleaseMutex();
        });
        owner.Start();
        try
        {
            acquired.Wait();
            var settings = new UpdateSettings(this.SettingsPath.ToLowerInvariant());
            var timer = Stopwatch.StartNew();
            Assert.True(settings.CheckAtStartup);
            Assert.InRange(timer.Elapsed.TotalSeconds, 4.5, 15);
            timer.Restart();
            var error = Assert.Throws<UpdateException>(() => settings.CheckAtStartup = true);
            Assert.InRange(timer.Elapsed.TotalSeconds, 4.5, 15);
            Assert.Equal("Could not write the update settings.", error.Message);
            Assert.NotNull(error.InnerException);
        }
        finally
        {
            release.Set();
            owner.Join();
        }
        Assert.Equal(original, File.ReadAllBytes(this.SettingsPath));
        Assert.False(new UpdateSettings(this.SettingsPath).CheckAtStartup);
    }

    [Fact]
    public void AbandonedMutexAllowsWritingSettings()
    {
        // Keep the named mutex alive after its owner exits without releasing it.
        using var mutex = new Mutex(false, SettingsMutexName());
        var owner = new Thread(() => mutex.WaitOne());
        owner.Start();
        owner.Join();

        _ = new UpdateSettings(this.SettingsPath) { CheckAtStartup = false };
        Assert.False(new UpdateSettings(this.SettingsPath).CheckAtStartup);
    }
}
