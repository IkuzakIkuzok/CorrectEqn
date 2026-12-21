param([string]$Dll)
Add-Type -AssemblyName System.Windows.Forms
Add-Type -Path (Join-Path $PSScriptRoot 'EditorUndoProbe.cs') -ReferencedAssemblies System.Windows.Forms
[EditorUndoProbe]::Load($Dll)
function Step($name, [scriptblock]$setup, [scriptblock]$edit) {
  $tb = [EditorUndoProbe]::Create()
  & $setup $tb
  $before = [EditorUndoProbe]::State($tb)
  & $edit $tb
  $after = [EditorUndoProbe]::State($tb)
  $tb.Undo(); $u1 = [EditorUndoProbe]::State($tb)
  $tb.Undo(); $u2 = [EditorUndoProbe]::State($tb)
  "{0}`n  before {1}`n  edit   {2}`n  undo1  {3}`n  undo2  {4}" -f $name, $before, $after, $u1, $u2
  $tb.Dispose()
}
Step 'S1 wrap (' { param($t) [EditorUndoProbe]::Type($t,'x+y'); $t.Select(0,3) } { param($t) [EditorUndoProbe]::Type($t,'(') }
Step 'S1b wrap [ part' { param($t) [EditorUndoProbe]::Type($t,'a+b+c'); $t.Select(2,1) } { param($t) [EditorUndoProbe]::Type($t,'[') }
Step 'S1c wrap {' { param($t) [EditorUndoProbe]::Type($t,'x+y'); $t.Select(0,3) } { param($t) [EditorUndoProbe]::Type($t,'{') }
Step 'S2 brace {' { param($t) [EditorUndoProbe]::Type($t,'\frac') } { param($t) [EditorUndoProbe]::Type($t,'{') }
Step 'S3 brace { then a' { param($t) [EditorUndoProbe]::Type($t,'\frac') } { param($t) [EditorUndoProbe]::Type($t,'{a') }
Step 'S4 backspace pair' { param($t) [EditorUndoProbe]::Type($t,'a{') } { param($t) [EditorUndoProbe]::Type($t,"`b") }
Step 'S5 enter' { param($t) [EditorUndoProbe]::Type($t,'  a') } { param($t) $null=[EditorUndoProbe]::Key($t,[Windows.Forms.Keys]::Enter) }
Step 'S5b enter env' { param($t) [EditorUndoProbe]::Type($t,'\begin{cases}'); } { param($t) $null=[EditorUndoProbe]::Key($t,[Windows.Forms.Keys]::Enter) }
Step 'S6 tab caret' { param($t) [EditorUndoProbe]::Type($t,'ab') } { param($t) $null=[EditorUndoProbe]::Key($t,[Windows.Forms.Keys]::Tab) }
Step 'S6b tab lines' { param($t) $t.Text = "a`r`nb"; $t.Select(0,4) } { param($t) $null=[EditorUndoProbe]::Key($t,[Windows.Forms.Keys]::Tab) }
Step 'S6c shift+tab' { param($t) $t.Text = "  a"; $t.Select(3,0) } { param($t) $null=[EditorUndoProbe]::Key($t,[Windows.Forms.Keys]'Shift,Tab') }
Step 'S8 env }' { param($t) [EditorUndoProbe]::Type($t,'\begin{cases') } { param($t) [EditorUndoProbe]::Type($t,'}') }
Step 'S9 } skip' { param($t) [EditorUndoProbe]::Type($t,'\frac{a') } { param($t) [EditorUndoProbe]::Type($t,'}') }
Step 'S10 typing after edit' { param($t) [EditorUndoProbe]::Type($t,'x') } { param($t) $null=[EditorUndoProbe]::Key($t,[Windows.Forms.Keys]::Tab); [EditorUndoProbe]::Type($t,'yz') }
Step 'S11 initial text' { param($t) $t.Text = '\frac{a}{b}'; $t.Select(11,0) } { param($t) }
Step 'S12 plain typing' { param($t) } { param($t) [EditorUndoProbe]::Type($t,'abc') }
