# Probe (build with -p:EnableTestAutomation=true; close Word first): does the space after an inline equation survive
# its insertion? Inserts each source as $...$ between the two spaces of "see  here" (caret at 4), through the editor's
# insertion (InsertFromEditor, no macros) and through the harness's conversion of the selected $...$ in "see $...$ here", and prints the
# paragraph's text with spaces shown as '_' and the m:t code points.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string]$ResultFile = 'result-trailing-space.txt')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Show([string]$s) { ($s.ToCharArray() | ForEach-Object { if ($_ -eq ' ') { '_' } elseif ([int]$_ -gt 126) { '<U+{0:X4}>' -f [int]$_ } else { [string]$_ } }) -join '' }
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $ctor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $insert = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    foreach ($source in 'a', "a'", "f'", "a''", "a'''", "a'b", 'a^{\prime}', "x^{-1}+a*b+f'", 'a-', 'a*', 'a,', 'f^{2}') {
        foreach ($how in 'editor', 'conversion') {
            $doc = $script:HarnessWord.Documents.Add()
            try {
                if ($how -eq 'editor') {
                    $doc.Content.Text = "see  here`rend"; $doc.Range(4, 4).Select()
                    $null = [CorrectEqnHarness.DialogWatcher]::Take()
                    $result = $insert.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, "`$$source`$", $false, $ctor.Invoke(@($false, [CorrectEqn.Core.Latex.LatexMacros]::Empty))))
                } else {
                    $doc.Content.Text = "see `$$source`$ here`rend"
                    $result = (@(Invoke-Conversion $doc.Range(4, 6 + $source.Length)) -join ' / ')
                }
                $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(3000)
                $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
                $texts = if ($doc.OMaths.Count) { (@([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 't')) | ForEach-Object { Show $_.Value }) -join '|' } else { '-' }
                Note "$how [$source] | result $result | messages [$($messages -join ' / ')] | paragraph [$(Show $doc.Paragraphs.Item(1).Range.Text.TrimEnd("`r"))] | m:t [$texts]"
            }
            finally { $doc.Close([ref]0) }
        }
    }
}
finally { Stop-ConversionHarness }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
