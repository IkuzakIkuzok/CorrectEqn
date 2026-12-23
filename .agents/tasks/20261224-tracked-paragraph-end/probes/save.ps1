# Probe (issue #29): save and reopen after a tracked paste at a paragraph's end (main middle, header, footnote).
param([string]$Configuration = 'Debug')
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
function Show($r) { "[" + (Format-StoryText $r.Text) + "] revs {" + (@($r.Revisions | ForEach-Object { "$($_.Type)[$(Format-StoryText $_.Range.Text)]" }) -join ' ') + "} math $($r.OMaths.Count) paras $($r.Paragraphs.Count)" }
function Get-Story($doc, $kind) { switch ($kind) { 'header' { $doc.Sections.Item(1).Headers.Item(1).Range } 'footnote' { $doc.Footnotes.Item(1).Range } default { $doc.Content } } }
$dir = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqnI29Save'; $null = New-Item -ItemType Directory -Force $dir
Start-ConversionHarness -Configuration $Configuration
try {
  foreach ($kind in @('main-middle', 'header', 'footnote')) {
    $doc = $script:HarnessWord.Documents.Add()
    $path = Join-Path $dir "$kind.docx"
    try {
      $doc.ActiveWindow.View.Type = 3
      switch ($kind) {
        'main-middle' { $doc.Content.Text = "anchor`rsee `rnext"; $at = 11 }
        'header' { $doc.Content.Text = 'anchor'; $doc.Sections.Item(1).Headers.Item(1).Range.Text = 'see '; $at = 4 }
        'footnote' { $doc.Content.Text = 'anchor'; $a = $doc.Content.Duplicate; $a.SetRange(6, 6); $n = $doc.Footnotes.Add($a); $n.Range.Text = 'see '; $at = $n.Range.End }
      }
      $doc.TrackRevisions = $true
      $s = Get-Story $doc $kind; $r = $s.Duplicate; $r.SetRange($at, $at)
      $msg = @(Invoke-Paste $r '$y$' | Where-Object { $_ })
      $after = Show (Get-Story $doc $kind)
      $doc.SaveAs2([string]$path, 16); $doc.Close([ref]0); $doc = $null
      $re = $script:HarnessWord.Documents.Open([string]$path)
      try { Write-Output "== $kind msgs [$($msg -join ' | ')]"; Write-Output "  after    $after"; Write-Output "  reopened $(Show (Get-Story $re $kind))" } finally { $re.Close([ref]0) }
    } catch { Write-Output "== $kind ERROR $($_.Exception.Message)" } finally { if ($doc) { $doc.Close([ref]0) } }
  }
} finally { Stop-ConversionHarness; Remove-Item -Recurse -Force $dir }
