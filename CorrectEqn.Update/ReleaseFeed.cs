using System;
using System.IO;
using System.Linq;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;
using System.Text.RegularExpressions;

namespace CorrectEqn.Update;

public static class ReleaseFeed
{
    public static readonly Uri LatestReleaseUri = new("https://api.github.com/repos/IkuzakIkuzok/CorrectEqn/releases/latest");

    // The README on GitHub: at the tag of a release, or on main when there is no release version.
    public static Uri ReadmeUri(string fileName, Version? release)
    {
        if (fileName == null) throw new ArgumentNullException(nameof(fileName));
        if (fileName.Length == 0) throw new ArgumentException("The file name is empty.", nameof(fileName));
        if (release != null && release.Build < 0) throw new ArgumentException("The release version needs three components.", nameof(release));
        var reference = release == null ? "main" : "v" + release.ToString(3);
        return new Uri($"https://github.com/IkuzakIkuzok/CorrectEqn/blob/{reference}/{fileName}");
    }

    public static Version? ParseVersion(string text)
    {
        if (text == null || !Regex.IsMatch(text, @"\A[0-9]+\.[0-9]+\.[0-9]+\z")) return null;
        return Version.TryParse(text, out var version) && version.Major <= 65535 && version.Minor <= 65535 && version.Build <= 65535
            ? version : null;
    }

    public static ReleaseInfo Parse(string json)
    {
        if (json == null) throw new ArgumentNullException(nameof(json));
        try
        {
            using var stream = new MemoryStream(Encoding.UTF8.GetBytes(json));
            var feed = (Feed?)new DataContractJsonSerializer(typeof(Feed)).ReadObject(stream);
            var version = (feed?.Tag?.StartsWith("v", StringComparison.Ordinal) == true ? ParseVersion(feed.Tag.Substring(1)) : null) ?? throw new UpdateException("The release tag is not v<major>.<minor>.<patch>.");
            var asset = feed!.Assets?.FirstOrDefault(a => a?.Name == $"CorrectEqn-{version}.zip");
            if (asset == null || !Uri.TryCreate(asset.Url, UriKind.Absolute, out var uri) || uri.Scheme != Uri.UriSchemeHttps)
                throw new UpdateException("The release has no matching HTTPS package asset.");
            var digest = asset.Digest;
            var hash = digest != null && Regex.IsMatch(digest, @"\Asha256:[0-9a-fA-F]{64}\z") ? digest.Substring(7).ToLowerInvariant() : null;
            return new ReleaseInfo(version, uri, hash);
        }
        catch (UpdateException) { throw; }
        catch (Exception ex) { throw new UpdateException("Could not parse the release response.", ex); }
    }

    [DataContract]
    private sealed class Feed
    {
        [DataMember(Name = "tag_name")] public string? Tag { get; set; }
        [DataMember(Name = "assets")] public Asset?[]? Assets { get; set; }
    }

    [DataContract]
    private sealed class Asset
    {
        [DataMember(Name = "name")] public string? Name { get; set; }
        [DataMember(Name = "browser_download_url")] public string? Url { get; set; }
        [DataMember(Name = "digest")] public string? Digest { get; set; }
    }
}
