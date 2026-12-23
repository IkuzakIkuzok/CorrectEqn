<#
.SYNOPSIS
Checks conversion with restricted editing, Read Mode and Track Changes in a hidden Word.
Close Word before running this script.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/Test-UnavailableDocuments.ps1 -Configuration Release
powershell -ExecutionPolicy Bypass -File tools/Test-UnavailableDocuments.ps1 -Case FormsProtected
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$source = 'see $x$ here'
$italicX = [char]::ConvertFromUtf32(0x1D465)
$unavailable = 'Conversion is not available while a comment is being written, in Read Mode, or in a document whose editing is restricted to filling in forms.'
$original = 'Track Changes is on and the Original view is shown, where the converted equation would not be visible. Switch to a view that shows the changes (for example Simple Markup) and convert again.'
$unexpected = 'CorrectEqn: An unexpected error occurred during conversion. / '
$cases = [ordered]@{
    Plain              = {}
    FormsProtected     = { $doc.Protect(2) }
    ReadMode           = { $view.ReadingLayout = $true }
    TrackingOn         = { $doc.TrackRevisions = $true }
    TrackingOnOriginal = { $doc.TrackRevisions = $true; $view.RevisionsFilter.View = 1 }
    CommentsProtected  = { $doc.Protect(1) }
}
if (-not $Case) { $Case = @($cases.Keys) }

$failed = 0
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($name in $Case) {
        Write-Output "== $name"
        $failures = @()
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $view = $doc.ActiveWindow.View
            $view.Type = 3 # wdPrintView
            $doc.TrackRevisions = $false
            $doc.Content.Text = $source
            $target = $doc.Range(4, 7)
            $target.Select()
            & $cases[$name]

            $before = $doc.Content.Text
            $messages = @(Invoke-Conversion $target | Where-Object { $_ })
            $after = $doc.Content.Text
            $maths = $doc.OMaths.Count
            $revisions = $doc.Revisions.Count
            Write-Output "  messages: $(if ($messages) { $messages -join ' | ' } else { '(none)' })"
            Write-Output "  before: [$(Format-StoryText $before)]"
            Write-Output "  after:  [$(Format-StoryText $after)] OMaths.Count $maths, Revisions.Count $revisions"

            if ($before -cne "$source`r") { $failures += 'unexpected initial text' }
            if ($name -in 'Plain', 'TrackingOn') {
                if ($messages.Count) { $failures += 'unexpected message' }
                if ($maths -ne 1) { $failures += "equations $maths, expected 1" }
                elseif ($doc.OMaths.Item(1).Type -ne 1) { $failures += 'equation is not inline' }
                if ($name -eq 'Plain') {
                    if ($after -cne "see $italicX here`r") { $failures += 'expected only the inline math italic x between see and here' }
                }
                else {
                    if ($revisions -le 0) { $failures += 'expected tracked revisions' }
                    if (-not $after.Contains('$x$')) { $failures += 'missing deleted LaTeX' }
                }
            }
            else {
                if ($after -cne $before) { $failures += 'text changed' }
                if ($messages.Count -ne 1) { $failures += "messages $($messages.Count), expected 1" }
                if ($name -eq 'CommentsProtected') {
                    foreach ($message in $messages) {
                        if (-not $message.StartsWith($unexpected) -or -not $message.Substring($unexpected.Length).Trim()) {
                            $failures += 'expected an unexpected error followed by the Word message'
                        }
                        if ($message.Contains($unavailable)) { $failures += 'unexpected ConversionUnavailable message' }
                    }
                }
                else {
                    $expected = if ($name -eq 'TrackingOnOriginal') { $original } else { $unavailable }
                    if ($messages.Count -eq 1 -and $messages[0] -cne "CorrectEqn: $expected") { $failures += "expected CorrectEqn: $expected" }
                    if ($maths -ne 0) { $failures += "equations $maths, expected 0" }
                    if ($name -in 'FormsProtected', 'ReadMode' -and $revisions -ne 0) { $failures += "revisions $revisions, expected 0" }
                }
            }
        }
        catch { $failures += "THROWN: $($_.Exception.Message)" }
        finally { Close-HarnessDocument $doc }
        foreach ($failure in $failures) { Write-Output "  FAIL: $failure" }
        $failed += $failures.Count
    }
}
finally { Stop-ConversionHarness }

Write-Output "== $($Case.Count) cases, $failed failures"
if ($failed) { exit 1 }
