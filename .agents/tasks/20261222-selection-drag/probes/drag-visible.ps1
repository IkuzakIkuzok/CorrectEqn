# Probe (no Word; normal Release build; VISIBLE window, run by the human): four text boxes with the same text, in
# which the human drags with the mouse. Every SelectionChanged of each box is logged (start, length) to the result
# file as it happens (each line appended at once, so a run that ends early still leaves its log), together with
# ECO_AUTOWORDSELECTION as read when the window opens.
#   1 bare RICHEDIT50W subclass, as WinForms creates it        3 the editor's LatexTextBox, as created
#   2 bare RICHEDIT50W subclass, auto word selection cleared  4 the editor's LatexTextBox, auto word selection cleared
# Clearing is EM_SETOPTIONS with ECOOP_AND and ~ECO_AUTOWORDSELECTION after the handle exists.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'),
    [string]$ResultFile = 'result-drag-visible.txt')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Windows.Forms;
public sealed class Bare50v : RichTextBox
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr LoadLibrary(string name);
    static Bare50v() { LoadLibrary("msftedit.dll"); }
    protected override CreateParams CreateParams { get { var p = base.CreateParams; p.ClassName = "RICHEDIT50W"; return p; } }
}
public static class OptV
{
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    public static int Auto(RichTextBox b) { return (int)SendMessage(b.Handle, 0x0400 + 78, IntPtr.Zero, IntPtr.Zero) & 1; }
    public static void ClearAuto(RichTextBox b) { SendMessage(b.Handle, 0x0400 + 77, (IntPtr)3, (IntPtr)(~1)); }
}
'@
$assembly = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll))
$null = [Reflection.Assembly]::LoadFrom((Join-Path (Split-Path (Resolve-Path $Dll)) 'CorrectEqn.Core.dll'))
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$appearanceType = $assembly.GetType('CorrectEqn.Editor.EditorAppearance', $true)
$boxType = $assembly.GetType('CorrectEqn.Editor.LatexTextBox', $true)
$appearance = $appearanceType.GetMethod('From', $flags).Invoke($null, @([CorrectEqn.Core.Editor.EditorAppearanceSettings]::Empty))
$resultPath = Join-Path $PSScriptRoot $ResultFile
"started $(Get-Date -Format s)" | Set-Content -Encoding utf8 $resultPath
function Write-Log([string]$line) { Add-Content -Encoding utf8 -Path $resultPath -Value $line }
$text = "\frac{alpha + beta}{gamma} = \sum_{k=1}^{n} delta_k`nsome words to select across: lorem ipsum dolor sit amet"
$form = New-Object Windows.Forms.Form
$form.Text = 'Drag selection probe: drag in each box, then close this window'
$form.ClientSize = New-Object Drawing.Size(760, 560)
$boxes = @()
for ($i = 1; $i -le 4; $i++) {
    $label = New-Object Windows.Forms.Label
    $label.Text = @('', '1 bare, as created', '2 bare, auto word selection cleared', '3 editor text box, as created', '4 editor text box, auto word selection cleared')[$i]
    $label.SetBounds(10, 10 + ($i - 1) * 135, 740, 18)
    $box = if ($i -le 2) { New-Object Bare50v } else { $boxType.GetConstructor($flags, $null, @($appearanceType), $null).Invoke(@($appearance)) }
    if ($i -le 2) { $box.Font = New-Object Drawing.Font('Consolas', 11) }
    $box.SetBounds(10, 30 + ($i - 1) * 135, 740, 100)
    $form.Controls.Add($label); $form.Controls.Add($box)
    $boxes += $box
}
$form.add_Shown({
  try {
    for ($i = 0; $i -lt 4; $i++) {
        $box = $boxes[$i]
        $box.Text = $text
        if ($i -eq 1 -or $i -eq 3) { [OptV]::ClearAuto($box) }
        $id = $i + 1
        Write-Log "box $id ECO_AUTOWORDSELECTION $([OptV]::Auto($box))"
        $path = $resultPath
        $box.add_SelectionChanged({ param($s, $e) Add-Content -Encoding utf8 -Path $path -Value ("box {0} {1:HH:mm:ss.fff} ({2},{3})" -f $id, (Get-Date), $s.SelectionStart, $s.SelectionLength) }.GetNewClosure())
    }
    Write-Log 'shown'
  } catch { Write-Log "ERROR in Shown: $_" }
})
try { [Windows.Forms.Application]::Run($form) } catch { Write-Log "ERROR in Run: $_" }
Write-Log "closed $(Get-Date -Format s)"
