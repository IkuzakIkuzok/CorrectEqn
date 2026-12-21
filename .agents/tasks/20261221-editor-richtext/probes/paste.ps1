param([string]$Dll)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$t = [Reflection.Assembly]::LoadFrom($Dll).GetType('CorrectEqn.Commands.LatexEditorCommand+LatexTextBox', $true)
function New-Box { $b = [Activator]::CreateInstance($t, $true); $b.Font = New-Object Drawing.Font('Consolas', 11, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Point, [byte]0); $null = $b.Handle; $b }
function Paste-Plain($b, $data) { if ($data -and $data.GetDataPresent([Windows.Forms.DataFormats]::UnicodeText, $true)) { $b.SelectedText = [string]$data.GetData([Windows.Forms.DataFormats]::UnicodeText, $true) } }
function Show-State($b, $label) { $r = $b.Rtf; '{0,-22} [{1}] {2},{3} canUndo {4} fonts {5} colortbl {6} bold {7} pict {8}' -f $label, $b.Text.Replace("`n", '\n'), $b.SelectionStart, $b.SelectionLength, $b.CanUndo, ([regex]::Matches(($r -split '\\colortbl|\}\}')[0], '\\f\d+\\')).Count, ($r -match '\\colortbl'), ($r -match '\\b[ \\]'), ($r -match '\\pict') }
$b = New-Box; $b.Text = 'x'; $b.Select(0, 1)
$d = New-Object Windows.Forms.DataObject; $d.SetData([Windows.Forms.DataFormats]::UnicodeText, 'abc'); $d.SetData([Windows.Forms.DataFormats]::Rtf, '{\rtf1{\fonttbl{\f0 Times New Roman;}}{\colortbl;\red255\green0\blue0;}\f0\fs32\b\cf1 abc}')
Paste-Plain $b $d; Show-State $b 'U21 after paste'; $b.Undo(); Show-State $b 'U21 after undo'
$b = New-Box; $b.Text = 'x'; $b.Select(0, 1)
$d = New-Object Windows.Forms.DataObject; $d.SetData((New-Object Drawing.Bitmap 4, 4))
Paste-Plain $b $d; Show-State $b 'U22 after bitmap'; Paste-Plain $b $null; Show-State $b 'U22 after null'
$b = New-Box; $d = New-Object Windows.Forms.DataObject; $d.SetData([Windows.Forms.DataFormats]::UnicodeText, "a`r`nb")
Paste-Plain $b $d; Show-State $b 'U23 after paste'; $b.Undo(); Show-State $b 'U23 after undo'
"--- Rtf of U21 for reference"; $b = New-Box; $b.Text = 'x'; $b.Select(0, 1); $d = New-Object Windows.Forms.DataObject; $d.SetData([Windows.Forms.DataFormats]::UnicodeText, 'abc'); Paste-Plain $b $d; $b.Rtf
