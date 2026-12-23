# Probe (20261224-insert-after-math): convert a selected \ref or \TeX typed right after an inline equation.
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Start-ConversionHarness -Configuration Release
try {
  foreach ($latex in @('\ref{eq:a}', '\eqref{eq:a}', '\TeX')) {
    foreach ($tracked in @($false, $true)) {
      $doc = $script:HarnessWord.Documents.Add()
      try {
        $first = '\begin{equation}x\label{eq:a}\end{equation}'
        $doc.Content.Text = "$first`rsee `$x`$$latex here"
        $r = $doc.Content.Duplicate; $null = $r.Find.Execute($first); $null = Invoke-Conversion $r
        $p = $doc.Paragraphs.Item(2).Range
        $r = $p.Duplicate; $r.SetRange($p.Start + 4, $p.Start + 7); $m1 = Invoke-Conversion $r
        if ($tracked) { $doc.TrackRevisions = $true }
        $p = $doc.Paragraphs.Item(2).Range; $i = "$($p.Text)".IndexOf($latex)
        $r = $p.Duplicate; $r.SetRange($p.Start + $i, $p.Start + $i + $latex.Length); $m2 = Invoke-Conversion $r
        $p = $doc.Paragraphs.Item(2).Range
        $res = $p.Duplicate; $res.SetRange($p.Start + 6, $p.End - 6)
        Write-Output ("{0} tracked {1}: [{2}] math {3}; after-math part [{4}] in math {5}; msgs [{6}|{7}]" -f $latex, $tracked, (Format-StoryText $p.Text), $p.OMaths.Count, $res.Text, $res.OMaths.Count, $m1, $m2)
      } finally { $doc.Close([ref]0) }
    }
  }
} finally { Stop-ConversionHarness }
