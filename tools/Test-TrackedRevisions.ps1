<#
.SYNOPSIS
Probes how tracked revisions affect what the add-in reads and what its conversion does (GitHub issue #1).

.DESCRIPTION
For each revisions view (All Markup, Simple Markup, No Markup, Original) and each case, builds a new document in a
hidden Word, makes tracked revisions, and prints what Word reports for the text (Range.Text, Start/End,
Characters.Count, the revisions in the target and in the document). It then converts with the add-in's real code
(tools/ConversionHarness.ps1) and prints the messages, the text, the equations, the fields and the revisions
afterwards; whether one undo per conversion restores the document; and, after saving as .docx and reopening, the
document as reopened, after Reject All, after rejecting only the user's own revisions (the Coauthor cases make
earlier revisions by another author), and after Accept All.
The view is a window setting. The script reads the view Word starts with and sets it back before quitting, and
prints both.
Word must not be running. Message boxes the add-in shows are answered automatically and may flash on screen.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools/Test-TrackedRevisions.ps1 -Configuration Debug
powershell -ExecutionPolicy Bypass -File tools/Test-TrackedRevisions.ps1 -View 'All Markup' -Case Replaced-Caret
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$View = @(),
    [string[]]$Case = @()
)

. (Join-Path $PSScriptRoot 'ConversionHarness.ps1')

# Name = (RevisionsFilter.Markup, RevisionsFilter.View).
$views = [ordered]@{
    'All Markup'    = @(2, 0)
    'Simple Markup' = @(1, 0)
    'No Markup'     = @(0, 0)
    'Original'      = @(0, 1)
}

function Get-TextRange($doc, [string]$text) {
    $range = $doc.Content
    if (-not $range.Find.Execute($text)) { throw "'$text' not found" }
    return $range
}

