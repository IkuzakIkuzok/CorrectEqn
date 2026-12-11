using System;

namespace CorrectEqn.Update;

public sealed class ReleaseInfo
{
    internal ReleaseInfo(Version version, Uri packageUri, string? sha256)
    {
        this.Version = version;
        this.PackageUri = packageUri;
        this.Sha256 = sha256;
    }

    public Version Version { get; }
    public Uri PackageUri { get; }
    public string? Sha256 { get; }
}
