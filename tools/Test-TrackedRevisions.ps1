<#
.SYNOPSIS
Probes how tracked revisions affect what the add-in reads and what its conversion does (GitHub issue #1).

.DESCRIPTION
For each markup display mode (All Markup, Simple Markup, No Markup) and each case, builds a new document in a hidden
Word, makes tracked revisions, and prints what Word reports for the text (Range.Text, Start/End, Characters.Count),
then converts with the add-in's real code (tools/ConversionHarness.ps1) and prints the messages, the text, the
equations and the revisions afterwards.
The markup mode is a window setting. The script reads the mode Word starts with and sets it back before quitting,
and prints both, so a change that leaks into the user's Word can be seen.
Word must not be running. Message boxes the add-in shows are answered automatically and may flash on screen.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/Test-TrackedRevisions.ps1 -Configuration Debug
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release'
)

. (Join-Path $PSScriptRoot 'ConversionHarness.ps1')

$modes = [ordered]@{ 'All Markup' = 2; 'Simple Markup' = 1; 'No Markup' = 0 }

# Each case builds its revisions in $doc (track changes on) and returns the range to convert.
$cases = [ordered]@{
    # Issue #1: '$a$+b$' with the middle '$' deleted; caret right after 'a'.
    'DeletedDelimiter-Caret'     = {
        param($doc)
        $doc.Content.Text = '$a$+b$'
        $doc.TrackRevisions = $true
        $doc.Range(2, 3).Delete() | Out-Null
        $doc.Range(2, 2)
    }
    # The same text, whole visible '$a+b$' selected.
    'DeletedDelimiter-Selection' = {
        param($doc)
        $doc.Content.Text = '$a$+b$'
        $doc.TrackRevisions = $true
        $doc.Range(2, 3).Delete() | Out-Null
        $doc.Range(0, 6)
    }
    # '$a$' with '+b' inserted (tracked) before the closing '$'; caret right after 'a'.
    'InsertedText-Caret'         = {
        param($doc)
        $doc.Content.Text = '$a$'
        $doc.TrackRevisions = $true
        $doc.Range(2, 2).InsertAfter('+b')
        $doc.Range(2, 2)
    }
    # No earlier revisions; track changes on while converting '$a+b$' (selected).
    'TrackingOnly-Selection'     = {
        param($doc)
        $doc.Content.Text = 'x $a+b$ y'
        $doc.TrackRevisions = $true
        $doc.Range(2, 7)
    }
}

function Write-Revisions($doc) {
    foreach ($revision in @($doc.Revisions)) {
        "    revision type $($revision.Type) [$($revision.Range.Start)-$($revision.Range.End)] '$(Format-StoryText $revision.Range.Text)'"
    }
}

function Write-State($label, $doc) {
    $content = $doc.Content
    "  $label"
    "    Content [$($content.Start)-$($content.End)] chars $($content.Characters.Count) text '$(Format-StoryText $content.Text)'"
    "    Range(0,End-1).Text '$(Format-StoryText $doc.Range(0, $content.End - 1).Text)'  OMaths $($doc.OMaths.Count)  Revisions $($doc.Revisions.Count)"
    Write-Revisions $doc
}

Start-ConversionHarness -Configuration $Configuration
try {
    $probe = $script:HarnessWord.Documents.Add()
    $startMarkup = $probe.ActiveWindow.View.RevisionsFilter.Markup
    $startView = $probe.ActiveWindow.View.RevisionsFilter.View
    $probe.Close([ref]0)
    "Word starts with Markup $startMarkup, View $startView"

    foreach ($mode in $modes.Keys) {
        foreach ($name in $cases.Keys) {
            "[$(Get-Date -Format HH:mm:ss)] $mode / $name"
            $doc = $script:HarnessWord.Documents.Add()
            $doc.ActiveWindow.View.RevisionsFilter.Markup = $modes[$mode]
            $range = & $cases[$name] $doc
            $rangeText = $range.Text
            "  target [$($range.Start)-$($range.End)] text '$(Format-StoryText $rangeText)'"
            Write-State 'before' $doc
            $messages = Invoke-Conversion $range
            foreach ($message in $messages) { "  message: $(Format-StoryText $message)" }
            Write-State 'after' $doc
            $selection = $script:HarnessWord.Selection
            "    selection [$($selection.Start)-$($selection.End)]  TrackRevisions $($doc.TrackRevisions)"
            $doc.Close([ref]0)
        }
    }

    $restore = $script:HarnessWord.Documents.Add()
    $restore.ActiveWindow.View.RevisionsFilter.Markup = $startMarkup
    $restore.ActiveWindow.View.RevisionsFilter.View = $startView
    "Markup set back to $($restore.ActiveWindow.View.RevisionsFilter.Markup), View $($restore.ActiveWindow.View.RevisionsFilter.View)"
    $restore.Close([ref]0)
}
finally {
    Stop-ConversionHarness
}
