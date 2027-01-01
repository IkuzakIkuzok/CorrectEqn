# Probe for task 20270101-inline-control-insertion: in a visible Word on the user's desktop, converts and pastes into a
# content control (which builds the equation in a hidden scratch document on the prototype) and records every visible
# top-level window of Word's process while it runs, the foreground window, the active document and the window count.
#   powershell -ExecutionPolicy Bypass -File <this> -Configuration Release
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
public static class WindowWatch
{
    delegate bool EnumProc(IntPtr hwnd, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc proc, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int count);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr hwnd, StringBuilder text, int count);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    static readonly HashSet<string> seen = new HashSet<string>();
    static volatile bool running;
    static Thread thread;
    public static string Describe(IntPtr hwnd)
    {
        var title = new StringBuilder(256); GetWindowText(hwnd, title, 256);
        var cls = new StringBuilder(256); GetClassName(hwnd, cls, 256);
        uint pid; GetWindowThreadProcessId(hwnd, out pid);
        return hwnd.ToString("X") + " pid=" + pid + " class=" + cls + " title=" + title;
    }
    public static void Start(uint pid)
    {
        lock (seen) seen.Clear();
        running = true;
        thread = new Thread(() =>
        {
            while (running)
            {
                EnumWindows((hwnd, l) =>
                {
                    uint p; GetWindowThreadProcessId(hwnd, out p);
                    if (p == pid && IsWindowVisible(hwnd)) lock (seen) seen.Add(Describe(hwnd));
                    return true;
                }, IntPtr.Zero);
                Thread.Sleep(2);
            }
        });
        thread.IsBackground = true;
        thread.Start();
    }
    public static string[] Stop()
    {
        running = false; thread.Join();
        lock (seen) { var a = new string[seen.Count]; seen.CopyTo(a); return a; }
    }
}
'@

Start-ConversionHarness -Configuration $Configuration
try {
    $word = $script:HarnessWord
    $pid0 = [uint32](Get-Process WINWORD).Id
    $word.Visible = $true
    foreach ($op in 'convert-tracked', 'paste-untracked') {
        $doc = $word.Documents.Add()
        $doc.Content.Text = 'see y $x+1$ z here'
        $r = $doc.Content; [void]$r.Find.Execute('y $x+1$ z')
        [void]$doc.ContentControls.Add(0, $r)
        $doc.Activate(); $word.Activate()
        Start-Sleep -Milliseconds 500
        "== $op"
        "before: foreground=$([WindowWatch]::Describe([WindowWatch]::GetForegroundWindow())) windows=$($word.Windows.Count) documents=$($word.Documents.Count)"
        [WindowWatch]::Start($pid0)
        Start-Sleep -Milliseconds 300
        $t = $doc.Content; [void]$t.Find.Execute('$x+1$')
        if ($op -eq 'convert-tracked') { $doc.TrackRevisions = $true; $m = Invoke-Conversion -Range $t }
        else { $m = Invoke-Paste -Range $t -Text '$y$' }
        Start-Sleep -Milliseconds 300
        $windows = [WindowWatch]::Stop()
        "messages: $m"
        "after: foreground=$([WindowWatch]::Describe([WindowWatch]::GetForegroundWindow())) windows=$($word.Windows.Count) documents=$($word.Documents.Count) active is doc=$($word.ActiveDocument.FullName -eq $doc.FullName)"
        "control: '$(Format-StoryText $doc.ContentControls.Item(1).Range.Text)'"
        "visible Word windows seen during the operation:"
        $windows | ForEach-Object { "  $_" }
        $doc.Close([ref]0)
    }
}
finally { Stop-ConversionHarness }
'done'
