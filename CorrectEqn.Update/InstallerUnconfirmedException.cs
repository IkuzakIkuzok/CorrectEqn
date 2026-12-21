using System;

namespace CorrectEqn.Update;

public sealed class InstallerUnconfirmedException : Exception
{
    public InstallerUnconfirmedException() : base("VSTOInstaller did not exit within 120 seconds.") { }
    public InstallerUnconfirmedException(Exception innerException) : base("Could not confirm that VSTOInstaller exited.", innerException) { }
}
