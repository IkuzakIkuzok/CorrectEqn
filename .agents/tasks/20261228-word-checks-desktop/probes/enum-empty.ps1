Add-Type -TypeDefinition @'
using System; using System.Diagnostics; using System.Runtime.InteropServices;
public static class EnumEmpty2 {
  delegate bool Cb(IntPtr w, IntPtr p);
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct SI { public int cb; public string r, desk, title; public int x, y, w, h, xc, yc, fill, flags; public short show, rs; public IntPtr rb, i, o, e; }
  [StructLayout(LayoutKind.Sequential)] struct PI { public IntPtr p, t; public int pid, tid; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateDesktop(string n, IntPtr d, IntPtr m, int f, int a, IntPtr s);
  [DllImport("user32.dll", SetLastError = true)] static extern bool EnumDesktopWindows(IntPtr d, Cb cb, IntPtr p);
  [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr d);
  [DllImport("kernel32.dll")] static extern void SetLastError(int e);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateProcess(string a, string c, IntPtr pa, IntPtr ta, bool inh, int f, IntPtr env, string dir, ref SI si, out PI pi);
  [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
  static string Enum(IntPtr d) {
    int n = 0; SetLastError(0);
    bool ok = EnumDesktopWindows(d, (w, p) => { n++; return true; }, IntPtr.Zero);
    return "result " + ok + ", windows " + n + ", error " + Marshal.GetLastWin32Error();
  }
  public static string Run() {
    var name = "CorrectEqnChecks-" + Guid.NewGuid().ToString("N");
    var d = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero);
    var r = "new: " + Enum(d);
    var si = new SI { cb = Marshal.SizeOf(typeof(SI)), desk = @"WinSta0\" + name };
    PI pi;
    var exe = Environment.SystemDirectory + @"\WindowsPowerShell\v1.0\powershell.exe";
    CreateProcess(exe, "\"" + exe + "\" -NoProfile -Command \"Add-Type -AssemblyName System.Windows.Forms; $f = New-Object Windows.Forms.Form; $null = $f.Handle; Start-Sleep 3\"", IntPtr.Zero, IntPtr.Zero, false, 0x08000000, IntPtr.Zero, null, ref si, out pi);
    System.Threading.Thread.Sleep(2500);
    r += "; with a hidden form: " + Enum(d);
    WaitForSingleObject(pi.p, 20000);
    r += "; after it exited: " + Enum(d);
    CloseDesktop(d);
    return r;
  }
}
'@
[EnumEmpty2]::Run()
