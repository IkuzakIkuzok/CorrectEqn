param([Parameter(Mandatory = $true)][string]$Script, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments = @())
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System; using System.IO; using System.Collections.Generic; using System.Diagnostics; using System.Runtime.InteropServices; using System.Text; using System.Threading; using Microsoft.Win32.SafeHandles;
public static class OwnDesktop {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct SI { public int cb; public string r; public string desk; public string title; public int x, y, w, h, cx, cy, fill, flags; public short show, r2; public IntPtr r3, i, o, e; }
  [StructLayout(LayoutKind.Sequential)] struct PI { public IntPtr p, t; public int pid, tid; }
  [StructLayout(LayoutKind.Sequential)] struct SA { public int n; public IntPtr d; public bool inherit; }
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateProcess(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, int flags, IntPtr env, string dir, ref SI si, out PI pi);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool CreatePipe(out SafeFileHandle r, out SafeFileHandle w, ref SA sa, int size);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetHandleInformation(SafeFileHandle h, int mask, int flags);
  [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
  [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out int code);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateDesktop(string n, IntPtr d, IntPtr m, int f, uint a, IntPtr s);
  [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr d);
  private delegate bool EnumProc(IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr d, EnumProc p, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w, out int pid);
  static HashSet<int> Owners(IntPtr desk) { var s = new HashSet<int>(); EnumDesktopWindows(desk, (w, l) => { int p; GetWindowThreadProcessId(w, out p); s.Add(p); return true; }, IntPtr.Zero); return s; }
  public static int Run(string cmd) {
    var name = "CorrectEqnChecks-" + Guid.NewGuid().ToString("N");
    var desk = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000u, IntPtr.Zero);
    if (desk == IntPtr.Zero) throw new Exception("CreateDesktop " + Marshal.GetLastWin32Error());
    var sa = new SA { n = Marshal.SizeOf(typeof(SA)), inherit = true };
    SafeFileHandle r, w; if (!CreatePipe(out r, out w, ref sa, 0)) throw new Exception("CreatePipe");
    SetHandleInformation(r, 1, 0);
    var si = new SI { cb = Marshal.SizeOf(typeof(SI)), desk = @"WinSta0\" + name, flags = 0x100 };
    si.o = w.DangerousGetHandle(); si.e = w.DangerousGetHandle();
    PI pi; if (!CreateProcess(null, new StringBuilder(cmd), IntPtr.Zero, IntPtr.Zero, true, 0x08000000, IntPtr.Zero, null, ref si, out pi)) throw new Exception("CreateProcess " + Marshal.GetLastWin32Error());
    w.Dispose(); Console.WriteLine("[desktop] child " + pi.pid + " on " + name);
    using (var reader = new StreamReader(new FileStream(r, FileAccess.Read), Encoding.Default)) { string line; while ((line = reader.ReadLine()) != null) Console.WriteLine(line); }
    WaitForSingleObject(pi.p, 0xFFFFFFFF); int code; GetExitCodeProcess(pi.p, out code); CloseHandle(pi.p); CloseHandle(pi.t);
    var left = Owners(desk); Console.WriteLine("[desktop] processes with windows left: " + left.Count);
    CloseDesktop(desk); return code;
  }
}
'@
$cmd = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + $Script + '"'
foreach ($a in $Arguments) { $cmd += ' "' + $a + '"' }
exit ([OwnDesktop]::Run($cmd))
