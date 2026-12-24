# Probe (#31): the proposed harness shutdown step. After the checks close every document, add one document, turn
# Reading Layout off if it is on, close it, then quit. Does the next session open documents in print layout?
$dir = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqnReadingFix'; $null = New-Item -ItemType Directory -Force $dir
$path = Join-Path $dir 'r.docx'
function Session([scriptblock]$body) {
  $word = New-Object -ComObject Word.Application
  try { $word.Visible = $false; & $body $word } finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word); [GC]::Collect(); Start-Sleep 2 }
}
function Opened() { Session { param($w) $d = $w.Documents.Open([string]$path); $script:r = "ReadingLayout $($d.ActiveWindow.View.ReadingLayout), View.Type $($d.ActiveWindow.View.Type)"; $d.Close([ref]0) }; return $script:r }
function Shutdown($w) { $d = $w.Documents.Add(); $script:added = $d.ActiveWindow.View.ReadingLayout; if ($script:added) { $d.ActiveWindow.View.ReadingLayout = $false }; $d.Close([ref]0) }
Session { param($w) $d = $w.Documents.Add(); $d.Content.Text = 'x'; $d.SaveAs2([string]$path, 16); $d.Close([ref]0) }
Write-Output "baseline: $(Opened)"
# A: a check closes a Read Mode document last; the shutdown step follows.
Session { param($w) $d = $w.Documents.Add(); $d.ActiveWindow.View.ReadingLayout = $true; $d.Close([ref]0); Shutdown $w }
Write-Output "A read mode closed, then shutdown step (added doc in reading: $script:added): $(Opened)"
# B: the leak is already there from an earlier session (no fix); this session only runs the shutdown step.
Session { param($w) $d = $w.Documents.Add(); $d.ActiveWindow.View.ReadingLayout = $true; $d.Close([ref]0) }
Write-Output "B leak left: $(Opened)"
Session { param($w) Shutdown $w }
Write-Output "B after a session with only the shutdown step (added doc in reading: $script:added): $(Opened)"
# C: a Read Mode document still open when the harness stops (a failing check): closed by the loop, then the step.
Session { param($w) $d = $w.Documents.Add(); $d.ActiveWindow.View.ReadingLayout = $true; foreach ($o in @($w.Documents)) { $o.Close([ref]0) }; Shutdown $w }
Write-Output "C open read mode closed by the loop, then shutdown step: $(Opened)"
Session { param($w) $d = $w.Documents.Open([string]$path); if ($d.ActiveWindow.View.ReadingLayout) { $d.ActiveWindow.View.ReadingLayout = $false }; $d.Close([ref]0) }
Write-Output "final: $(Opened)"
Remove-Item -Recurse -Force $dir
