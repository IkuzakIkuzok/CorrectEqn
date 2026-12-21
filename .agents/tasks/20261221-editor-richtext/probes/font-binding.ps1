param([string]$Dll)
Add-Type -AssemblyName System.Windows.Forms
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class CF {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  public struct CHARFORMATW { public int cbSize; public uint dwMask; public uint dwEffects; public int yHeight; public int yOffset; public int crTextColor; public byte bCharSet; public byte bPitchAndFamily; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string szFaceName; }
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, ref CHARFORMATW cf);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
  public static int SetDefault(IntPtr h, System.Drawing.Font f) {
    var cf = new CHARFORMATW { cbSize = Marshal.SizeOf(typeof(CHARFORMATW)), dwMask = 0x20000000 | 0x80000000 | 0x08000000, szFaceName = f.Name, yHeight = (int)(f.SizeInPoints * 20), bCharSet = 1 };
    return (int)SendMessage(h, 0x0444, IntPtr.Zero, ref cf); // EM_SETCHARFORMAT, SCF_DEFAULT; CFM_FACE|CFM_SIZE|CFM_CHARSET
  }
}
'@
$t = [Reflection.Assembly]::LoadFrom($Dll).GetType('CorrectEqn.Commands.LatexEditorCommand+LatexTextBox', $true)
function Runs($b) { (0..($b.TextLength - 1) | % { $b.Select($_, 1); '{0}:{1}' -f $b.SelectedText, $b.SelectionFont.Name }) -join '  ' }
function Send-Chars($b, $s) { foreach ($c in $s.ToCharArray()) { [void][CF]::SendMessage($b.Handle, 0x0102, [IntPtr][int]$c, [IntPtr]::Zero) } }
$j = [string][char]0x3042
$b = [Activator]::CreateInstance($t, $true); $b.Font = New-Object Drawing.Font('Consolas', 11); $null = $b.Handle
"SetDefault -> " + [CF]::SetDefault($b.Handle, $b.Font)
Send-Chars $b ('ab' + $j + '\c'); "fresh, typed:                 " + (Runs $b)
Send-Chars $b "`r"; Send-Chars $b 'x'; "after Enter-like CR, typed:   " + (Runs $b)
$b.SelectAll(); Send-Chars $b ([string][char]8); Send-Chars $b ('d' + $j + 'e'); "select all, BS, typed:        " + (Runs $b)
$b.Text = ''; Send-Chars $b 'fg'; "Text='', typed:               " + (Runs $b)
$b.Text = 'p' + $j + '\q'; "Text set:                     " + (Runs $b)
$b.Select($b.TextLength, 0); $b.SelectedText = "r`ns"; "SelectedText with newline:    " + (Runs $b)
"--- language options"
foreach ($pair in @(@('default', $null), @('clear DUALFONT', 0x80), @('clear AUTOFONT', 0x2), @('clear AUTOKEYBOARD', 0x1), @('clear AUTOFONT|DUALFONT', 0x82))) {
  $b = [Activator]::CreateInstance($t, $true); $b.Font = New-Object Drawing.Font('Consolas', 11); $null = $b.Handle
  $cur = [int][CF]::SendMessage($b.Handle, 0x479, [IntPtr]::Zero, [IntPtr]::Zero)
  $new = if ($pair[1]) { $cur -band -bnot $pair[1] } else { $cur }
  [void][CF]::SendMessage($b.Handle, 0x478, [IntPtr]::Zero, [IntPtr]$new)
  Send-Chars $b ('ab' + $j + '\c' + [char]0x6F22 + 'd')
  $typed = Runs $b
  $b.Text = 'p' + $j + '\q'
  '{0,-24} 0x{1:X}->0x{2:X}  typed: {3}   | Text: {4}' -f $pair[0], $cur, $new, $typed, (Runs $b)
}
"--- charset"
foreach ($cs in 0, 1, 128) {
  $b = [Activator]::CreateInstance($t, $true); $b.Font = New-Object Drawing.Font('Consolas', 11, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Point, [byte]$cs); $null = $b.Handle
  Send-Chars $b ('ab' + $j + '\c' + [char]0x6F22 + 'd')
  $typed = Runs $b
  $b.SelectAll(); Send-Chars $b ([string][char]8); Send-Chars $b ('x' + $j + 'y'); $after = Runs $b
  $b.Text = 'p' + $j + '\q'
  'Font gdiCharSet {0,-4} typed: {1}   | after select all+BS: {2}   | Text: {3}' -f $cs, $typed, $after, (Runs $b)
}
