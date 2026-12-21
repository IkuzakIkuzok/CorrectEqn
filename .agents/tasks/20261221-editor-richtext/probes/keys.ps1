param([string]$Dll)
Add-Type -AssemblyName System.Windows.Forms
$t = [Reflection.Assembly]::LoadFrom($Dll).GetType('CorrectEqn.Commands.LatexEditorCommand+LatexTextBox', $true)
$m = $t.GetMethod('IsBlockedShortcut', [Reflection.BindingFlags]'NonPublic,Static')
$K = [Windows.Forms.Keys]
$cases = 'Control,A','Control,C','Control,X','Control,V','Control,Z','Control,Y','Control,Shift,Z','Control,Shift,Y','Control,Shift,C',
 'Control,E','Control,R','Control,L','Control,J','Control,I','Control,B','Control,U','Control,D1','Control,D2','Control,D5','Control,Shift,A',
 'Control,Oemplus','Control,Shift,Oemplus','Control,Shift,OemPeriod','Control,Shift,Oemcomma','Control,OemOpenBrackets','Control,OemCloseBrackets','Control,Shift,L',
 'Control,Left','Control,Shift,Right','Control,Home','Control,End','Control,Back','Control,Delete','Control,Insert','Shift,Insert','Shift,Delete',
 'Control,Space','Control,ControlKey','Control,Shift,ShiftKey','Control,ProcessKey','ProcessKey','Control,Alt,D7','Control,Alt,Oemplus','Control,F6','F6',
 'Control,KanjiMode','Control,IMEConvert','Control,IMENonconvert','Control,NumPad1','Control,Add','Control,Enter','Control,Tab'
foreach ($c in $cases) { '{0,-28} {1}' -f $c, ($(if ($m.Invoke($null, @([Enum]::Parse($K, $c)))) { 'BLOCK' } else { 'pass' })) }
