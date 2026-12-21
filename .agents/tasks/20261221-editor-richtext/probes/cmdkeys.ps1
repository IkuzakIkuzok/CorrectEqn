param([string]$Dll)
Add-Type -AssemblyName System.Windows.Forms
$t = [Reflection.Assembly]::LoadFrom($Dll).GetType('CorrectEqn.Commands.LatexEditorCommand+LatexTextBox', $true)
$cmd = $t.GetMethod('ProcessCmdKey', [Reflection.BindingFlags]'NonPublic,Instance')
$K = [Windows.Forms.Keys]
$cases = 'Control,E','Control,R','Control,L','Control,J','Control,D1','Control,D2','Control,D5','Control,I','Control,B','Control,U','Control,Shift,A',
 'Control,Oemplus','Control,Shift,Oemplus','Control,OemMinus','Control,Shift,OemMinus','Control,Shift,OemPeriod','Control,Shift,Oemcomma','Control,Shift,L','Control,Shift,C','Control,Shift,Y','Control,NumPad1',
 'Control,C','Control,X','Control,Z','Control,Y','Control,Left','Control,Shift,Right','Control,Home','Control,End','Control,Back','Control,Delete','Control,Insert','Shift,Delete',
 'Control,Space','ProcessKey','Control,ProcessKey','Control,Alt,D7','Control,Alt,Oemplus','Control,F6','F6','Control,ControlKey','Control,Shift,ShiftKey'
foreach ($c in $cases) {
  $b = [Activator]::CreateInstance($t, $true); $null = $b.Handle
  $b.Text = 'x+y'; $b.SelectAll()
  $keys = [Enum]::Parse($K, $c)
  $m = [Windows.Forms.Message]::Create($b.Handle, 0x0100, [IntPtr][int]($keys -band $K::KeyCode), [IntPtr]::Zero)
  $r = $cmd.Invoke($b, @($m, $keys))
  '{0,-26} returns {1,-5} text [{2}] alignment {3}' -f $c, $r, $b.Text, $b.SelectionAlignment
  $b.Dispose()
}
