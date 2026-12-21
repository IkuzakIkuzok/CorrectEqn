Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Text; using System.Windows.Forms;
public class Rich50 : RichTextBox {
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode)] static extern IntPtr LoadLibrary(string n);
  protected override CreateParams CreateParams { get { var cp = base.CreateParams; if (LoadLibrary("msftedit.dll") != IntPtr.Zero) cp.ClassName = "RICHEDIT50W"; return cp; } }
}
public static class Rich {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, out IntPtr l);
  [ComImport, Guid("8CC497C0-A1DF-11CE-8098-00AA0047BE5D"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
  public interface ITextDocument { string Name {get;} object Selection {get;} int StoryCount {get;} object StoryRanges {get;} int Saved {get; set;} float DefaultTabStop {get; set;}
    void New(); void Open(ref object v, int f, int cp); void Save(ref object v, int f, int cp); int Freeze(); int Unfreeze(); void BeginEditCollection(); void EndEditCollection();
    int Undo(int count); int Redo(int count); }
  public static string ClassOf(IntPtr h) { var s = new StringBuilder(256); GetClassName(h, s, 256); return s.ToString(); }
  public static ITextDocument Doc(IntPtr h) { IntPtr p; SendMessage(h, 0x400 + 60, IntPtr.Zero, out p); var o = Marshal.GetObjectForIUnknown(p); Marshal.Release(p); return (ITextDocument)o; }
}
'@
$b = New-Object Rich50; $b.Multiline = $true; $b.Font = New-Object Drawing.Font('Consolas', 11); $null = $b.Handle
"class: " + [Rich]::ClassOf($b.Handle)
$runs = { (0..($b.TextLength - 1) | % { $b.Select($_, 1); '{0}:{1}' -f $b.SelectedText, $b.SelectionFont.Name }) -join '  ' }
$b.SelectedText = 'ab'; $b.SelectedText = ([string][char]0x6F22) + '\fr'
"before fix: " + (& $runs)
$doc = [Rich]::Doc($b.Handle)
try { "suspend -> " + $doc.Undo(-9999995) } catch { "suspend failed: $_" }
$b.SelectAll(); $b.SelectionFont = New-Object Drawing.Font('Consolas', 11)
try { "resume -> " + $doc.Undo(-9999994) } catch { "resume failed: $_" }
"after fix: " + (& $runs)
$b.Undo(); "after one undo: [" + $b.Text + "] " + (& $runs)
$b.Undo(); "after two undos: [" + $b.Text + "]"
$b.Redo(); $b.Redo(); "after two redos: [" + $b.Text + "] " + (& $runs)
