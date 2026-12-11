#nullable enable
using CorrectEqn.Update;
using Microsoft.Win32;
using System;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;
using Office = Microsoft.Office.Core;

namespace CorrectEqn;

internal sealed class UpdateCommand
{
    private Office.IRibbonUI? ribbon;
    private Version? available;
    private Control? dispatcher;
    internal static Version RunningVersion
    {
        get
        {
            var text = typeof(UpdateCommand).Assembly.GetCustomAttributes<AssemblyMetadataAttribute>()
                .Single(attribute => attribute.Key == "ApplicationVersion").Value;
            var version = new Version(text);
            return new Version(version.Major, version.Minor, version.Build);
        }
    }

    internal void OnRibbonLoad(Office.IRibbonUI ui) { this.ribbon = ui; }
    internal string GetLabel() => this.available == null ? UiStrings.Current.UpdateLabel : UiStrings.Current.UpdateAvailableLabel;
    internal string GetScreenTip() => this.available == null ? UiStrings.Current.UpdateScreenTip : string.Format(UiStrings.Current.UpdateAvailableScreenTip, this.available);
    internal bool GetCheckAtStartup() => UpdateSettings.Default.CheckAtStartup;

    internal void SetCheckAtStartup(bool value)
    {
        try { UpdateSettings.Default.CheckAtStartup = value; }
        catch (UpdateException ex)
        {
            DebugLog.Exception("SetCheckAtStartup", ex);
            Show(UiStrings.Current.UpdateSettingFailed + Environment.NewLine + ex.Message, MessageBoxIcon.Error);
            this.ribbon?.InvalidateControl("CheckUpdatesAtStartup");
        }
        catch (Exception exception)
        {
            DebugLog.Exception("SetCheckAtStartup", exception);
            Show(UiStrings.Current.UnexpectedError, MessageBoxIcon.Error);
        }
    }

    internal static string? Manifest()
    {
        using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Office\Word\Addins\CorrectEqn");
        return key?.GetValue("Manifest") as string;
    }

    private void SetAvailable(Version? version)
    {
        this.available = version;
        this.ribbon?.InvalidateControl("CheckUpdates");
    }

    internal void Check()
    {
        var cursor = Cursor.Current;
        try
        {
            Cursor.Current = Cursors.WaitCursor;
            var strings = UiStrings.Current;
            var deployment = Deployment.Default;
            if (!deployment.IsInstalledFrom(Manifest()))
            {
                Show(strings.UpdateNotInstalled);
                return;
            }
            var running = RunningVersion;
            ReleaseInfo release;
            try
            {
                UpdateSettings.Default.LastCheckUtc = DateTime.UtcNow;
                release = ReleaseClient.GetLatest(running);
                UpdateSettings.Default.LatestVersion = release.Version;
            }
            catch (UpdateException ex)
            {
                DebugLog.Exception("Check", ex);
                Show(strings.UpdateCheckFailed + Environment.NewLine + ex.Message, MessageBoxIcon.Error);
                return;
            }
            if (release.Version <= running)
            {
                SetAvailable(null);
                Show(string.Format(strings.UpdateUpToDate, running));
                return;
            }
            var staged = deployment.StagedVersion();
            if (staged != null && staged >= release.Version)
            {
                SetAvailable(null);
                Show(string.Format(strings.UpdateAlreadyStaged, staged));
                return;
            }
            if (MessageBox.Show(string.Format(strings.UpdateAvailable, release.Version, running), "CorrectEqn", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
            try
            {
                var bytes = ReleaseClient.Download(release, running);
                deployment.Install(bytes, release.Sha256, release.Version, VstoInstaller.InstallSilently);
            }
            catch (Exception ex) when (ex is UpdateException or IOException or UnauthorizedAccessException)
            {
                DebugLog.Exception("Check", ex);
                Show(strings.UpdateFailed + Environment.NewLine + ex.Message, MessageBoxIcon.Error);
                return;
            }
            SetAvailable(null);
            Show(string.Format(strings.UpdateStaged, release.Version));
        }
        catch (Exception exception)
        {
            DebugLog.Exception("Check", exception);
            Show(UiStrings.Current.UnexpectedError, MessageBoxIcon.Error);
        }
        finally { Cursor.Current = cursor; }
    }

    internal void StartAutomaticCheck()
    {
        try
        {
            var control = new Control();
            _ = control.Handle;
            this.dispatcher = control;
            ThreadPool.QueueUserWorkItem(_ => AutomaticCheck(control));
        }
        catch (Exception exception)
        {
            DebugLog.Exception("StartAutomaticCheck", exception);
        }
    }

    internal void Shutdown() => this.dispatcher?.Dispose();

    private void AutomaticCheck(Control control)
    {
        try
        {
            var settings = UpdateSettings.Default;
            if (!settings.CheckAtStartup || !Deployment.Default.IsInstalledFrom(Manifest())) return;
            var running = RunningVersion;
            ShowIfAvailable(settings.LatestVersion, running, control);
            var now = DateTime.UtcNow;
            if (!UpdateSchedule.IsDue(settings.LastCheckUtc, now)) return;
            settings.LastCheckUtc = now;
            var latest = ReleaseClient.GetLatest(running).Version;
            settings.LatestVersion = latest;
            ShowIfAvailable(latest, running, control);
        }
        catch (Exception exception)
        {
            DebugLog.Exception("AutomaticCheck", exception);
        }
    }

    private void ShowIfAvailable(Version? version, Version running, Control control)
    {
        if (version == null || version <= running) return;
        var staged = Deployment.Default.StagedVersion();
        if (staged != null && staged >= version) return;
        control.BeginInvoke(new Action(() =>
        {
            try { SetAvailable(version); }
            catch (Exception exception)
            {
                DebugLog.Exception("ShowIfAvailable", exception);
            }
        }));
    }

    private static void Show(string message, MessageBoxIcon icon = MessageBoxIcon.Information) =>
        MessageBox.Show(message, "CorrectEqn", MessageBoxButtons.OK, icon);
}
