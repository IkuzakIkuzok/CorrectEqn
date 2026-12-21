# Opens the prototype RichTextBox editor text box alone in a test window (no Word).
# The line under the text box shows the state after every change: plain text, selection, undo/redo, and what the
# control holds beyond plain text (fonts, colors, pictures, objects) as read from its RTF.
param([string]$Dll = (Join-Path $PSScriptRoot 'rich3\CorrectEqn.dll'), [switch]$DryRun, [switch]$NoAutoFont, [ValidateSet('Full', 'Quiet', 'Timer', 'PlainRich', 'TextBox', 'TimerText', 'TimerSel', 'TimerGetText', 'TimerDefer')][string]$Mode = 'Full')
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;
public sealed class CompositionWatch : NativeWindow
{
    public bool Composing;
    public int Starts;
    public CompositionWatch(IntPtr handle) { AssignHandle(handle); }
    protected override void WndProc(ref Message m)
    {
        if (m.Msg == 0x010D) { Composing = true; Starts++; }
        base.WndProc(ref m);
        if (m.Msg == 0x010E) Composing = false;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowTextLength(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, StringBuilder lParam);
    public static string WmGetText(IntPtr handle)
    {
        var buffer = new StringBuilder(GetWindowTextLength(handle) + 1);
        SendMessage(handle, 0x000D, (IntPtr)buffer.Capacity, buffer);
        return buffer.ToString();
    }
}
'@
$script:watch = $null
# Quiet: the prototype text box, the line below is never updated. Timer: the line below shows only the text and
# selection, read every 300 ms like the editor's error check. PlainRich: a plain RichTextBox, never read.
# TextBox: the add-in's current TextBox build (textbox\CorrectEqn.dll), never read. Full: everything after every change.
if ($Mode -eq 'TextBox') { $Dll = Join-Path $PSScriptRoot 'textbox\CorrectEqn.dll' }
$type = [Reflection.Assembly]::LoadFrom($Dll).GetType('CorrectEqn.Commands.LatexEditorCommand+LatexTextBox', $true)
$box = if ($Mode -eq 'PlainRich') { New-Object System.Windows.Forms.RichTextBox } else { [Activator]::CreateInstance($type, $true) }
if ($Mode -eq 'PlainRich') { $box.Multiline = $true; $box.WordWrap = $false }
$script:keys = New-Object System.Collections.Generic.List[string]
$probe = $type.GetField('KeyProbe', [Reflection.BindingFlags]'NonPublic,Static')
$box.Font = New-Object System.Drawing.Font('Consolas', 11, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Point, [byte]0)
$box.Dock = 'Fill'
if ($NoAutoFont) { Add-Type -Name L -Namespace P -MemberDefinition '[DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);'; $o = [int][P.L]::SendMessage($box.Handle, 0x479, [IntPtr]::Zero, [IntPtr]::Zero); [void][P.L]::SendMessage($box.Handle, 0x478, [IntPtr]::Zero, [IntPtr]($o -band -bnot 2)) }
$status = New-Object System.Windows.Forms.TextBox
$status.Dock = 'Bottom'; $status.Multiline = $true; $status.ReadOnly = $true; $status.Height = 200
$status.Font = New-Object System.Drawing.Font('Consolas', 9); $status.TabStop = $false
$form = New-Object System.Windows.Forms.Form
$form.Text = 'RichTextBox prototype (test window, not Word)'
$form.ClientSize = New-Object System.Drawing.Size(640, 320)
$form.Controls.Add($box); $form.Controls.Add($status)
$update = {
    if ($script:watch -and $script:watch.Composing) {
        $status.Text = "(IME composition open: the text box is not read until it ends)`r`nCompositions started $($script:watch.Starts). Keys (newest last):`r`n  $($script:keys -join "`r`n  ")"
        return
    }
    $rtf = $box.Rtf
    $fonts = ([regex]::Matches($rtf, '\\f\d+\\f(nil|roman|swiss|modern|script|decor|tech|bidi)')).Count
    $colors = if ($rtf -match '\\colortbl\s*;([^}]*)') { ($Matches[1] -split ';' | Where-Object { $_ -ne '' }).Count } else { 0 }
    $pictures = ([regex]::Matches($rtf, '\\pict')).Count
    $objects = ([regex]::Matches($rtf, '\\object')).Count
    $text = $box.Text.Replace("`r", '\r').Replace("`n", '\n')
    if ($text.Length -gt 120) { $text = $text.Substring(0, 120) + '...' }
    $status.Text = "Text: [$text]`r`nLength $($box.TextLength), selection $($box.SelectionStart),$($box.SelectionLength), CanUndo $($box.CanUndo), CanRedo $($box.CanRedo), ImeMode $($box.ImeMode)`r`nRTF: fonts $fonts, colors $colors, pictures $pictures, objects $objects, selection font $($box.SelectionFont.Name) $($box.SelectionFont.Size), alignment $($box.SelectionAlignment), rtlpar $(([regex]::Matches($rtf, "\\rtlpar")).Count)`r`nCompositions started $($script:watch.Starts). Keys (newest last):`r`n  $($script:keys -join "`r`n  ")"
}
if ($Mode -eq 'Full' -and $probe) { $probe.SetValue($null, [Action[string]] { param($k) $script:keys.Add($k); if ($script:keys.Count -gt 8) { $script:keys.RemoveAt(0) }; & $update }) }
$form.Text = "Editor test window - mode $Mode (not Word)"
if ($Mode -eq 'Full') {
    $box.add_TextChanged($update); $box.add_SelectionChanged($update)
    $box.add_HandleCreated({ })
    $form.add_Shown({ $script:watch = New-Object CompositionWatch $box.Handle; $box.Focus(); & $update })
} elseif ($Mode -eq 'Timer') {
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 300
    $timer.add_Tick({ $status.Text = "Text: [$($box.Text.Replace("`r", '\r').Replace("`n", '\n'))]`r`nselection $($box.SelectionStart),$($box.SelectionLength)" })
    $form.add_Shown({ $box.Focus(); $timer.Start() })
} elseif ($Mode -like 'Timer*') {
    # TimerText: only the Text property. TimerSel: only SelectionStart and SelectionLength. TimerGetText: the text
    # through WM_GETTEXT. TimerDefer: the Text property, skipped while an IME composition is open.
    $script:reads = 0
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 300
    $timer.add_Tick({
        $esc = { param($t) $t.Replace("`r", '\r').Replace("`n", '\n') }
        switch ($Mode) {
            'TimerText' { $v = & $esc $box.Text; $script:reads++ }
            'TimerSel' { $v = "selection $($box.SelectionStart),$($box.SelectionLength)"; $script:reads++ }
            'TimerGetText' { $v = & $esc ([CompositionWatch]::WmGetText($box.Handle)); $script:reads++ }
            'TimerDefer' { if ($script:watch.Composing) { $v = '(composing: not read)' } else { $v = & $esc $box.Text; $script:reads++ } }
        }
        $status.Text = "Mode $Mode, reads $($script:reads), compositions started $($script:watch.Starts), composing $($script:watch.Composing)`r`n[$v]"
    })
    $form.add_Shown({ $script:watch = New-Object CompositionWatch $box.Handle; $box.Focus(); $timer.Start() })
} else {
    $status.Text = "Mode $Mode`: this line is not updated."
    $form.add_Shown({ $box.Focus() })
}
if ($DryRun) { $null = $form.Handle; $box.Text = "a`r`nb"; & $update; $status.Text; if ($Mode -like "Timer?*") { "WM_GETTEXT: [" + [CompositionWatch]::WmGetText($box.Handle).Replace("`r","\r").Replace("`n","\n") + "]" }; return }
[void]$form.ShowDialog()
