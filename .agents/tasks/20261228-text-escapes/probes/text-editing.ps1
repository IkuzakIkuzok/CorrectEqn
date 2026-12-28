# Probe for 20261228-text-escapes (issue #38): editing a normal-text run holding only & in an m:box in an alignment
# row in Word's UI (caret movement, typing, Backspace, Delete, Ctrl+Z), on the prototype build (prototype.diff).
# A copy of ../../20261228-align-ampersand/probes/amp-editing.ps1 with another equation, and nor shown on runs.
# 1. A hidden Word through the conversion harness converts the equation below (Release build with test automation)
#    and saves the document as .docx; the harness Word exits.
# 2. A visible Word opens that document. The human performs the UI steps of the task (keys typed into the document).
#    Every 300 ms the script reads the selection and the equation; it logs a line whenever they change: the selection
#    (start-end, the equation holding it and the offset in it, the characters on each side), and for a changed
#    equation its text, its structure (m:r text with nor, m:box, m:eqArr rows) from OMath.Range.WordOpenXML and the
#    prototype's read-back (OmmlLatexWriter.Write).
# 3. When the command file holds "quit", the script logs the final state, closes the document without saving and quits
#    its own Word (only if no other document is open).
# Output: progress-text-editing.log (one line per step and change). Close Word first.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string]$CommandFile = (Join-Path $env:TEMP 'CorrectEqn-text-editing.cmd'))
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$log = Join-Path $PSScriptRoot 'progress-text-editing.log'
function Step([string]$what) { Add-Content -LiteralPath $log -Value ('{0:HH:mm:ss.f} {1}' -f (Get-Date), $what) -Encoding UTF8 }
function Show-Chars([string]$text) {
    ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or [int]$_ -lt 32) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join ''
}
$lines = @(
    @('', '$$\begin{aligned}a\text{\&}b&=c\\dd&=e\end{aligned}$$', ''),
    @('E2', '', ''))
if (Test-Path $CommandFile) { Remove-Item $CommandFile }
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Close Word first.' }
$work = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-text-editing-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory $work
$path = Join-Path $work 'text.docx'
Step 'start'
Start-ConversionHarness -Configuration $Configuration
try {
    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = (($lines | ForEach-Object { $_ -join '' }) -join "`r")
    foreach ($line in $lines) {
        if (-not $line[1]) { continue }
        $range = $doc.Content; $null = $range.Find.Execute($line[1].Replace('^', '^^'))
        $messages = Invoke-Conversion $range
        Step ("converted [{0}]{1}" -f (Show-Chars $line[1]), $(if ($messages) { ' messages: ' + ($messages -join ' | ') } else { '' }))
    }
    $doc.SaveAs2([string]$path, 16)
    $doc.Close([ref]0)
}
finally { Stop-ConversionHarness }
for ($i = 0; $i -lt 40 -and (Get-Process WINWORD -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 500 }
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'The harness Word did not exit.' }

function Show-Item($node) {
    switch ($node.Name.LocalName) {
        'r' {
            $nor = if (@($node.Descendants($m + 'nor')).Count) { ' nor' } else { '' }
            return '[' + (Show-Chars ((@($node.Descendants($m + 't')) | ForEach-Object { $_.Value }) -join '')) + $nor + ']'
        }
        { $_ -in 'rPr', 'ctrlPr', 'boxPr', 'eqArrPr', 'argPr' } { return '' }
        default {
            $inner = (@($node.Elements()) | ForEach-Object { Show-Item $_ } | Where-Object { $_ }) -join ' '
            if ($_ -eq 'e') { return '(' + $inner + ')' }
            return $_ + '{' + $inner + '}'
        }
    }
}
function Read-Runs($math) {
    $xml = @([Xml.Linq.XElement]::Parse($math.Range.WordOpenXML).Descendants($m + 'oMath'))[0]
    $mode = if ($xml.Parent.Name.LocalName -eq 'oMathPara') { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }
    $back = try { Show-Chars ([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($xml, $mode)) } catch { 'refused: ' + $_.Exception.InnerException.Message }
    ((@($xml.Elements()) | ForEach-Object { Show-Item $_ } | Where-Object { $_ }) -join ' ') + ' read back [' + $back + ']'
}
function Read-State($doc) {
    $selection = $doc.Application.Selection
    $start = $selection.Start; $end = $selection.End
    $where = 'outside math'
    $texts = @()
    for ($i = 1; $i -le $doc.OMaths.Count; $i++) {
        $math = $doc.OMaths.Item($i)
        $texts += Show-Chars $math.Range.Text
        if ($start -ge $math.Range.Start -and $start -le $math.Range.End) { $where = 'equation {0} offset {1}' -f $i, ($start - $math.Range.Start) }
    }
    $before = if ($start -gt 0) { Show-Chars $doc.Range($start - 1, $start).Text } else { '' }
    $after = Show-Chars $doc.Range($end, [Math]::Min($end + 1, $doc.Content.End)).Text
    [pscustomobject]@{ Selection = "$start-$end ($where) before [$before] after [$after]"; Texts = $texts }
}

$word = New-Object -ComObject Word.Application
if ($word.Documents.Count -ne 0) { throw 'This Word already has documents; not touching it.' }
$word.Visible = $true
$doc = $word.Documents.Open($path)
$word.Activate()
Step 'visible Word ready'
$last = $null
try {
    while ($true) {
        if ((Test-Path $CommandFile) -and ((Get-Content $CommandFile -Raw) -match 'quit')) { break }
        try {
            $state = Read-State $doc
            if ($null -eq $last -or $state.Selection -ne $last.Selection -or ($state.Texts -join '|') -ne ($last.Texts -join '|')) {
                Step ('selection ' + $state.Selection)
                for ($i = 0; $i -lt $state.Texts.Count; $i++) {
                    if ($null -eq $last -or $i -ge $last.Texts.Count -or $state.Texts[$i] -ne $last.Texts[$i]) {
                        Step ('  equation {0}: text [{1}] runs {2}' -f ($i + 1), $state.Texts[$i], (Read-Runs $doc.OMaths.Item($i + 1)))
                    }
                }
                if ($null -ne $last -and $state.Texts.Count -ne $last.Texts.Count) { Step ('  equations: {0} (was {1})' -f $state.Texts.Count, $last.Texts.Count) }
                $last = $state
            }
        }
        catch { Start-Sleep -Milliseconds 200 }
        Start-Sleep -Milliseconds 300
    }
    $state = Read-State $doc
    Step ('final selection ' + $state.Selection)
    for ($i = 0; $i -lt $state.Texts.Count; $i++) { Step ('  final equation {0}: text [{1}] runs {2}' -f ($i + 1), $state.Texts[$i], (Read-Runs $doc.OMaths.Item($i + 1))) }
}
finally {
    $doc.Close([ref]0)
    if ($word.Documents.Count -eq 0) { $word.Quit() } else { Step 'other documents open: Word left running' }
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
    Step 'stopped'
}
