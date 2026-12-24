<#
.SYNOPSIS
Runs the add-in's real conversion code against documents in a separate, hidden Word, without the ribbon.

.DESCRIPTION
Dot-source this file, then call Start-ConversionHarness, Invoke-Conversion and Stop-ConversionHarness.
Build with -p:EnableTestAutomation=true. The harness loads the add-in in PowerShell for reflection and
checks that Word loaded the same build. Conversions and pastes run inside Word through the automation entry.
A watcher reads and answers message boxes in both processes (OK, or No unless AnswerYesNext was called).
Word must not be running: the harness starts its own instance and quits it.

.EXAMPLE
. tools/harness/ConversionHarness.ps1
Start-ConversionHarness -Configuration Debug
$doc = $script:HarnessWord.Documents.Add(); $doc.Content.Text = 'see $x^2$ here'
Invoke-Conversion $doc.Range(4, 9)
Stop-ConversionHarness
#>

$ErrorActionPreference = 'Stop'

if (-not ('CorrectEqnHarness.DialogWatcher' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace CorrectEqnHarness
{
    // Reads and answers message boxes in PowerShell and Word.
    public static class DialogWatcher
    {
        private delegate bool EnumWindowsProc(IntPtr hwnd, IntPtr lParam);
        [DllImport("user32.dll")] private static extern bool EnumWindows(EnumWindowsProc proc, IntPtr lParam);
        [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetClassName(IntPtr hwnd, StringBuilder text, int max);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int max);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern uint GetDlgItemText(IntPtr hwnd, int id, StringBuilder text, int max);
        [DllImport("user32.dll")] private static extern IntPtr GetDlgItem(IntPtr hwnd, int id);
        [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr hwnd);
        [DllImport("user32.dll")] private static extern IntPtr SendMessage(IntPtr hwnd, uint msg, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr wParam, IntPtr lParam);

        private static readonly List<string> messages = new List<string>();
        private static readonly List<string> defaults = new List<string>();
        private static readonly Dictionary<IntPtr, bool> answers = new Dictionary<IntPtr, bool>();
        private static int yesNext;
        private static Thread thread;
        private static volatile bool running;
        private static long sweeps;

        public static void Start(uint wordPid)
        {
            if (running) return;
            running = true;
            thread = new Thread(() => Loop(wordPid)) { IsBackground = true };
            thread.Start();
        }

        public static void Stop() { running = false; }

        public static void AnswerYesNext() { Interlocked.Exchange(ref yesNext, 1); }

        public static string[] TakeDefaults()
        {
            lock (messages) { var result = defaults.ToArray(); defaults.Clear(); return result; }
        }

        private static string DefaultButton(IntPtr hwnd)
        {
            // DM_GETDEFID returns the button id in the low word and DC_HASDEFID in the high word.
            var result = SendMessage(hwnd, 0x0400, IntPtr.Zero, IntPtr.Zero).ToInt64();
            if ((result >> 16) != 0x534B) return "Unknown";
            switch (result & 0xFFFF)
            {
                case 6: return "Yes";
                case 7: return "No";
                default: return "Unknown";
            }
        }

        public static bool WaitForSweep(int timeoutMilliseconds)
        {
            // The first pass to finish may already be in progress.
            var start = Interlocked.Read(ref sweeps);
            var timer = System.Diagnostics.Stopwatch.StartNew();
            while (timer.ElapsedMilliseconds < timeoutMilliseconds)
            {
                if (Interlocked.Read(ref sweeps) - start >= 2) return true;
                Thread.Sleep(5);
            }
            return false;
        }

        public static string[] Take()
        {
            lock (messages) { var result = messages.ToArray(); messages.Clear(); return result; }
        }

        private static void Loop(uint wordPid)
        {
            var self = (uint)System.Diagnostics.Process.GetCurrentProcess().Id;
            while (running)
            {
                EnumWindows((hwnd, _) =>
                {
                    uint pid;
                    GetWindowThreadProcessId(hwnd, out pid);
                    if ((pid != self && pid != wordPid) || !IsWindowVisible(hwnd)) return true;
                    var name = new StringBuilder(64);
                    GetClassName(hwnd, name, 64);
                    if (name.ToString() != "#32770") return true;
                    var title = new StringBuilder(256);
                    GetWindowText(hwnd, title, 256);
                    var text = new StringBuilder(4096);
                    GetDlgItemText(hwnd, 0xFFFF, text, 4096);
                    if (text.Length == 0) return true; // not filled in yet
                    var no = GetDlgItem(hwnd, 7); // IDNO: the box asks a question
                    bool yes;
                    if (!answers.TryGetValue(hwnd, out yes))
                    {
                        yes = no != IntPtr.Zero && Interlocked.Exchange(ref yesNext, 0) != 0;
                        answers.Add(hwnd, yes);
                        var answer = no == IntPtr.Zero ? "" : yes ? " [answered Yes]" : " [answered No]";
                        var button = no == IntPtr.Zero ? null : DefaultButton(hwnd);
                        lock (messages)
                        {
                            if (button != null) defaults.Add(button);
                            messages.Add(title + ": " + text.ToString().Replace("\r", "").Replace("\n", " / ") + answer);
                        }
                    }
                    // Repeat the same BM_CLICK if the dialog is still open on the next sweep.
                    if (no != IntPtr.Zero) PostMessage(yes ? GetDlgItem(hwnd, 6) : no, 0x00F5, IntPtr.Zero, IntPtr.Zero);
                    else PostMessage(hwnd, 0x0010, IntPtr.Zero, IntPtr.Zero);
                    return true;
                }, IntPtr.Zero);
                Interlocked.Increment(ref sweeps);
                Thread.Sleep(20);
            }
        }
    }
}
'@
}

function Start-ConversionHarness {
    param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
    if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Close Word first: the harness starts its own Word.' }
    $bin = Join-Path $PSScriptRoot "..\..\CorrectEqn\bin\$Configuration"
    Add-Type -AssemblyName 'Microsoft.Office.Interop.Word'
    [void][Reflection.Assembly]::LoadFrom((Join-Path $bin 'CorrectEqn.Core.dll'))
    $addinPath = [IO.Path]::GetFullPath((Join-Path $bin 'CorrectEqn.dll'))
    $addin = [Reflection.Assembly]::LoadFrom($addinPath)
    $script:HarnessConvert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('Convert', [Reflection.BindingFlags]'NonPublic,Static')
    $script:HarnessWord = New-Object -ComObject Word.Application
    try {
        $wordProcesses = @(Get-Process WINWORD -ErrorAction SilentlyContinue)
        if ($wordProcesses.Count -ne 1) { throw "Expected one WINWORD process, found $($wordProcesses.Count)." }
        $script:HarnessAutomation = $script:HarnessWord.COMAddIns.Item('CorrectEqn').Object
        if ($null -eq $script:HarnessAutomation) {
            throw 'The registered add-in has no test automation. Build with -p:EnableTestAutomation=true, then run again.'
        }
        $wordPath = [IO.Path]::GetFullPath($script:HarnessAutomation.AssemblyPath)
        if ($wordPath -ine $addinPath) {
            throw "Word loaded $wordPath, not $addinPath. Build the $Configuration configuration with -p:EnableTestAutomation=true, then run again."
        }
        $wordMvid = $script:HarnessAutomation.ModuleVersionId
        $fileMvid = $addin.ManifestModule.ModuleVersionId.ToString('D')
        if ($wordMvid -ne $fileMvid) {
            throw "Word loaded a different build of $addinPath (MVID $wordMvid instead of $fileMvid). Close Word and run again."
        }
        $script:HarnessAutomation.UseLanguage('en')
        $wordInterop = [Microsoft.Office.Interop.Word.Document].Assembly.Location
        $script:HarnessSnapshotsPath = Join-Path $env:TEMP ('CorrectEqnHarness-' + [guid]::NewGuid().ToString('N') + '.dll')
        Add-Type -Path (Join-Path $PSScriptRoot 'HarnessSnapshots.cs') -ReferencedAssemblies $wordInterop -OutputAssembly $script:HarnessSnapshotsPath
        [CorrectEqnHarness.DialogWatcher]::Start($wordProcesses[0].Id)
    }
    catch {
        Stop-ConversionHarness
        throw
    }
}

function Invoke-InWord([string]$Method, [object[]]$Arguments) {
    return $script:HarnessAutomation.Run($script:HarnessSnapshotsPath, 'CorrectEqnHarness.Snapshots', $Method, $Arguments)
}

# Selects the range in its own story and runs the add-in's conversion; returns the messages it showed.
function Invoke-Conversion {
    param([Parameter(Mandatory = $true)]$Range)
    $Range.Select()
    $stray = @([CorrectEqnHarness.DialogWatcher]::Take() | ForEach-Object { "STRAY: $_" })
    try { $script:HarnessAutomation.Convert() }
    catch { return $stray + ("THROWN: " + $_.Exception.InnerException.Message) }
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) {
        throw 'The dialog watcher did not complete a sweep.'
    }
    return $stray + [CorrectEqnHarness.DialogWatcher]::Take()
}