# Replaces the document's content with one paragraph of WordprocessingML runs, which may carry w:ins / w:del by
# another author ($coauthor), so that the revisions of the conversion can be told from earlier ones.
$coauthor = 'Coauthor A'
function Set-Runs($doc, [string]$runs) {
    $w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    $package = '<?xml version="1.0" standalone="yes"?><pkg:package xmlns:pkg="http://schemas.microsoft.com/office/2006/xmlPackage">' +
        '<pkg:part pkg:name="/_rels/.rels" pkg:contentType="application/vnd.openxmlformats-package.relationships+xml"><pkg:xmlData>' +
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" ' +
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>' +
        '</Relationships></pkg:xmlData></pkg:part><pkg:part pkg:name="/word/document.xml" ' +
        'pkg:contentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"><pkg:xmlData>' +
        "<w:document xmlns:w=`"$w`"><w:body><w:p>$runs</w:p></w:body></w:document>" +
        '</pkg:xmlData></pkg:part></pkg:package>'
    $doc.Content.InsertXML($package)
    # InsertXML leaves the document's own empty paragraph after the inserted one.
    $last = $doc.Paragraphs($doc.Paragraphs.Count).Range
    if ($doc.Paragraphs.Count -gt 1 -and $last.Text -eq "`r") { $null = $doc.Range($last.Start - 1, $last.Start).Delete() }
}
function Get-Run([string]$text) { return "<w:r><w:t xml:space=`"preserve`">$text</w:t></w:r>" }
function Get-Deleted([string]$text) { return "<w:del w:id=`"1`" w:author=`"$coauthor`" w:date=`"2026-12-16T00:00:00Z`"><w:r><w:delText xml:space=`"preserve`">$text</w:delText></w:r></w:del>" }
function Get-Inserted([string]$text) { return "<w:ins w:id=`"2`" w:author=`"$coauthor`" w:date=`"2026-12-16T00:00:00Z`">$(Get-Run $text)</w:ins>" }

# Setup builds the document and its revisions; Targets are converted in order, each found after the previous
# conversion. Text is set before Track Changes is turned on, so that only the edits after it are tracked.
$cases = [ordered]@{
    # Track Changes on, no revisions anywhere.
    'TrackingOn-Clean'            = @{
        Setup   = { param($doc) $doc.Content.Text = 'x $a+b$ y'; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(2, 7) })
    }
    # A revision elsewhere in the document; the target has none. Track Changes on / off.
    'RevisionElsewhere-On'        = @{
        Setup   = { param($doc) $doc.Content.Text = 'x $a+b$ y z'; $doc.TrackRevisions = $true; $null = $doc.Range(10, 11).Delete() }
        Targets = @({ param($doc) $doc.Range(2, 7) })
    }
    'RevisionElsewhere-Off'       = @{
        Setup   = { param($doc) $doc.Content.Text = 'x $a+b$ y z'; $doc.TrackRevisions = $true; $null = $doc.Range(10, 11).Delete(); $doc.TrackRevisions = $false }
        Targets = @({ param($doc) $doc.Range(2, 7) })
    }
    # Issue #1: '$a$+b$' with the middle '$' deleted.
    'Deleted-Caret'               = @{
        Setup   = { param($doc) $doc.Content.Text = '$a$+b$'; $doc.TrackRevisions = $true; $null = $doc.Range(2, 3).Delete() }
        Targets = @({ param($doc) $doc.Range(2, 2) })
    }
    'Deleted-Selection'           = @{
        Setup   = { param($doc) $doc.Content.Text = '$a$+b$'; $doc.TrackRevisions = $true; $null = $doc.Range(2, 3).Delete() }
        Targets = @({ param($doc) $doc.Range(0, 6) })
    }
    # The deletion stays in the target, but Track Changes is off while converting.
    'Deleted-Selection-Off'       = @{
        Setup   = { param($doc) $doc.Content.Text = '$a$+b$'; $doc.TrackRevisions = $true; $null = $doc.Range(2, 3).Delete(); $doc.TrackRevisions = $false }
        Targets = @({ param($doc) $doc.Range(0, 6) })
    }
    # '$a$' with '+b' inserted before the closing '$'.
    'Inserted-Caret'              = @{
        Setup   = { param($doc) $doc.Content.Text = '$a$'; $doc.TrackRevisions = $true; $doc.Range(2, 2).InsertAfter('+b') }
        Targets = @({ param($doc) $doc.Range(2, 2) })
    }
    # '+' replaced by '-' in '$a+b$': both versions are valid LaTeX.
    'Replaced-Caret'              = @{
        Setup   = { param($doc) $doc.Content.Text = '$a+b$'; $doc.TrackRevisions = $true; $doc.Range(2, 3).Text = '-' }
        Targets = @({ param($doc) $doc.Range(2, 2) })
    }
    'Replaced-Selection'          = @{
        Setup   = { param($doc) $doc.Content.Text = '$a+b$'; $doc.TrackRevisions = $true; $doc.Range(2, 3).Text = '-' }
        Targets = @({ param($doc) $doc.Range(0, $doc.Content.End - 1) })
    }
    # A formatting revision only: 'a' made bold.
    'Formatted-Selection'         = @{
        Setup   = { param($doc) $doc.Content.Text = '$a+b$'; $doc.TrackRevisions = $true; $doc.Range(1, 2).Font.Bold = $true }
        Targets = @({ param($doc) $doc.Range(0, 5) })
    }
    # Display equation, '+c' deleted from '$$a+c+b$$'; the whole paragraph selected.
    'Display-Deleted'             = @{
        Setup   = { param($doc) $doc.Content.Text = '$$a+c+b$$'; $doc.TrackRevisions = $true; $null = $doc.Range(3, 5).Delete() }
        Targets = @({ param($doc) $doc.Paragraphs(1).Range })
    }
    # Revisions by another author: '+' replaced by '-' in '$a+b$', or the middle '$' deleted from '$a$+b$'.
    # Converted by the user with Track Changes on; afterwards only the user's revisions are rejected.
    'Coauthor-Replaced-Selection' = @{
        Setup   = { param($doc) Set-Runs $doc ((Get-Run '$a') + (Get-Deleted '+') + (Get-Inserted '-') + (Get-Run 'b$')); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, $doc.Content.End - 1) })
    }
    'Coauthor-Replaced-Caret'     = @{
        Setup   = { param($doc) Set-Runs $doc ((Get-Run '$a') + (Get-Deleted '+') + (Get-Inserted '-') + (Get-Run 'b$')); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(2, 2) })
    }
    'Coauthor-Deleted-Selection'  = @{
        Setup   = { param($doc) Set-Runs $doc ((Get-Run '$a') + (Get-Deleted '$') + (Get-Run '+b$')); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, $doc.Content.End - 1) })
    }
    # The same as Numbered-Reference-On without Track Changes, to compare with.
    'Numbered-Reference-Off'      = @{
        Setup   = { param($doc) $doc.Content.Text = "\begin{equation}\label{eq:x} a+b \end{equation}`rsee \ref{eq:x}." }
        Targets = @({ param($doc) $doc.Paragraphs(1).Range }, { param($doc) Get-TextRange $doc '\ref{eq:x}' })
    }
    # Numbered equation, then a reference to it, with Track Changes on and no earlier revisions.
    'Numbered-Reference-On'       = @{
        Setup   = { param($doc) $doc.Content.Text = "\begin{equation}\label{eq:x} a+b \end{equation}`rsee \ref{eq:x}."; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Paragraphs(1).Range }, { param($doc) Get-TextRange $doc '\ref{eq:x}' })
    }
}

function Get-Revisions($range) {
    return @($range.Revisions | ForEach-Object { "type $($_.Type)$(if ($_.Author -eq $coauthor) { ' by A' }) [$($_.Range.Start)-$($_.Range.End)] '$(Format-StoryText $_.Range.Text)'" })
}

