# Probe (#31): which document's view decides whether the next Word session opens documents in Reading Layout.
$dir = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqnReadingMechanism'; $null = New-Item -ItemType Directory -Force $dir
$path = Join-Path $dir 'r.docx'
function Session([scriptblock]$body) {
  $word = New-Object -ComObject Word.Application
  try { $word.Visible = $false; & $body $word } finally { $word.Quit([ref]0); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($word); [GC]::Collect(); Start-Sleep 2 }
}
function Opened() { $r = $null; Session { param($w) $d = $w.Documents.Open([string]$path); $script:r = $d.ActiveWindow.View.ReadingLayout; $d.Close([ref]0) }; return $script:r }
Session { param($w) $d = $w.Documents.Add(); $d.Content.Text = 'x'; $d.SaveAs2([string]$path, 16); $d.Close([ref]0) }
Write-Output "baseline: $(Opened)"
# 1: a new document switched to Reading Layout, closed last.
Session { param($w) $d = $w.Documents.Add(); $d.ActiveWindow.View.ReadingLayout = $true; $d.Close([ref]0) }
Write-Output "1 reading closed last: $(Opened)"
# 2: the same, then another new document in print layout closed after it.
Session { param($w) $d = $w.Documents.Add(); $d.ActiveWindow.View.ReadingLayout = $true; $d.Close([ref]0); $e = $w.Documents.Add(); $e.ActiveWindow.View.Type = 3; $e.Close([ref]0) }
Write-Output "2 print closed after it: $(Opened)"
# 3: Reading Layout switched off again before closing.
Session { param($w) $d = $w.Documents.Add(); $d.ActiveWindow.View.ReadingLayout = $true; $d.ActiveWindow.View.ReadingLayout = $false; $d.Close([ref]0) }
Write-Output "3 switched off before close: $(Opened)"
# Reset for safety.
Session { param($w) $d = $w.Documents.Open([string]$path); if ($d.ActiveWindow.View.ReadingLayout) { $d.ActiveWindow.View.ReadingLayout = $false }; $d.Close([ref]0) }
Write-Output "final: $(Opened)"
Remove-Item -Recurse -Force $dir
