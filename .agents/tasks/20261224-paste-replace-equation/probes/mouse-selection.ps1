<#
Probe for 20261224-paste-replace-equation: the Selection ranges that mouse and keyboard selections by a person give
in a visible Word. Phase 1 (-Prepare) builds the document with the add-in's Paste LaTeX in a hidden Word
(tools/harness/ConversionHarness.ps1, EnableTestAutomation build) and saves it. Phase 2 (default) opens it in a
visible Word and logs every change of the selection (range, the equation and paragraph it is in) until the document
is closed. Close Word first.
#>
param([Parameter(Mandatory = $true)][string]$Path, [string]$Log, [switch]$Prepare,
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')

if ($Prepare) {
    . (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
    Start-ConversionHarness -Configuration $Configuration
    try {
        $doc = $script:HarnessWord.Documents.Add()
        $doc.Content.Text = "1 inline: p  q`r`r3 display:`r`r5 numbered:`r`rend"
        function Paste($at, [string]$text) {
            $messages = @(Invoke-Paste $doc.Range($at, $at) $text)
            if ($messages -or -not $script:HarnessPasteResult) { throw "Paste [$text]: $($messages -join ' | ')" }
        }
        # From the last paragraph back, so earlier positions do not move.
        Paste $doc.Paragraphs.Item(6).Range.Start '\begin{equation}a+b\label{eq:a}\end{equation}'
        Paste $doc.Paragraphs.Item(4).Range.Start '\[a+b\]'
        Paste $doc.Paragraphs.Item(2).Range.Start '$a+b$'
        Paste ($doc.Paragraphs.Item(1).Range.Start + 12) '$a+b$'
        $doc.SaveAs2($Path, 16)
        Close-HarnessDocument $doc
    }
    finally { Stop-ConversionHarness }
    return
}

$word = New-Object -ComObject Word.Application
$word.Visible = $true
$doc = $word.Documents.Open($Path)
$last = ''
try {
    while ($true) {
        Start-Sleep -Milliseconds 250
        try {
            if ($word.Documents.Count -eq 0) { break }
            $s = $word.Selection
            $key = "$($s.Start)-$($s.End)"
            if ($key -eq $last) { continue }
            $last = $key
            $where = @()
            $i = 0
            foreach ($m in $doc.OMaths) {
                $i++
                $r = $m.Range
                if ($r.End -ge $s.Start -and $r.Start -le $s.End) {
                    $p = $r.Paragraphs.Item(1).Range
                    $where += "eq$i $($r.Start)-$($r.End) para $($p.Start)-$($p.End)"
                }
            }
            $text = ($s.Text -replace "`r", '¶' -replace "`a", '#')
            $line = "{0:HH:mm:ss} sel {1} type {2} | {3} | text [{4}]" -f (Get-Date), $key, $s.Type, ($where -join '; '), $text
            Write-Output $line
            if ($Log) { Add-Content -Path $Log -Value $line -Encoding UTF8 }
        }
        catch {
            if ($Log) { Add-Content -Path $Log -Value "ERROR $($_.Exception.Message)" -Encoding UTF8 }
        }
    }
}
finally {
    try { if ($word.Documents.Count -eq 0) { $word.Quit([ref]0) } } catch { }
}
