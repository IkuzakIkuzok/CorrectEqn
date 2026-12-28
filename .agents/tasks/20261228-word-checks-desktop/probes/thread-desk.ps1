Add-Type -TypeDefinition @'
using System; using System.Diagnostics; using System.Runtime.InteropServices; using System.Text; using System.Collections.Generic;
public static class ThreadDesk {
  [DllImport("user32.dll", SetLastError = true)] static extern IntPtr GetThreadDesktop(uint thread);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool GetUserObjectInformation(IntPtr o, int i, StringBuilder b, int n, out int needed);
  public static List<string> Run() {
    var r = new List<string>();
    foreach (var p in Process.GetProcessesByName("WINWORD")) {
      var names = new Dictionary<string, int>(); int fail = 0, err = 0;
      foreach (ProcessThread t in p.Threads) {
        var d = GetThreadDesktop((uint)t.Id);
        if (d == IntPtr.Zero) { fail++; err = Marshal.GetLastWin32Error(); continue; }
        var b = new StringBuilder(256); int n; GetUserObjectInformation(d, 2, b, 512, out n);
        var k = b.ToString(); int c; names.TryGetValue(k, out c); names[k] = c + 1;
      }
      var parts = new List<string>(); foreach (var kv in names) parts.Add(kv.Key + " x" + kv.Value);
      r.Add("WINWORD(" + p.Id + "): " + string.Join(", ", parts) + "; no desktop " + fail + " (error " + err + ")");
    }
    return r;
  }
}
'@
[ThreadDesk]::Run()
