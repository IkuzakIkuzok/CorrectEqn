# Probe (no Word; normal Release build): whether the editor window can be created hidden outside Word, whether its
# live check fills the status line within a message pump, which text and position it reports, and whether mouse
# messages sent to the status label raise its Click event.
param([string]$Dll = (Join-Path $PSScriptRoot '..\..\..\..\CorrectEqn\bin\Release\CorrectEqn.dll'),
    [string]$ResultFile = 'result-window-hidden.txt')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class Mouse {
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    public static void Click(IntPtr h) { SendMessage(h, 0x0201, (IntPtr)1, (IntPtr)0x00050005); SendMessage(h, 0x0202, IntPtr.Zero, (IntPtr)0x00050005); }
}
'@
$assembly = [Reflection.Assembly]::LoadFrom((Resolve-Path $Dll))
$core = [Reflection.Assembly]::LoadFrom((Join-Path (Split-Path (Resolve-Path $Dll)) 'CorrectEqn.Core.dll'))
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Output $line }
$appearanceType = $assembly.GetType('CorrectEqn.Editor.EditorAppearance', $true)
$appearance = $appearanceType.GetMethod('From', $flags).Invoke($null, @([CorrectEqn.Core.Editor.EditorAppearanceSettings]::Empty))
$conditionsType = $assembly.GetType('CorrectEqn.Conversion.EditorConditions', $true)
$conditions = $conditionsType.GetConstructors($flags)[0].Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
$windowType = $assembly.GetType('CorrectEqn.Editor.EditorWindow', $true)
$window = $windowType.GetConstructors($flags)[0].Invoke(@($null, $appearance, $conditions, $null))
$input = $windowType.GetField('input', $flags).GetValue($window)
$status = $windowType.GetField('status', $flags).GetValue($window)
# Form.CreateControl does nothing for a hidden top-level form; reading Handle creates the handles.
$null = $window.Handle; $null = $input.Handle; $null = $status.Handle
Note "created: window handle $($window.IsHandleCreated), input $($input.IsHandleCreated), status $($status.IsHandleCreated), visible $($window.Visible)"
foreach ($text in "\frac{a}{b", "x^", "a\n\alpah b", "\unknowncmd", "a\n\color{blah}{x}", "x^2") {
    $input.Text = $text.Replace('\n', "`n")
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while ($watch.ElapsedMilliseconds -lt 5000 -and $status.Text -eq '') { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 }
    $last = ''; while ($watch.ElapsedMilliseconds -lt 5000 -and $last -ne $status.Text) { $last = $status.Text; 1..30 | ForEach-Object { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 } }
    $reading = [CorrectEqn.Core.EquationSource]::Read($input.Text, [Func[bool]]{ $false }, [CorrectEqn.Core.Latex.LatexMacros]::Empty)
    Note ("[{0}] length {1}: status after {2} ms [{3}]; ErrorPosition {4}" -f $input.Text.Replace("`n", '/'), $input.TextLength, $watch.ElapsedMilliseconds, $status.Text, $reading.ErrorPosition)
    $input.Text = ''; 1..40 | ForEach-Object { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 }
}
$ignored = [CorrectEqn.Core.Editor.EditorAppearanceSettings]::Parse('{"x": 1}')
$noticeWindow = $windowType.GetConstructors($flags)[0].Invoke(@($null, $appearanceType.GetMethod('From', $flags).Invoke($null, @($ignored)), $conditions, $null))
$null = $noticeWindow.Handle
Note "notice: [$($windowType.GetField('status', $flags).GetValue($noticeWindow).Text)]"
$noticeWindow.Dispose()
$script:clicks = 0
$status.add_Click({ $script:clicks++ })
$status.CreateControl()
[Mouse]::Click($status.Handle)
Note "mouse messages to the status label: Click raised $script:clicks time(s)"
$status.GetType().GetMethod('OnClick', $flags).Invoke($status, @([EventArgs]::Empty))
Note "OnClick by reflection: Click raised $script:clicks time(s) in all"
$window.Dispose()
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
