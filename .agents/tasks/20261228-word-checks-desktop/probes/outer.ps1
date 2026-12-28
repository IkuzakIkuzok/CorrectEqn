param([string]$Inner, [string]$Out, [switch]$OwnDesktop)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System; using System.Diagnostics; using System.Runtime.InteropServices; using System.Text; using System.Collections.Generic;
public static class Launch {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct SI { public int cb; public string r; public string desk; public string title; public int x, y, w, h, cx, cy, fill, flags; public short show, r2; public IntPtr r3, i, o, e; }
  [StructLayout(LayoutKind.Sequential)] struct PI { public IntPtr p, t; public int pid, tid; }
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateProcess(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, int flags, IntPtr env, string dir, ref SI si, out PI pi);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateDesktop(string n, IntPtr d, IntPtr m, int f, uint a, IntPtr s);
  [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr d);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w, out int pid);
  private delegate bool EnumProc(IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
  public static List<string> Run(string cmd, bool own) {
    var log = new List<string>(); IntPtr desk = IntPtr.Zero; string name = null;
    if (own) { name = "CorrectEqnProbe-" + Guid.NewGuid().ToString("N"); desk = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000u, IntPtr.Zero); if (desk == IntPtr.Zero) throw new Exception("CreateDesktop " + Marshal.GetLastWin32Error()); }
    var si = new SI(); si.cb = Marshal.SizeOf(typeof(SI)); si.desk = own ? @"WinSta0\" + name : null;
    PI pi; if (!CreateProcess(null, new StringBuilder(cmd), IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, null, ref si, out pi)) throw new Exception("CreateProcess " + Marshal.GetLastWin32Error());
    var child = Process.GetProcessById(pi.pid); log.Add("child " + pi.pid + (own ? " on " + name : " on default"));
    var before = new HashSet<int>(); foreach (var p in Process.GetProcessesByName("WINWORD")) before.Add(p.Id);
    IntPtr last = (IntPtr)(-1); int maxWordWindows = 0;
    while (!child.WaitForExit(5)) {
      var f = GetForegroundWindow();
      if (f != last) { int pid; GetWindowThreadProcessId(f, out pid); string n = "?"; try { n = Process.GetProcessById(pid).ProcessName; } catch {} bool check = pid == pi.pid || (n == "WINWORD" && !before.Contains(pid)); log.Add(DateTime.Now.ToString("HH:mm:ss.fff") + " foreground " + (check ? "check " + n + "(" + pid + ")" : "other")); last = f; }
      int c = 0; var words = new HashSet<int>(); foreach (var p in Process.GetProcessesByName("WINWORD")) if (!before.Contains(p.Id)) words.Add(p.Id);
      EnumWindows((w, l) => { int p; GetWindowThreadProcessId(w, out p); if (words.Contains(p)) c++; return true; }, IntPtr.Zero);
      if (c > maxWordWindows) maxWordWindows = c;
    }
    log.Add("done, max Word windows on the default desktop " + maxWordWindows);
    if (desk != IntPtr.Zero) CloseDesktop(desk);
    return log;
  }
}
'@
$cmd = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + $Inner + '" -Out "' + $Out + '"'
[Launch]::Run($cmd, [bool]$OwnDesktop) | ForEach-Object { $_ }
