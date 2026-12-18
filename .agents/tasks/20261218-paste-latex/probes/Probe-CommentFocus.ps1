<#
.SYNOPSIS
Read-only probe for spec 20261218-paste-latex Q2: what the add-in can see while a modern comment card is edited.

.DESCRIPTION
Attaches to the running Word (it never starts, quits or edits Word, and never touches the clipboard). After a
countdown it samples, once a second, Word's Selection (story type, start, end, the first 40 characters of its text)
and the keyboard focus of Word's UI thread (GetGUIThreadInfo: focus, active and caret windows, with the class names
of each window and its parents), plus the foreground window, the active document's comments (scope, body, Done, ancestor) and, when the selection is in the main text, 10 characters on each side of it. Lines go to the console and are appended to the log.
Run it once per situation, with -Label naming the situation, and switch to Word during the countdown.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File Probe-CommentFocus.ps1 -Label document
powershell -ExecutionPolicy Bypass -File Probe-CommentFocus.ps1 -Label comment-caret
#>
param(
    [Parameter(Mandatory = $true)][string]$Label,
    [int]$Delay = 10,
    [int]$Samples = 5,
    [string]$Log = (Join-Path $env:TEMP 'probe-comment-focus.log')
)
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class FocusProbe
{
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    public struct GUITHREADINFO
    {
        public int cbSize, flags;
        public IntPtr hwndActive, hwndFocus, hwndCapture, hwndMenuOwner, hwndMoveSize, hwndCaret;
        public RECT rcCaret;
    }

    [DllImport("user32.dll")] public static extern bool GetGUIThreadInfo(uint thread, ref GUITHREADINFO info);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern IntPtr GetParent(IntPtr hwnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hwnd, StringBuilder text, int max);

    public static string ClassName(IntPtr hwnd)
    {
        if (hwnd == IntPtr.Zero) return "-";
        var text = new StringBuilder(256);
        GetClassName(hwnd, text, 256);
        return text.ToString();
    }

    // The window's class, then its parents' classes up to the top-level window.
    public static string Chain(IntPtr hwnd)
    {
        if (hwnd == IntPtr.Zero) return "-";
        var result = new StringBuilder();
        for (var current = hwnd; current != IntPtr.Zero; current = GetParent(current))
        {
            if (result.Length != 0) result.Append(" < ");
            result.Append(ClassName(current));
        }
        return result.ToString();
    }
}
'@

function Write-Line([string]$line) {
    $text = "$(Get-Date -Format 'HH:mm:ss.fff') [$Label] $line"
    Add-Content -Path $Log -Value $text -Encoding UTF8
    Write-Output $text
}

function Format-Short([string]$value) {
    if ($null -eq $value) { return '<null>' }
    if ($value.Length -gt 40) { $value = $value.Substring(0, 40) + '...' }
    return ($value -replace "`r", '<CR>' -replace "`a", '<CELL>')
}

$word = $null
try {
    $word = [Runtime.InteropServices.Marshal]::GetActiveObject('Word.Application')
} catch {
    Write-Output 'Word is not running: start Word and open the document first.'
    exit 1
}

for ($i = $Delay; $i -gt 0; $i--) { Write-Host "Switch to Word now... $i"; Start-Sleep -Seconds 1 }

$words = @(Get-Process WINWORD -ErrorAction SilentlyContinue)
for ($n = 1; $n -le $Samples; $n++) {
    try {
        $foreground = [FocusProbe]::GetForegroundWindow()
        $fgPid = [uint32]0
        $fgThread = [FocusProbe]::GetWindowThreadProcessId($foreground, [ref]$fgPid)
        # Word's UI thread: the foreground window's thread when Word is in front, else Word's main window's thread.
        $thread = $fgThread
        if (-not ($words | Where-Object { $_.Id -eq $fgPid })) {
            $main = ($words | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1).MainWindowHandle
            $mainPid = [uint32]0
            $thread = [FocusProbe]::GetWindowThreadProcessId($main, [ref]$mainPid)
        }
        $info = New-Object FocusProbe+GUITHREADINFO
        $info.cbSize = [Runtime.InteropServices.Marshal]::SizeOf($info)
        [void][FocusProbe]::GetGUIThreadInfo($thread, [ref]$info)

        $selection = $word.Selection
        $text = [string]$selection.Text
        if ($text.Length -gt 40) { $text = $text.Substring(0, 40) + '...' }
        $text = $text -replace "`r", '<CR>' -replace "`a", '<CELL>'
        Write-Line ("sample $n | selection story=$($selection.StoryType) $($selection.Start)-$($selection.End) " +
            "type=$($selection.Type) text='$text' | window='$($word.ActiveWindow.Caption)' pane=$($word.ActiveWindow.ActivePane.Index)")
        Write-Line ("sample $n | foreground pid=$fgPid class=$([FocusProbe]::ClassName($foreground)) | flags=0x$('{0:X}' -f $info.flags)")
        Write-Line "sample $n | focus  $([FocusProbe]::Chain($info.hwndFocus))"
        Write-Line "sample $n | active $([FocusProbe]::Chain($info.hwndActive))"
        Write-Line "sample $n | caret  $([FocusProbe]::Chain($info.hwndCaret))"

        # The comments of the active document, and the main text around the selection.
        $doc = $word.ActiveDocument
        $comments = $doc.Comments
        Write-Line "sample $n | comments count=$($comments.Count)"
        for ($c = 1; $c -le $comments.Count; $c++) {
            $comment = $comments.Item($c)
            $scope = $comment.Scope
            $body = $comment.Range
            $parent = '-'
            try { if ($null -ne $comment.Ancestor) { $parent = $comment.Ancestor.Index } } catch { $parent = '?' }
            Write-Line ("sample $n | comment $c scope=$($scope.Start)-$($scope.End) '$(Format-Short $scope.Text)' " +
                "body=$($body.Start)-$($body.End) '$(Format-Short $body.Text)' done=$($comment.Done) ancestor=$parent")
        }
        if ($selection.StoryType -eq 1) {
            $main = $doc.Content
            $start = [Math]::Max(0, $selection.Start - 10)
            $end = [Math]::Min($main.End, $selection.End + 10)
            $before = $doc.Range($start, $selection.Start).Text
            $after = $doc.Range($selection.End, $end).Text
            Write-Line "sample $n | main text '$(Format-Short $before)|$(Format-Short $after)' (main length $($main.End))"
        }
    } catch {
        Write-Line "sample $n | ERROR $($_.Exception.Message)"
    }
    Start-Sleep -Seconds 1
}
[void][Runtime.InteropServices.Marshal]::ReleaseComObject($word)
Write-Output "Done. Log: $Log"
