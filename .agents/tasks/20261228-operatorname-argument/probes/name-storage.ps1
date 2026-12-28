# Probe for 20261228-operatorname-argument: do operator names holding the characters the new reading produces
# (U+0020, U+00A0, U+2002, U+2003, U+2004, U+205F, U+005C, Greek letters, - * ' . / :) survive Word? main keeps the
# argument of \operatorname as text, so the sources type these characters directly. For each source converted by the
# add-in (Invoke-Conversion), reports the code points and m:sty of every m:r and the text of every m:fName in
#  (a) OMath.Range.WordOpenXML right after insertion, (b) word/document.xml after saving as .docx,
#  (c) OMath.Range.WordOpenXML after reopening, and (d) OmmlLatexWriter.Write of (c) (main's read-back),
# and the paragraph text after the add-in's restore. progress-name-storage.log has one line per step. Close Word
# first; build with -p:EnableTestAutomation=true.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$progress = Join-Path $PSScriptRoot 'progress-name-storage.log'
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1}' -f (Get-Date), $what) }
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Show-Chars([string]$text) {
    ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126) { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join ''
}
function Show-Runs($element) {
    (@($element.Descendants($m + 'r')) | ForEach-Object {
        $sty = @($_.Descendants($m + 'sty'))[0]
        $text = (@($_.Descendants($m + 't')) | ForEach-Object { $_.Value }) -join ''
        '[' + (Show-Chars $text) + $(if ($sty) { ' sty=' + @($sty.Attributes())[0].Value } else { '' }) + ']'
    }) -join ' '
}
function Read-Math($doc) { @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0] }
function Read-Stored([string]$path) {
    $shell = New-Object -ComObject Shell.Application
    $copy = $path + '.zip'; Copy-Item $path $copy
    $folder = $path + '.x'; $null = New-Item -ItemType Directory $folder
    $shell.Namespace($folder).CopyHere($shell.Namespace($copy).Items(), 0x14)
    $xml = [Xml.Linq.XElement]::Parse([IO.File]::ReadAllText((Join-Path $folder 'word\document.xml')))
    return @($xml.Descendants($m + 'oMath'))[0]
}
$nb = [string][char]0x00A0; $en = [string][char]0x2002; $em = [string][char]0x2003; $thick = [string][char]0x2004; $med = [string][char]0x205F
$alpha = [string][char]0x03B1; $delta = [string][char]0x0394
$cases = @("`$\operatorname{a b}x`$", "`$\operatorname{a${nb}b${en}c${em}d${thick}e${med}f}x`$", "`$\operatorname{a\b}x`$",
    "`$\operatorname{${alpha}${delta}-*'./:}x`$", "`$`$\operatorname*{arg${em}max${nb}y}_{x}f`$`$")
function Show-Names($element) { (@($element.Descendants($m + 'fName')) | ForEach-Object { '{' + (Show-Chars ((@($_.Descendants($m + 't')) | ForEach-Object { $_.Value }) -join '')) + '}' }) -join ' ' }
$work = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-operatorname-argument-' + [guid]::NewGuid().ToString('N'))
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
        $inserted = (Show-Runs $insertedMath) + ' names ' + (Show-Names $insertedMath)
        $paragraph = Show-Chars $doc.Content.Text.TrimEnd([char]13)
        $path = Join-Path $work "case$n.docx"
        Step 'saving'
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $storedMath = Read-Stored $path
        $stored = (Show-Runs $storedMath) + ' names ' + (Show-Names $storedMath)
        Step 'reopening'
        $doc = $script:HarnessWord.Documents.Open($path)
        $math = Read-Math $doc
        $reopened = (Show-Runs $math) + ' names ' + (Show-Names $math)
        $latex = try { Show-Chars ([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, $(if ($source.StartsWith('$$')) { [CorrectEqn.Core.MathMode]::Display } else { [CorrectEqn.Core.MathMode]::Inline }))) } catch { 'refused: ' + $_.Exception.InnerException.Message }
        $doc.Close([ref]0)
        Note ("[{0}] | paragraph [{5}] | inserted {1} | stored {2} | reopened {3} | read back [{4}]" -f (Show-Chars $source), $inserted, $stored, $reopened, $latex, $paragraph)
    }
}
finally { Stop-ConversionHarness; Step 'stopped'; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
$out | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'result-name-storage.txt') -Encoding UTF8
