param([string]$Out)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Text;
public static class DeskInfo {
  private delegate bool EnumProc(IntPtr w, IntPtr l);
  [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr w, out int pid);
  [DllImport("user32.dll")] private static extern IntPtr GetThreadDesktop(uint thread);
  [DllImport("kernel32.dll")] private static extern uint GetCurrentThreadId();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern bool GetUserObjectInformation(IntPtr o, int i, StringBuilder b, int n, out int needed);
  public static string MyDesktop() { var b = new StringBuilder(256); int n; GetUserObjectInformation(GetThreadDesktop(GetCurrentThreadId()), 2, b, 512, out n); return b.ToString(); }
  public static int Count(int pid) { int c = 0; EnumWindows((w, l) => { int p; GetWindowThreadProcessId(w, out p); if (p == pid) c++; return true; }, IntPtr.Zero); return c; }
}
'@
function Note($t) { Add-Content -LiteralPath $Out -Value ((Get-Date).ToString('HH:mm:ss.fff') + ' ' + $t) }
Note ("inner desktop " + [DeskInfo]::MyDesktop() + " pid " + $PID)
$word = New-Object -ComObject Word.Application
$wpid = (Get-Process WINWORD | Select-Object -First 1).Id
Note "word pid $wpid, windows on my desktop $([DeskInfo]::Count($wpid))"
$doc = $word.Documents.Add(); $doc.Content.Text = 'ab cd'; Note 'doc added'
$other = $word.Documents.Add(); $other.Content.Text = 'ef'; Note 'other added'
$doc.Activate(); Note 'doc activated'
$other.Activate(); Note 'other activated'
$doc.Activate(); Note 'doc activated'
$doc.Range(1,1).Select(); Note "selection doc: $($word.Selection.Document.Name -eq $doc.Name)"
$other.Close([ref]0); Note 'other closed'
$third = $word.Documents.Add(); Note 'third added'
$third.Close([ref]0); Note 'third closed'
$view = $doc.ActiveWindow.View; $view.ReadingLayout = $true; Note 'reading on'
$view = $doc.ActiveWindow.View; $view.ReadingLayout = $false; Note 'reading off'
Note "windows on my desktop $([DeskInfo]::Count($wpid))"
$doc.Close([ref]0); $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word)
Note 'quit'
