# Probe for 20270101-amsmath-and: editing next to and inside the prototype's \And box in hidden Word through the
# conversion harness (Selection calls, not keys). For each operation a new document gets "see $a\And b$ here"
# converted by the add-in; the caret is put at a position given as an offset from the equation's start (positions
# from result-and-storage.txt case 1: 3 before the box, 4 inside it before U+2004, 6 after the &, 8 after the box);
# then the operation runs. Reported: the selection, the structure of the equation (OMath.Range.WordOpenXML) and its
# read-back (OmmlLatexWriter.Write). progress-and-editing.log has one line per step. Close Word first.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$progress = Join-Path $PSScriptRoot 'progress-and-editing.log'
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1}' -f (Get-Date), $what) -Encoding UTF8 }
$out = New-Object System.Collections.Generic.List[string]
function Show-Chars([string]$text) {
    ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or [int]$_ -lt 32) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join ''
}
function Show-Item($node) {
    switch ($node.Name.LocalName) {
        'r' { return '[' + (Show-Chars ((@($node.Descendants($m + 't')) | ForEach-Object { $_.Value }) -join '')) + ']' }
        { $_ -like '*Pr' } { return '' }
        default {
            $inner = (@($node.Elements()) | ForEach-Object { Show-Item $_ } | Where-Object { $_ }) -join ' '
            if ($_ -eq 'e') { return '(' + $inner + ')' }
            return $_ + '{' + $inner + '}'
        }
    }
}
function Show-State($doc) {
    $selection = $script:HarnessWord.Selection
    $state = "selection $($selection.Start)-$($selection.End) text [$(Show-Chars $selection.Text)]"
    if ($doc.OMaths.Count -eq 0) { return "$state; no equation; paragraph [$(Show-Chars $doc.Content.Text)]" }
    $math = @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0]
    $shown = (@($math.Elements()) | ForEach-Object { Show-Item $_ } | Where-Object { $_ }) -join ' '
    $back = try { Show-Chars ([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, [CorrectEqn.Core.MathMode]::Inline)) } catch { 'refused: ' + $_.Exception.InnerException.Message }
    "$state; equation $($doc.OMaths.Item(1).Range.Start)-$($doc.OMaths.Item(1).Range.End) $shown; read back [$back]"
}
$operations = @(
    @('E1 type z after the box', 8, { $script:HarnessWord.Selection.TypeText('z') }),
    @('E2 Backspace after the box', 8, { $script:HarnessWord.Selection.TypeBackspace() }),
    @('E3 Backspace twice after the box', 8, { $script:HarnessWord.Selection.TypeBackspace(); $script:HarnessWord.Selection.TypeBackspace() }),
    @('E4 Delete before the box', 3, { $script:HarnessWord.Selection.Delete(1, 1) | Out-Null }),
    @('E5 type z inside the box after the &', 6, { $script:HarnessWord.Selection.TypeText('z') }),
    @('E6 type z before the box', 3, { $script:HarnessWord.Selection.TypeText('z') }),
    @('E7 Ctrl+Z equivalent after typing z after the box', 8, { $script:HarnessWord.Selection.TypeText('z'); [void]$script:HarnessWord.ActiveDocument.Undo(1) }))
Step 'start'
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($operation in $operations) {
        $doc = $script:HarnessWord.Documents.Add()
        $doc.Content.Text = 'see $a\And b$ here'
        $range = $doc.Content; $null = $range.Find.Execute('$a\And b$')
        $messages = @(Invoke-Conversion $range)
        if ($messages.Count) { $out.Add("$($operation[0]) messages: $($messages -join ' | ')") }
        $start = $doc.OMaths.Item(1).Range.Start
        $script:HarnessWord.Selection.SetRange($start + $operation[1], $start + $operation[1])
        $before = Show-State $doc
        Step $operation[0]
        & $operation[2]
        $out.Add($operation[0])
        $out.Add("  before: $before")
        $out.Add("  after:  $(Show-State $doc)")
        Close-HarnessDocument $doc
    }
}
finally { Stop-ConversionHarness; Step 'stopped' }
$out | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'result-and-editing.txt') -Encoding UTF8
