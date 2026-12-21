<#
.SYNOPSIS
Logs where Word's keyboard focus is while a CorrectEqn window opens and closes, in the Word the user is running.
Optionally applies one way of returning the focus to the document right after the window closes.

.DESCRIPTION
Waits up to -Seconds for a Word window, then reads the focus of Word's UI thread with GetGUIThreadInfo, so the terminal that runs the script can stay in the
background. Prints one line each time the foreground window or the focused window changes: time, the class names of
both (with the focused window's parent chain), and the event.

A CorrectEqn window is recognized as a foreground WinForms window of Word's process. When it closes (the foreground
returns to Word), the -Candidate is applied once through Word's object model, from this process:
  None                 nothing (observe only)
  WindowActivate       Application.ActiveWindow.Activate()
  ApplicationActivate  Application.Activate()
  WindowSetFocus       Application.ActiveWindow.SetFocus()
The object-model calls run later than code in the add-in would (after the poll interval), so a candidate that works
here still has to be checked in the add-in.

The script only reads window state and, for a candidate, makes that one call. It does not change the document or
any Word setting.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/probes/Watch-WordFocus.ps1 -Seconds 30
powershell -ExecutionPolicy Bypass -File tools/probes/Watch-WordFocus.ps1 -Seconds 30 -Candidate WindowActivate
#>
param(
    [int]$Seconds = 30,
    [ValidateSet('None', 'WindowActivate', 'ApplicationActivate', 'WindowSetFocus')][string]$Candidate = 'None'
)

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class FocusProbe
{
    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    private struct GuiThreadInfo
    {
        public int Size, Flags;
        public IntPtr Active, Focus, Capture, MenuOwner, MoveSize, Caret;
        public Rect CaretRect;
    }

    [DllImport("user32.dll")] private static extern bool GetGUIThreadInfo(uint thread, ref GuiThreadInfo info);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    [DllImport("user32.dll")] private static extern IntPtr GetParent(IntPtr window);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr window, StringBuilder name, int size);

    public static IntPtr FocusOf(uint thread)
    {
        var info = new GuiThreadInfo { Size = Marshal.SizeOf(typeof(GuiThreadInfo)) };
        return GetGUIThreadInfo(thread, ref info) ? info.Focus : IntPtr.Zero;
    }

    public static string ClassOf(IntPtr window)
    {
        if (window == IntPtr.Zero) return "(none)";
        var name = new StringBuilder(256);
        GetClassName(window, name, name.Capacity);
        return name.ToString();
    }

    public static string Chain(IntPtr window)
    {
        if (window == IntPtr.Zero) return "(none)";
        var text = new StringBuilder();
        for (var current = window; current != IntPtr.Zero; current = GetParent(current))
        {
            if (text.Length > 0) text.Append(" < ");
            text.Append(ClassOf(current));
        }
        return text.ToString();
    }
}
'@

$deadline = (Get-Date).AddSeconds($Seconds)
$word = $null
$wordWindow = [IntPtr]::Zero
while ($wordWindow -eq [IntPtr]::Zero) {
    try {
        $word = [Runtime.InteropServices.Marshal]::GetActiveObject('Word.Application')
        if ($word.Windows.Count -gt 0) { $wordWindow = [IntPtr]$word.ActiveWindow.Hwnd }
    } catch { }
    if ($wordWindow -eq [IntPtr]::Zero) {
        if ((Get-Date) -ge $deadline) { "{0:HH:mm:ss.fff} end: no Word window" -f (Get-Date); return }
        Start-Sleep -Seconds 1
    }
}
$wordProcess = [uint32]0
$thread = [FocusProbe]::GetWindowThreadProcessId($wordWindow, [ref]$wordProcess)
"{0:HH:mm:ss.fff} start: Word window {1} ({2}), process {3}, thread {4}, candidate {5}, {6} s" -f (Get-Date), $wordWindow, [FocusProbe]::ClassOf($wordWindow), $wordProcess, $thread, $Candidate, $Seconds

$last = ''
$dialogOpen = $false
while ((Get-Date) -lt $deadline) {
    $foreground = [FocusProbe]::GetForegroundWindow()
    $foregroundProcess = [uint32]0
    [void][FocusProbe]::GetWindowThreadProcessId($foreground, [ref]$foregroundProcess)
    $foregroundClass = [FocusProbe]::ClassOf($foreground)
    $isDialog = $foregroundProcess -eq $wordProcess -and $foregroundClass -like 'WindowsForms10.Window*'
    $focus = [FocusProbe]::FocusOf($thread)
    $state = "foreground $foregroundClass | focus $([FocusProbe]::Chain($focus))"
    if ($state -ne $last) {
        "{0:HH:mm:ss.fff} {1}" -f (Get-Date), $state
        $last = $state
    }
    if ($isDialog -and -not $dialogOpen) {
        "{0:HH:mm:ss.fff} event: CorrectEqn window opened" -f (Get-Date)
        $dialogOpen = $true
    } elseif ($dialogOpen -and -not $isDialog -and $foregroundProcess -eq $wordProcess) {
        $dialogOpen = $false
        "{0:HH:mm:ss.fff} event: CorrectEqn window closed" -f (Get-Date)
        if ($Candidate -ne 'None') {
            try {
                switch ($Candidate) {
                    'WindowActivate' { $word.ActiveWindow.Activate() }
                    'ApplicationActivate' { $word.Activate() }
                    'WindowSetFocus' { $word.ActiveWindow.SetFocus() }
                }
                "{0:HH:mm:ss.fff} event: applied {1}" -f (Get-Date), $Candidate
            } catch {
                "{0:HH:mm:ss.fff} event: {1} failed: {2}" -f (Get-Date), $Candidate, $_.Exception.Message
            }
        }
    }
    Start-Sleep -Milliseconds 100
}
"{0:HH:mm:ss.fff} end" -f (Get-Date)
