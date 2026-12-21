# Times what renaming an equation label would cost, in a hidden Word: scanning every story for the references to
# a label, rewriting their field codes, updating them, renaming the bookmark, and undoing it. Close Word first, and
# build the add-in with -p:EnableTestAutomation=true. The timed work runs inside Word through the test automation
# entry (tools/probes/ReferenceCostProbe.cs), as the add-in's own code would.
#
# Each try builds a fresh document with two numbered equations (labels eq:target and eq:other) and -Count references
# to each (written as WordprocessingML with their results and inserted with InsertXML), either all in the main text (Layout main) or spread over the main text, ten footnotes, ten comments, the
# primary header and a text box (Layout spread). It then renames eq:target with one of the variants:
#   each     every rewritten field is updated on its own
#   story    the codes are rewritten, then Fields.Update runs once per story that holds one
#   tracked  as each, with Track Changes on
#   none     the codes are rewritten without updating any field (the number a reference shows does not change)
# and undoes the rename in one step. For none it then renames again and updates every field of every story, to
# check that the references still show their number. With -State reopened the document is saved, closed and opened
# again after it is built, before the scan. One line per phase goes to the log as soon as it ends.
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [int[]]$Count = @(0, 100, 1000, 3000),
    [ValidateSet('main', 'spread')][string[]]$Layout = @('main', 'spread'),
    [ValidateSet('each', 'story', 'tracked', 'none')][string[]]$Variant = @('each', 'story', 'tracked', 'none'),
    [ValidateSet('fresh', 'reopened')][string[]]$State = @('fresh'),
    [string]$Log,
    # Larger counts of a layout and variant are skipped once one of its phases takes longer than this.
    [double]$StopAfterSeconds = 120
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$target = 'CEq_eq_ctarget'
$other = 'CEq_eq_cother'
$renamed = 'CEq_eq_crenamed'

if (-not $Log) { $Log = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqn-reference-cost.log' }
function Write-Line([string]$text) {
    $line = "$(Get-Date -Format HH:mm:ss) $text"
    Write-Host $line
    Add-Content -LiteralPath $Log -Value $line
}
"Log: $Log"
Set-Content -LiteralPath $Log -Value "# $(Get-Date -Format s) $Configuration counts=$($Count -join ',')"

function Invoke-Probe([string]$Method, [object[]]$Arguments) {
    return $script:HarnessAutomation.Run($script:ProbePath, 'CorrectEqnProbe.ReferenceCost', $Method, $Arguments)
}

# Converts the paragraph that starts with the given LaTeX; returns the messages the conversion showed.
function Convert-Paragraph($doc, [string]$latex) {
    $paragraph = @($doc.Paragraphs | Where-Object { $_.Range.Text.StartsWith($latex) })[0]
    $range = $doc.Range($paragraph.Range.Start, $paragraph.Range.End - 1)
    return @(Invoke-Conversion $range | Where-Object { $_ })
}

Start-ConversionHarness -Configuration $Configuration
$saved = Join-Path $env:TEMP ('CorrectEqnReferenceCost-' + [guid]::NewGuid().ToString('N') + '.docx')
try {
    Add-Type -AssemblyName office
    $interop = [Microsoft.Office.Interop.Word.Document].Assembly.Location
    $office = [Microsoft.Office.Core.MsoTriState].Assembly.Location
    $script:ProbePath = Join-Path $env:TEMP ('CorrectEqnProbe-' + [guid]::NewGuid().ToString('N') + '.dll')
    Add-Type -Path (Join-Path $PSScriptRoot 'ReferenceCostProbe.cs') -ReferencedAssemblies $interop, $office -OutputAssembly $script:ProbePath

    foreach ($stateName in $State) {
        foreach ($layoutName in $Layout) {
            foreach ($variantName in $Variant) {
                foreach ($n in $Count) {
                    $label = "[$stateName/$layoutName/$variantName] refs=$n"
                    $doc = $script:HarnessWord.Documents.Add()
                    $slow = $false
                    try {
                        $doc.Content.Text = "\begin{equation}x\label{eq:target}\end{equation}`r\begin{equation}y\label{eq:other}\end{equation}"
                        $messages = @(Convert-Paragraph $doc '\begin{equation}x') + @(Convert-Paragraph $doc '\begin{equation}y')
                        if ($messages.Count) { Write-Line "$label FAIL setup: $($messages -join ' | ')"; continue }

                        $parts = (Invoke-Probe 'Build' @($doc, $layoutName, $n, $target, $other)) -split '\|', 2
                        Write-Line "$label build $($parts[0]) ms, first code: $($parts[1])"
                        if ($stateName -eq 'reopened') {
                            $watch = [Diagnostics.Stopwatch]::StartNew()
                            $doc.SaveAs2([string]$saved, 16) # wdFormatDocumentDefault
                            $doc.Close([ref]0)
                            $doc = $script:HarnessWord.Documents.Open([string]$saved)
                            Write-Line "$label saved and reopened $($watch.ElapsedMilliseconds) ms"
                        }
                        $parts = (Invoke-Probe 'Scan' @($doc, $target)) -split '\|'
                        Write-Line "$label scan $($parts[0]) ms, found $($parts[1]) of $($parts[2]) fields"
                        if ([double]$parts[0] / 1000 -gt $StopAfterSeconds) { $slow = $true }

                        $mode = if ($variantName -eq 'story' -or $variantName -eq 'none') { $variantName } else { 'each' }
                        $result = Invoke-Probe 'Rename' @($doc, $target, $renamed, $mode, ($variantName -eq 'tracked'))
                        Write-Line "$label rename $result"
                        if ($result -match 'total=(\d+)' -and [double]$Matches[1] / 1000 -gt $StopAfterSeconds) { $slow = $true }

                        $parts = (Invoke-Probe 'Undo' @($doc, $target, $renamed)) -split '\|'
                        $left = if ($parts[3]) { ", still renamed in story types $($parts[3])" } else { '' }
                        Write-Line "$label undo $($parts[0]) ms, references back $($parts[1]), old bookmark $($parts[2])$left"
                        if ($variantName -eq 'none') {
                            $result = Invoke-Probe 'Rename' @($doc, $target, $renamed, 'none', $false)
                            Write-Line "$label rename again $result"
                            $parts = (Invoke-Probe 'UpdateAndCheck' @($doc, $renamed)) -split '\|'
                            Write-Line "$label full update $($parts[0]) ms, $($parts[1]) references show $($parts[2])"
                        }
                    }
                    catch {
                        $exception = if ($_.Exception.InnerException) { $_.Exception.InnerException } else { $_.Exception }
                        Write-Line "$label ERROR $($exception.Message)"
                    }
                    finally { $doc.Close([ref]0) }
                    if ($slow) { Write-Line "[$stateName/$layoutName/$variantName] larger counts skipped (over $StopAfterSeconds s)"; break }
                }
            }
        }
    }
}
finally {
    Stop-ConversionHarness
    if ($script:ProbePath) { Remove-Item -LiteralPath $script:ProbePath -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $saved -ErrorAction SilentlyContinue
}
