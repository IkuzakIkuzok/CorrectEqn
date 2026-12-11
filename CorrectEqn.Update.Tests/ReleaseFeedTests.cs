using CorrectEqn.Update;
using System;
using Xunit;

namespace CorrectEqn.Update.Tests;

public sealed class ReleaseFeedTests
{
    private const string Url = "https://github.com/IkuzakIkuzok/CorrectEqn/releases/download/v1.7.0/CorrectEqn-1.7.0.zip";
    private static string Feed(string digest) => "{\"tag_name\":\"v1.7.0\",\"id\":42,\"assets\":[{\"name\":\"notes.txt\"},{\"name\":\"CorrectEqn-1.7.0.zip\",\"browser_download_url\":\"" + Url + "\"" + digest + "}]}";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void MatchingAssetAndDigestAreReadWithUnrelatedFields(bool notesFirst)
    {
        var hash = new string('A', 64);
        var json = Feed(",\"digest\":\"sha256:" + hash + "\"");
        if (!notesFirst) json = json.Replace("{\"name\":\"notes.txt\"},", "");
        var release = ReleaseFeed.Parse(json);
        Assert.Equal(new Version(1, 7, 0), release.Version);
        Assert.Equal(new Uri(Url), release.PackageUri);
        Assert.Equal(hash.ToLowerInvariant(), release.Sha256);
        Assert.Equal(new Uri("https://api.github.com/repos/IkuzakIkuzok/CorrectEqn/releases/latest"), ReleaseFeed.LatestReleaseUri);
    }

    [Theory]
    [InlineData("README.ja.md", "1.8.0", "https://github.com/IkuzakIkuzok/CorrectEqn/blob/v1.8.0/README.ja.md")]
    [InlineData("README.md", "1.8.0", "https://github.com/IkuzakIkuzok/CorrectEqn/blob/v1.8.0/README.md")]
    [InlineData("README.ja.md", null, "https://github.com/IkuzakIkuzok/CorrectEqn/blob/main/README.ja.md")]
    [InlineData("README.md", null, "https://github.com/IkuzakIkuzok/CorrectEqn/blob/main/README.md")]
    [InlineData("README.md", "1.10.12", "https://github.com/IkuzakIkuzok/CorrectEqn/blob/v1.10.12/README.md")]
    [InlineData("README.md", "1.8.0.0", "https://github.com/IkuzakIkuzok/CorrectEqn/blob/v1.8.0/README.md")]
    public void ReadmeUriPointsToTheReleaseTagOrMain(string fileName, string? release, string expected) =>
        Assert.Equal(expected, ReleaseFeed.ReadmeUri(fileName, release == null ? null : new Version(release)).AbsoluteUri);

    [Fact]
    public void ReadmeUriRejectsTwoComponentVersions() =>
        Assert.Throws<ArgumentException>(() => ReleaseFeed.ReadmeUri("README.md", new Version(1, 8)));

    [Fact]
    public void ReadmeUriRejectsMissingFileNames()
    {
        Assert.Throws<ArgumentNullException>(() => ReleaseFeed.ReadmeUri(null!, null));
        Assert.Throws<ArgumentException>(() => ReleaseFeed.ReadmeUri("", null));
    }

    [Theory]
    [InlineData("")]
    [InlineData(",\"digest\":\"md5:ABCD\"")]
    public void MissingOrOtherDigestIsOptional(string digest) => Assert.Null(ReleaseFeed.Parse(Feed(digest)).Sha256);

    [Theory]
    [InlineData("1.7.0")]
    [InlineData("v1.7")]
    [InlineData("v1.7.0-beta")]
    [InlineData("v70000.0.0")]
    public void InvalidTagsFail(string tag) => Assert.Throws<UpdateException>(() => ReleaseFeed.Parse(Feed("").Replace("\"v1.7.0\"", "\"" + tag + "\"")));

    [Theory]
    [InlineData("{}")]
    [InlineData("{\"tag_name\":\"v1.7.0\"}")]
    [InlineData("not JSON")]
    [InlineData("[]")]
    [InlineData("")]
    public void MissingMembersAndMalformedJsonFail(string json) => Assert.Throws<UpdateException>(() => ReleaseFeed.Parse(json));

    [Theory]
    [InlineData("CorrectEqn-1.6.0.zip")]
    [InlineData("correcteqn-1.7.0.zip")]
    public void AssetNameMustMatchExactly(string name) => Assert.Throws<UpdateException>(() => ReleaseFeed.Parse(Feed("").Replace("CorrectEqn-1.7.0.zip", name)));

    [Theory]
    [InlineData("65536.0.0")]
    [InlineData("v1.0.0")]
    [InlineData("1.0")]
    [InlineData("1.0.0.0")]
    [InlineData(" 1.0.0")]
    [InlineData("")]
    [InlineData("1.0.0\n")]
    public void InvalidVersionReturnsNull(string value) => Assert.Null(ReleaseFeed.ParseVersion(value));

    [Fact]
    public void VersionsHaveThreeBoundedPartsAndCompareNumerically()
    {
        Assert.Equal(new Version(0, 0, 0), ReleaseFeed.ParseVersion("0.0.0"));
        Assert.Equal(new Version(65535, 0, 0), ReleaseFeed.ParseVersion("65535.0.0"));
        Assert.True(ReleaseFeed.ParseVersion("1.10.0") > ReleaseFeed.ParseVersion("1.9.0"));
        Assert.Throws<ArgumentNullException>(() => ReleaseFeed.Parse(null!));
    }
}
