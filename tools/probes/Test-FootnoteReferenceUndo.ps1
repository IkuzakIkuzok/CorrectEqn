# Checks whether one undo step restores the references in footnotes after renaming a label, in a hidden Word.
# Close Word first, and build the add-in with -p:EnableTestAutomation=true. Uses tools/probes/ReferenceCostProbe.cs.
#
# Each case builds a document with two numbered equations (eq:target, eq:other) and -Notes footnotes, each ending
# in -PerNote references alternating between the two labels, added by one of:
#   xml    one InsertXML per footnote, results in place
#   add    Fields.Add, then the exact code and Field.Update() (the add-in's way)
#   addin  typed as \ref{...} in the footnote and converted by the add-in itself
# optionally saves, closes and reopens the document, renames eq:target (rewriting the codes, with or without updating
# each field, in one custom undo record), undoes once, and lists the fields that still refer to the new name.
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [int]$Notes = 10,
    [int]$PerNote = 6,
    [ValidateSet('xml', 'add', 'addin')][string[]]$Source = @('xml', 'add', 'addin'),
    [ValidateSet('none', 'each')][string[]]$Mode = @('none', 'each'),
    [ValidateSet('fresh', 'reopened')][string[]]$State = @('fresh', 'reopened'),
    [string]$Log
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$target = 'CEq_eq_ctarget'
$other = 'CEq_eq_cother'
$renamed = 'CEq_eq_crenamed'

if (-not $Log) { $Log = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqn-footnote-undo.log' }
function Write-Line([string]$text) {
    $line = "$(Get-Date -Format HH:mm:ss) $text"
    Write-Host $line
    Add-Content -LiteralPath $Log -Value $line
}
"Log: $Log"
Set-Content -LiteralPath $Log -Value "# $(Get-Date -Format s) $Configuration notes=$Notes perNote=$PerNote"

function Invoke-Probe([string]$Method, [object[]]$Arguments) {
    return $script:HarnessAutomation.Run($script:ProbePath, 'CorrectEqnProbe.ReferenceCost', $Method, $Arguments)
}

function Convert-Paragraph($doc, [string]$latex) {
    $paragraph = @($doc.Paragraphs | Where-Object { $_.Range.Text.StartsWith($latex) })[0]
    $range = $doc.Range($paragraph.Range.Start, $paragraph.Range.End - 1)
    return @(Invoke-Conversion $range | Where-Object { $_ })
}

# Types each reference at the end of each footnote and converts it with the add-in.
function Add-ConvertedReferences($doc) {
    $messages = @()
    for ($n = 1; $n -le $doc.Footnotes.Count; $n++) {
        for ($i = 0; $i -lt $PerNote; $i++) {
            $note = $doc.Footnotes.Item($n).Range
            $end = $note.End
            if ($note.Characters.Last.Text -eq "`r") { $end-- }
            $at = $note.Duplicate
            $at.SetRange($end, $end)
            $at.InsertAfter(' see ')
            $at.Collapse(0)
            $latex = if ($i % 2 -eq 0) { '\ref{eq:target}' } else { '\ref{eq:other}' }
            $at.InsertAfter($latex)
            $messages += @(Invoke-Conversion $at | Where-Object { $_ })
        }
    }
    return $messages
}

Start-ConversionHarness -Configuration $Configuration
$saved = Join-Path $env:TEMP ('CorrectEqnFootnoteUndo-' + [guid]::NewGuid().ToString('N') + '.docx')
try {
    Add-Type -AssemblyName office
    $interop = [Microsoft.Office.Interop.Word.Document].Assembly.Location
    $office = [Microsoft.Office.Core.MsoTriState].Assembly.Location
    $script:ProbePath = Join-Path $env:TEMP ('CorrectEqnProbe-' + [guid]::NewGuid().ToString('N') + '.dll')
    Add-Type -Path (Join-Path $PSScriptRoot 'ReferenceCostProbe.cs') -ReferencedAssemblies $interop, $office -OutputAssembly $script:ProbePath

    foreach ($sourceName in $Source) {
        foreach ($stateName in $State) {
            foreach ($modeName in $Mode) {
                $label = "[$sourceName/$stateName/$modeName]"
                $doc = $script:HarnessWord.Documents.Add()
                try {
                    $doc.Content.Text = "\begin{equation}x\label{eq:target}\end{equation}`r\begin{equation}y\label{eq:other}\end{equation}"
                    $messages = @(Convert-Paragraph $doc '\begin{equation}x') + @(Convert-Paragraph $doc '\begin{equation}y')
                    [void](Invoke-Probe 'Footnotes' @($doc, $Notes))
                    if ($sourceName -eq 'addin') { $messages += Add-ConvertedReferences $doc }
                    else { [void](Invoke-Probe 'FootnoteReferences' @($doc, $sourceName, $PerNote, $target, $other)) }
                    if ($messages.Count) { Write-Line "$label FAIL setup: $($messages -join ' | ')"; continue }
                    if ($stateName -eq 'reopened') {
                        $doc.SaveAs2([string]$saved, 16) # wdFormatDocumentDefault
                        $doc.Close([ref]0)
                        $doc = $script:HarnessWord.Documents.Open([string]$saved)
                    }
                    $parts = (Invoke-Probe 'Scan' @($doc, $target)) -split '\|'
                    $expected = [int]$parts[1]
                    $result = Invoke-Probe 'Rename' @($doc, $target, $renamed, $modeName, $false)
                    $check = if ($result -match 'check=(\S+)') { $Matches[1] } else { '?' }
                    $undo = (Invoke-Probe 'Undo' @($doc, $target, $renamed)) -split '\|'
                    $left = Invoke-Probe 'FieldsReferring' @($doc, $renamed)
                    $verdict = if ([int]$undo[1] -eq $expected -and -not $left -and $undo[2] -eq 'True') { 'PASS' } else { 'FAIL' }
                    Write-Line "$label $verdict references $expected, renamed $check, back after undo $($undo[1]), old bookmark $($undo[2]), still renamed: $(if ($left) { $left } else { 'none' })"
                }
                catch {
                    $exception = if ($_.Exception.InnerException) { $_.Exception.InnerException } else { $_.Exception }
                    Write-Line "$label ERROR $($exception.Message)"
                }
                finally { $doc.Close([ref]0) }
            }
        }
    }
}
finally {
    Stop-ConversionHarness
    if ($script:ProbePath) { Remove-Item -LiteralPath $script:ProbePath -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $saved -ErrorAction SilentlyContinue
}
