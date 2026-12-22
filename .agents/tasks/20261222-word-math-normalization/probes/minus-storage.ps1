# Probe: where does a minus sign in math become U+002D? For each source, reports the code points of the m:t texts in
#  (a) OMath.Range.WordOpenXML right after insertion (what LatexEditorCommand.ReadEquation reads),
#  (b) word/document.xml after saving as .docx,
#  (c) OMath.Range.WordOpenXML after reopening.
# Sources: CorrectEqn conversions (the converter emits U+2212 for "-"), and Word's own build-up (OMaths.Add + BuildUp)
# of linear text typed with U+002D and with U+2212; also the other characters the writer refuses in m:t (*, ', ~) and
# the converter's replacements for them (U+2217, U+2032, U+2033, U+00A0). One document per case; progress-minus-storage.log has one line
# per step. Close Word first; build with -p:EnableTestAutomation=true.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$progress = Join-Path $PSScriptRoot 'progress-minus-storage.log'
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1}' -f (Get-Date), $what) }
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Show-Chars([string]$text) {
    ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or $_ -eq '-') { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join ' '
}
function Show-Texts($element) { (@($element.Descendants($m + 't')) | ForEach-Object { '[' + (Show-Chars $_.Value) + ']' }) -join ' ' }
function Read-Math($doc) { @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0] }
function Read-Stored([string]$path) {
    $shell = New-Object -ComObject Shell.Application
    $copy = $path + '.zip'; Copy-Item $path $copy
    $folder = $path + '.x'; $null = New-Item -ItemType Directory $folder
    $shell.Namespace($folder).CopyHere($shell.Namespace($copy).Items(), 0x14)
    $xml = [Xml.Linq.XElement]::Parse([IO.File]::ReadAllText((Join-Path $folder 'word\document.xml')))
    return @($xml.Descendants($m + 'oMath'))[0]
}
$minus = [string][char]0x2212
$cases = @(
    @('conversion', '$-1$'), @('conversion', '$a-b$'), @('conversion', '$x^{-1}$'), @('conversion', '$\pm 1$'),
    @('build-up', '-1'), @('build-up', 'a-b'), @('build-up', "${minus}1"), @('build-up', "a${minus}b"),
    @('conversion', '$a*b$'), @('conversion', "`$f'`$"), @('conversion', "`$f''`$"), @('conversion', '$a~b$'),
    @('build-up', 'a*b'), @('build-up', "a$([char]0x2217)b"), @('build-up', "f$([char]0x2032)"))
$work = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-minus-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory $work
Step 'start'
Start-ConversionHarness -Configuration $Configuration
Step 'harness started'
try {
    $n = 0
    foreach ($case in $cases) {
        $n++
        $doc = $script:HarnessWord.Documents.Add()
        $doc.Content.Text = "see $($case[1]) here"
        $range = $doc.Content; $null = $range.Find.Execute($case[1].Replace('^', '^^'))
        Step "$($case[0]) [$(Show-Chars $case[1])]"
        if ($case[0] -eq 'conversion') {
            $messages = Invoke-Conversion $range
            if ($messages) { Note "messages: $($messages -join ' | ')" }
        } else {
            $null = $doc.OMaths.Add($range)
            $doc.OMaths.Item(1).BuildUp()
        }
        $inserted = Show-Texts (Read-Math $doc)
        $path = Join-Path $work "case$n.docx"
        Step 'saving'
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $stored = Show-Texts (Read-Stored $path)
        Step 'reopening'
        $doc = $script:HarnessWord.Documents.Open($path)
        $reopened = Show-Texts (Read-Math $doc)
        $doc.Close([ref]0)
        Note ("{0} of [{1}] | after insertion {2} | stored {3} | reopened {4}" -f $case[0], (Show-Chars $case[1]), $inserted, $stored, $reopened)
    }
}
finally { Stop-ConversionHarness; Step 'stopped'; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot 'result-minus-storage.txt')
