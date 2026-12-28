# G2 of 20261228-align-ampersand (issue #37), on the implementation build: a copy of amp-storage.ps1 with the G2 cases,
# printing w:color of each run and any m:boxPr (shown as boxPr{...}); results in result-g2-storage.txt and
# progress-g2-storage.log. Build Release with -p:EnableTestAutomation=true first; close Word.
# Probe for 20261228-align-ampersand (issue #37): does Word take a literal & in an alignment row as an alignment point
# when it is in an m:box (candidate A: \& on the prototype build, prototype.diff) or a normal-text run (candidate B:
# \text{&})? \probeplainamp is the plain run that main writes for \&; the rows without & are the reference. For each
# source converted by the add-in (Invoke-Conversion), reports the structure of the math (m:r text with m:sty or nor,
# m:box, m:eqArr rows) in
#  (a) OMath.Range.WordOpenXML right after insertion, (b) word/document.xml after saving as .docx,
#  (c) OMath.Range.WordOpenXML after reopening, and (d) OmmlLatexWriter.Write of (c) (main's read-back),
# and the paragraph text after the add-in's restore. progress-g2-storage.log has one line per step. Close Word
# first; build the prototype with -p:EnableTestAutomation=true.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$w = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/wordprocessingml/2006/main')
$progress = Join-Path $PSScriptRoot 'progress-g2-storage.log'
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1}' -f (Get-Date), $what) }
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Show-Chars([string]$text) {
    ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join ''
}
function Show-Item($node) {
    switch ($node.Name.LocalName) {
        'r' {
            $props = @()
            if (@($node.Descendants($m + 'nor')).Count) { $props += 'nor' }
            $sty = @($node.Descendants($m + 'sty'))[0]
            if ($sty) { $props += 'sty=' + @($sty.Attributes())[0].Value }
            $color = @($node.Descendants($w + 'color'))[0]
            if ($color) { $props += 'color=' + @($color.Attributes())[0].Value }
            $text = (@($node.Descendants($m + 't')) | ForEach-Object { $_.Value }) -join ''
            return '[' + (Show-Chars $text) + $(if ($props) { ' ' + ($props -join ' ') } else { '' }) + ']'
        }
        { $_ -in 'rPr', 'ctrlPr', 'eqArrPr', 'mPr', 'dPr', 'sSubPr', 'argPr' } { return '' }
        default {
            $inner = (@($node.Elements()) | ForEach-Object { Show-Item $_ } | Where-Object { $_ }) -join ' '
            if ($_ -eq 'e') { return '(' + $inner + ')' }
            return $_ + '{' + $inner + '}'
        }
    }
}
function Show-Runs($element) { (@($element.Elements()) | ForEach-Object { Show-Item $_ } | Where-Object { $_ }) -join ' ' }
function Read-Math($doc) { @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0] }
function Read-Stored([string]$path) {
    $shell = New-Object -ComObject Shell.Application
    $copy = $path + '.zip'; Copy-Item $path $copy
    $folder = $path + '.x'; $null = New-Item -ItemType Directory $folder
    $shell.Namespace($folder).CopyHere($shell.Namespace($copy).Items(), 0x14)
    $xml = [Xml.Linq.XElement]::Parse([IO.File]::ReadAllText((Join-Path $folder 'word\document.xml')))
    return @($xml.Descendants($m + 'oMath'))[0]
}
$cases = @("`$`$\begin{aligned}\mathrm{a\&b}&=c\\dd&=e\end{aligned}`$`$", "`$`$\begin{aligned}\textcolor{red}{a\&b}&=c\\dd&=e\end{aligned}`$`$", "`$`$\begin{aligned}\&:=b&=c\\dd&=e\end{aligned}`$`$", "`$\begin{aligned}a\&b&=c\\dd&=e\end{aligned}`$")
$work = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-align-ampersand-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory $work
Step 'start'
Start-ConversionHarness -Configuration $Configuration
Step 'harness started'
try {
    $n = 0
    foreach ($source in $cases) {
        $n++
        $doc = $script:HarnessWord.Documents.Add()
        $doc.Content.Text = $(if ($source.StartsWith("`$`$")) { $source } else { "see $source here" })
        $range = $doc.Content; $null = $range.Find.Execute($source.Replace('^', '^^'))
        Step "conversion [$(Show-Chars $source)]"
        $messages = Invoke-Conversion $range
        if ($messages) { Note "messages: $($messages -join ' | ')" }
        $insertedMath = Read-Math $doc
        $inserted = (Show-Runs $insertedMath)
        $paragraph = Show-Chars $doc.Content.Text.TrimEnd([char]13)
        $path = Join-Path $work "case$n.docx"
        Step 'saving'
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $storedMath = Read-Stored $path
        $stored = (Show-Runs $storedMath)
        Step 'reopening'
        $doc = $script:HarnessWord.Documents.Open($path)
        $math = Read-Math $doc
        $reopened = (Show-Runs $math)
        $latex = try { Show-Chars ([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $(if ($source.StartsWith('$$')) { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }))) } catch { 'refused: ' + $_.Exception.InnerException.Message }
        $doc.Close([ref]0)
        Note ("[{0}] | paragraph [{5}] | inserted {1} | stored {2} | reopened {3} | read back [{4}]" -f (Show-Chars $source), $inserted, $stored, $reopened, $latex, $paragraph)
    }
}
finally { Stop-ConversionHarness; Step 'stopped'; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
$out | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'result-g2-storage.txt') -Encoding UTF8
