# Probe for 20270102-amsmath-alignments (adapted from 20270102-amsmath-stacks' stack-storage.ps1): do the prototype's
# column pairs without space between them (alignat*, alignedat) survive Word, and do they read back? align* is the
# reference. Hidden Word through the conversion harness (Release build with test automation and the prototype Core). For each
# source converted by the add-in (inline in "see ... here", display as its own paragraph) the script reports the
# structure of OMath.Range.WordOpenXML after insertion, of word/document.xml after saving as .docx and after reopening,
# the read-back (OmmlLatexWriter.Write) of the reopened equation, and the paragraph text. Then, in the reopened
# document, every caret position reached by Selection.MoveRight from the equation's start to the paragraph's end.
# progress-align-storage.log has one line per step. Close Word first.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$progress = Join-Path $PSScriptRoot 'progress-align-storage.log'
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1}' -f (Get-Date), $what) -Encoding UTF8 }
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line) }
function Show-Chars([string]$text) {
    ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or [int]$_ -lt 32) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join ''
}
function Show-Item($node) {
    switch ($node.Name.LocalName) {
        'r' {
            $sty = @($node.Descendants($m + 'sty'))[0]
            $color = @($node.Descendants() | Where-Object { $_.Name.LocalName -eq 'color' })[0]
            $extra = $(if ($sty) { ' sty=' + @($sty.Attributes())[0].Value } else { '' }) + $(if ($color) { ' color=' + @($color.Attributes())[0].Value } else { '' })
            return '[' + (Show-Chars ((@($node.Descendants($m + 't')) | ForEach-Object { $_.Value }) -join '')) + $extra + ']'
        }
        { $_ -like '*Pr' } { return '' }
        default {
            $inner = (@($node.Elements()) | ForEach-Object { Show-Item $_ } | Where-Object { $_ }) -join ' '
            if ($_ -eq 'e') { return '(' + $inner + ')' }
            return $_ + '{' + $inner + '}'
        }
    }
}
function Show-Math($math) { (@($math.Elements()) | ForEach-Object { Show-Item $_ } | Where-Object { $_ }) -join ' ' }
function Read-Math($doc) { @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0] }
function Read-Stored([string]$path) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($path)
    try {
        $reader = New-Object IO.StreamReader($zip.GetEntry('word/document.xml').Open())
        try { $xml = [Xml.Linq.XElement]::Parse($reader.ReadToEnd()) } finally { $reader.Dispose() }
    }
    finally { $zip.Dispose() }
    return @($xml.Descendants($m + 'oMath'))[0]
}
function Read-Back($math, [bool]$display) {
    $mode = if ($display) { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }
    try { Show-Chars ([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $mode)) } catch { 'refused: ' + $_.Exception.InnerException.Message }
}
$cases = @(
    '$$\begin{alignat*}{2}a&=b&cc&=d\\aaa&=bbb&c&=ddd\end{alignat*}$$', '$$\begin{align*}a&=b&cc&=d\\aaa&=bbb&c&=ddd\end{align*}$$',
    '$x+\begin{alignedat}{2}a&=b&c&=d\end{alignedat}$', '$x+\begin{alignedat}[t]{2}a&=b&c&=d\\e&=f\end{alignedat}$',
    '$$\begin{alignedat}{2}a&=b&c&=d\end{alignedat}\tag{1}$$', '$$\begin{alignat*}{2}a&=b\quad&c&=d\\e&=f&g&=h\end{alignat*}$$',
    '$$\begin{alignat*}{2}&a=b&&c=d\end{alignat*}$$', '$$\begin{alignat}{1}a&=b\\c&=d\end{alignat}$$',
    '$$\textcolor{red}{\begin{alignedat}{2}a&=b&c&=d\end{alignedat}}$$')
$work = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-amsmath-alignments-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory $work
Step 'start'
Start-ConversionHarness -Configuration $Configuration
Step 'harness started'
try {
    $n = 0
    foreach ($source in $cases) {
        $n++
        $display = $source.StartsWith('$$')
        $doc = $script:HarnessWord.Documents.Add()
        $doc.Content.Text = $(if ($display) { $source } else { "see $source here" })
        $range = $doc.Content; $null = $range.Find.Execute($source.Replace('^', '^^'))
        Step "[$n] conversion [$(Show-Chars $source)]"
        $messages = @(Invoke-Conversion $range)
        if ($messages.Count) { Note "[$n] messages: $($messages -join ' | ')" }
        $inserted = Show-Math (Read-Math $doc)
        $paragraph = Show-Chars $doc.Content.Text.TrimEnd([char]13)
        $path = Join-Path $work "case$n.docx"
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $stored = Show-Math (Read-Stored $path)
        Step "[$n] reopening"
        $doc = $script:HarnessWord.Documents.Open($path)
        $math = Read-Math $doc
        Note ("[{0}] {1}" -f $n, (Show-Chars $source))
        Note "  paragraph [$paragraph]"
        Note "  inserted  $inserted"
        Note "  stored    $stored"
        Note "  reopened  $(Show-Math $math)"
        Note "  read back [$(Read-Back $math $display)]"
        $omath = $doc.OMaths.Item(1).Range
        $selection = $script:HarnessWord.Selection
        $selection.SetRange($omath.Start, $omath.Start)
        $walk = @()
        $limit = $doc.Paragraphs.Item(1).Range.End - 1
        for ($i = 0; $i -lt 40 -and $selection.Start -lt $limit; $i++) {
            $walk += "$($selection.Start)"
            [void]$selection.MoveRight(1, 1)
        }
        $walk += "$($selection.Start)"
        Note "  equation range $($omath.Start)-$($omath.End); MoveRight positions: $($walk -join ' ')"
        $doc.Close([ref]0)
    }
}
finally { Stop-ConversionHarness; Step 'stopped'; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
$out | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'result-align-storage.txt') -Encoding UTF8
