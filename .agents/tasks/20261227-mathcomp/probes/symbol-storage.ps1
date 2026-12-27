# Probe: do the mathcomp symbols survive Word? For each source converted by the add-in (Invoke-Conversion), reports
# the code points and m:sty of every m:r in
#  (a) OMath.Range.WordOpenXML right after insertion, (b) word/document.xml after saving as .docx,
#  (c) OMath.Range.WordOpenXML after reopening, and (d) OmmlLatexWriter.Write of (c) (the editor's read-back).
# The sources write the symbols as characters (the converter keeps them; \mathrm gives m:sty p), since the commands
# do not exist yet. progress-symbol-storage.log has one line per step. Close Word first; build with
# -p:EnableTestAutomation=true.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$progress = Join-Path $PSScriptRoot 'progress-symbol-storage.log'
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
$ohm = [string][char]0x2126; $micro = [string][char]0xB5; $permille = [string][char]0x2030
$basis = [string][char]0x2031; $celsius = [string][char]0x2103; $degree = [string][char]0xB0
$cases = @("`$$ohm`$", "`$\mathrm{$ohm}`$", "`$$micro`$", "`$\mathrm{$micro}`$", "`$5$permille`$", "`$5$basis`$",
    "`$20$celsius`$", "`$90$degree`$", "`$R=5\,\mathrm{k$ohm}`$", "`$1\,\mathrm{$micro m}`$")
$work = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-mathcomp-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory $work
Step 'start'
Start-ConversionHarness -Configuration $Configuration
Step 'harness started'
try {
    $n = 0
    foreach ($source in $cases) {
        $n++
        $doc = $script:HarnessWord.Documents.Add()
        $doc.Content.Text = "see $source here"
        $range = $doc.Content; $null = $range.Find.Execute($source.Replace('^', '^^'))
        Step "conversion [$(Show-Chars $source)]"
        $messages = Invoke-Conversion $range
        if ($messages) { Note "messages: $($messages -join ' | ')" }
        $inserted = Show-Runs (Read-Math $doc)
        $path = Join-Path $work "case$n.docx"
        Step 'saving'
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $stored = Show-Runs (Read-Stored $path)
        Step 'reopening'
        $doc = $script:HarnessWord.Documents.Open($path)
        $math = Read-Math $doc
        $reopened = Show-Runs $math
        $latex = try { Show-Chars ([CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($math, [CorrectEqn.Core.MathMode]::Inline)) } catch { 'refused: ' + $_.Exception.InnerException.Message }
        $doc.Close([ref]0)
        Note ("[{0}] | inserted {1} | stored {2} | reopened {3} | read back [{4}]" -f (Show-Chars $source), $inserted, $stored, $reopened, $latex)
    }
}
finally { Stop-ConversionHarness; Step 'stopped'; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
$out | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'result-symbol-storage.txt') -Encoding UTF8
