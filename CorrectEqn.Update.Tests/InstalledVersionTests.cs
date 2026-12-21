using CorrectEqn.Update;
using System;
using Xunit;

namespace CorrectEqn.Update.Tests;

public sealed class InstalledVersionTests
{
    private const string App = @"C:\Users\A B\AppData\Local\CorrectEqn\app";
    private const string Installer = @"c:\Program Files\Common Files\Microsoft Shared\VSTO\10.0\VSTOInstaller.exe";
    private const string Manifest = "file:///C:/Users/A%20B/AppData/Local/CorrectEqn/app/CorrectEqn.vsto";
    private const string Command = Installer + " /Uninstall " + Manifest;

    [Theory]
    [InlineData(Command, "1.17.102.0")]
    [InlineData(Command, "1.17.102")]
    [InlineData(Installer + " /uninstall " + Manifest, "1.17.102.0")]
    [InlineData(Installer + " /Uninstall file:///c:/users/a%20b/appdata/local/correcteqn/app/correcteqn.vsto", "1.17.102.0")]
    [InlineData(Installer + " /Uninstall\t " + Manifest + "  ", "1.17.102.0")]
    public void UninstallCommandIdentifiesInstalledRelease(string command, string version) =>
        Assert.Equal(new Version(1, 17, 102), InstalledVersion.Find([(command, version)], App));

    [Theory]
    [InlineData(Installer + " /Uninstall file:///C:/Users/A%20B/AppData/Local/CorrectEqn/app.old/CorrectEqn.vsto")]
    [InlineData(Command + "|vstolocal")]
    [InlineData(Installer + " " + Manifest)]
    [InlineData(Installer + " /Uninstall" + Manifest)]
    [InlineData(null)]
    public void UnrelatedCommandsDoNotMatch(string? command) =>
        Assert.Null(InstalledVersion.Find([(command, "1.17.102.0")], App));

    [Theory]
    [InlineData("abc")]
    [InlineData("1.17")]
    [InlineData("")]
    [InlineData(null)]
    public void UnusableDisplayVersionIsUnknown(string? version) =>
        Assert.Null(InstalledVersion.Find([(Command, version)], App));

    [Fact]
    public void OnlyOneMatchingEntryIsAllowed()
    {
        Assert.Null(InstalledVersion.Find([(Command, "1.17.102.0"), (Command, "1.17.102.0")], App));
        Assert.Null(InstalledVersion.Find([(Command, "1.17.102.0"), (Command, null)], App));
        Assert.Equal(new Version(1, 17, 102), InstalledVersion.Find([(null, null), (Command, "1.17.102.0")], App));
    }
}