function Get-Snapshot($doc) {
    $content = $doc.Content
    $fields = @($doc.Fields | ForEach-Object { "$($_.Type):'$(Format-StoryText $_.Result.Text)'" }) -join ' '
    return "text '$(Format-StoryText $content.Text)' [$($content.Start)-$($content.End)] chars $($content.Characters.Count) OMaths $($doc.OMaths.Count) fields [$fields] revisions [$((Get-Revisions $content) -join '; ')]"
}

function Set-View($doc, $setting) {
    $doc.ActiveWindow.View.RevisionsFilter.Markup = $setting[0]
    $doc.ActiveWindow.View.RevisionsFilter.View = $setting[1]
}

function Open-Copy([string]$saved, [string]$name, $setting) {
    $copy = Join-Path $script:workFolder $name
    Copy-Item $saved $copy -Force
    $reopened = $script:HarnessWord.Documents.Open([string]$copy)
    Set-View $reopened $setting
    return $reopened
}

$selectedViews = @($views.Keys | Where-Object { $View.Count -eq 0 -or $View -contains $_ })
$selectedCases = @($cases.Keys | Where-Object { $Case.Count -eq 0 -or $Case -contains $_ })
$script:workFolder = Join-Path ([IO.Path]::GetTempPath()) ("CorrectEqn-revisions-" + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory $script:workFolder

Start-ConversionHarness -Configuration $Configuration
try {
    $probe = $script:HarnessWord.Documents.Add()
    $start = @($probe.ActiveWindow.View.RevisionsFilter.Markup, $probe.ActiveWindow.View.RevisionsFilter.View)
    $probe.Close([ref]0)
    "Word starts with Markup $($start[0]), View $($start[1])"

    foreach ($viewName in $selectedViews) {
        $setting = $views[$viewName]
        foreach ($name in $selectedCases) {
            $definition = $cases[$name]
            $began = Get-Date
            "[$($began.ToString('HH:mm:ss'))] $viewName / $name"
            $doc = $script:HarnessWord.Documents.Add()
            Set-View $doc $setting
            & $definition.Setup $doc
            $before = Get-Snapshot $doc
            "  before: $before"
            $converted = 0
            foreach ($target in $definition.Targets) {
                $range = & $target $doc
                "  target [$($range.Start)-$($range.End)] text '$(Format-StoryText $range.Text)' chars $($range.Characters.Count) revisions in target $($range.Revisions.Count), in document $($doc.Revisions.Count), TrackRevisions $($doc.TrackRevisions)"
                $snapshot = Get-Snapshot $doc
                $messages = @(Invoke-Conversion $range | Where-Object { $_ })
                foreach ($message in $messages) { "  message: $(Format-StoryText $message)" }
                if ((Get-Snapshot $doc) -ne $snapshot) { $converted++ }
                "  after:  $(Get-Snapshot $doc)"
                $selection = $script:HarnessWord.Selection
                "  selection [$($selection.Start)-$($selection.End)]"
            }

            if ($converted -gt 0) {
                $after = Get-Snapshot $doc
                $null = $doc.Undo($converted)
                $undone = Get-Snapshot $doc
                "  $converted undo restores: $(if ($undone -eq $before) { 'True' } else { 'False -> ' + $undone })"
                $null = $doc.Redo($converted)
                if ((Get-Snapshot $doc) -ne $after) { "  redo differs: $(Get-Snapshot $doc)" }

                $saved = Join-Path $script:workFolder 'case.docx'
                $doc.SaveAs2([string]$saved, 16) # wdFormatXMLDocument
                $reopened = Open-Copy $saved 'reopened.docx' $setting
                $snapshot = Get-Snapshot $reopened
                "  reopened: $(if ($snapshot -eq $after) { 'same' } else { $snapshot })"
                $reopened.Revisions.RejectAll()
                "  reject all: $(Get-Snapshot $reopened)"
                $reopened.Close([ref]0)
                $reopened = Open-Copy $saved 'own-rejected.docx' $setting
                foreach ($revision in @($reopened.Revisions | Where-Object { $_.Author -ne $coauthor })) { $revision.Reject() }
                "  reject the user's own: $(Get-Snapshot $reopened)"
                $reopened.Close([ref]0)
                $reopened = Open-Copy $saved 'accepted.docx' $setting
                $reopened.Revisions.AcceptAll()
                "  accept all: $(Get-Snapshot $reopened)"
                $reopened.Close([ref]0)
            }
            $doc.Close([ref]0)
            "  ($([int]((Get-Date) - $began).TotalSeconds) s)"
        }
    }

    $restore = $script:HarnessWord.Documents.Add()
    Set-View $restore $start
    "View set back to Markup $($restore.ActiveWindow.View.RevisionsFilter.Markup), View $($restore.ActiveWindow.View.RevisionsFilter.View)"
    $restore.Close([ref]0)
}
finally {
    Stop-ConversionHarness
    Remove-Item -Recurse -Force $script:workFolder -ErrorAction SilentlyContinue
}
