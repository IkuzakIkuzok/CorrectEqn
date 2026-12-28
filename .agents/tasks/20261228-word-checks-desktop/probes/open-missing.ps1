Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class OpenMissing {
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr OpenDesktop(string n, int f, bool inherit, uint access);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateDesktop(string n, IntPtr d, IntPtr m, int f, uint a, IntPtr s);
  [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr d);
  public static string Run() {
    var missing = OpenDesktop("CorrectEqnChecks-" + Guid.NewGuid().ToString("N"), 0, false, 0x0041);
    var e1 = Marshal.GetLastWin32Error();
    var name = "CorrectEqnChecks-" + Guid.NewGuid().ToString("N");
    var d = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000u, IntPtr.Zero);
    var o = OpenDesktop(name, 0, false, 0x0041); var e2 = Marshal.GetLastWin32Error();
    CloseDesktop(o); CloseDesktop(d);
    var after = OpenDesktop(name, 0, false, 0x0041); var e3 = Marshal.GetLastWin32Error();
    return "missing: " + (missing == IntPtr.Zero ? "fail " + e1 : "opened") + "; existing: " + (o == IntPtr.Zero ? "fail " + e2 : "opened") + "; after closing every handle: " + (after == IntPtr.Zero ? "fail " + e3 : "opened");
  }
}
'@
[OpenMissing]::Run()
