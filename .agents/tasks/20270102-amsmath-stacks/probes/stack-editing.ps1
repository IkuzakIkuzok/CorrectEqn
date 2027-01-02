# Probe for 20270102-amsmath-stacks (adapted from 20270102-amsmath-fractions' fraction-editing.ps1): editing in and
# next to the prototype's subarray{l} in a size box at text level and in a subscript, next to the same edits in
# smallmatrix and \substack with the same characters, in hidden Word through the conversion harness
# (Selection calls, not keys). For each source and each operation a new document gets "see <source> here" converted
# by the add-in. "type z at k" puts the caret k characters after the equation's start (k from 0 to the equation's
# length) and types z; "Backspace after", "Backspace twice after" and "Delete before" act at the equation's end or
# start. Reported: the selection, the structure of the equation (OMath.Range.WordOpenXML) and its read-back
# (OmmlLatexWriter.Write). progress-stack-editing.log has one line per step. Close Word first.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$progress = Join-Path $PSScriptRoot 'progress-stack-editing.log'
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
$sources = @('$x\begin{subarray}{l}a\\b\end{subarray}$', '$x\begin{smallmatrix}a\\b\end{smallmatrix}$',
    '$x_{\begin{subarray}{l}a\\b\end{subarray}}$', '$x_{\substack{a\\b}}$')
function New-Case([string]$source) {
    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = "see $source here"
    $range = $doc.Content; $null = $range.Find.Execute($source)
    $messages = @(Invoke-Conversion $range)
    if ($messages.Count) { $out.Add("  messages: $($messages -join ' | ')") }
    return $doc
}
function Invoke-Case([string]$source, [string]$name, [scriptblock]$place, [scriptblock]$operation) {
    $doc = New-Case $source
    $omath = $doc.OMaths.Item(1).Range
    $position = & $place $omath
    $script:HarnessWord.Selection.SetRange($position, $position)
    $before = Show-State $doc
    Step "$source $name"
    & $operation
    $out.Add("$source $name")
    $out.Add("  before: $before")
    $out.Add("  after:  $(Show-State $doc)")
    Close-HarnessDocument $doc
}
Step 'start'
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($source in $sources) {
        $doc = New-Case $source
        $length = $doc.OMaths.Item(1).Range.End - $doc.OMaths.Item(1).Range.Start
        Close-HarnessDocument $doc
        for ($k = 0; $k -le $length; $k++) {
            $offset = $k
            Invoke-Case $source "type z at $k" { param($omath) $omath.Start + $offset }.GetNewClosure() { $script:HarnessWord.Selection.TypeText('z') }
        }
        Invoke-Case $source 'Backspace after' { param($omath) $omath.End } { $script:HarnessWord.Selection.TypeBackspace() }
        Invoke-Case $source 'Backspace twice after' { param($omath) $omath.End } { $script:HarnessWord.Selection.TypeBackspace(); $script:HarnessWord.Selection.TypeBackspace() }
        Invoke-Case $source 'Delete before' { param($omath) $omath.Start } { $script:HarnessWord.Selection.Delete(1, 1) | Out-Null }
    }
}
finally { Stop-ConversionHarness; Step 'stopped' }
$out | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'result-stack-editing.txt') -Encoding UTF8