function Invoke-Paste {
    param([Parameter(Mandatory = $true)]$Range, [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)
    $Range.Select()
    $stray = @([CorrectEqnHarness.DialogWatcher]::Take() | ForEach-Object { "STRAY: $_" })
    $script:HarnessPasteResult = $null
    try { $script:HarnessPasteResult = $script:HarnessAutomation.Paste($Text) }
    catch { return $stray + ("THROWN: " + $_.Exception.InnerException.Message) }
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) {
        throw 'The dialog watcher did not complete a sweep.'
    }
    return $stray + [CorrectEqnHarness.DialogWatcher]::Take()
}

# Word remembers the view at close for later sessions, so leave Read Mode first.
function Close-HarnessDocument($document) {
    try {
        # Explicit getters let read errors propagate. PowerShell can return $null for a failed property read.
        $window = $document.PSObject.Properties['ActiveWindow'].get_Value()
        $view = $window.PSObject.Properties['View'].get_Value()
        if ($view.PSObject.Properties['ReadingLayout'].get_Value()) { $view.ReadingLayout = $false }
    }
    finally { $document.Close([ref]0) }
}

function Stop-ConversionHarness {
    [CorrectEqnHarness.DialogWatcher]::Stop()
    if ($null -ne $script:HarnessAutomation) {
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($script:HarnessAutomation)
        $script:HarnessAutomation = $null
    }
    if ($script:HarnessWord) {
        foreach ($document in @($script:HarnessWord.Documents)) { Close-HarnessDocument $document }
        $script:HarnessWord.Quit([ref]0)
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($script:HarnessWord)
        $script:HarnessWord = $null
    }
    if ($script:HarnessSnapshotsPath) {
        Remove-Item -LiteralPath $script:HarnessSnapshotsPath -ErrorAction SilentlyContinue
        $script:HarnessSnapshotsPath = $null
    }
}

# Story text on one line, as in the debug log: paragraph mark, line break, end-of-cell mark and tab as symbols.
# The symbols are written as code points: Windows PowerShell 5.1 reads a script without a BOM as ANSI.
function Format-StoryText([string]$text) {
    if ($null -eq $text) { return '<null>' }
    return ($text -replace "`r", [string][char]0x00B6 -replace "`v", [string][char]0x21B5 -replace "`a", [string][char]0x00A4 -replace "`t", [string][char]0x2192)
}
