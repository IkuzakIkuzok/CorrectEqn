param([string[]]$Names = @())
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Diagnostics; using System.Runtime.InteropServices; using System.Text;
public static class Inspect {
  private delegate bool NameProc(string n, IntPtr l);
  private delegate bool WinProc(IntPtr w, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool EnumDesktops(IntPtr ws, NameProc p, IntPtr l);
  [DllImport("user32.dll")] static extern IntPtr GetProcessWindowStation();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr OpenDesktop(string n, int f, bool inherit, uint access);
  [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr d);
  [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr d, WinProc p, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w, out int pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr w);
  public static List<string> Run(string[] extra) {
    var names = new List<string>(); bool ok = EnumDesktops(GetProcessWindowStation(), (n, l) => { names.Add(n); return true; }, IntPtr.Zero); int err = Marshal.GetLastWin32Error(); if (!names.Contains("Default")) names.Add("Default"); foreach (var e in extra) if (!names.Contains(e)) names.Add(e);
    var words = new HashSet<int>(); foreach (var p in Process.GetProcessesByName("WINWORD")) words.Add(p.Id);
    var result = new List<string> { "WINWORD pids: " + string.Join(",", words) + " (EnumDesktops " + ok + " " + err + ", " + names.Count + " names)" };
    foreach (var n in names) {
      if (n != "Default" && !n.StartsWith("CorrectEqn")) continue;
      var d = OpenDesktop(n, 0, false, 0x0041); if (d == IntPtr.Zero) { result.Add(n + ": cannot open"); continue; }
      var counts = new Dictionary<int, int[]>();
      EnumDesktopWindows(d, (w, l) => { int pid; GetWindowThreadProcessId(w, out pid); if (words.Contains(pid)) { int[] c; if (!counts.TryGetValue(pid, out c)) counts[pid] = c = new int[2]; c[0]++; if (IsWindowVisible(w)) c[1]++; } return true; }, IntPtr.Zero);
      var parts = new List<string>(); foreach (var kv in counts) parts.Add("WINWORD(" + kv.Key + ") windows " + kv.Value[0] + ", visible " + kv.Value[1]);
      result.Add(n + ": " + (parts.Count == 0 ? "no Word windows" : string.Join("; ", parts)));
      CloseDesktop(d);
    }
    return result;
  }
}
'@
[Inspect]::Run($Names)
