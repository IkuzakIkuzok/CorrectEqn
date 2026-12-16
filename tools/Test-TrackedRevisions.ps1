<#
.SYNOPSIS
Probes how tracked revisions affect what the add-in reads and what its conversion does (GitHub issue #1).

.DESCRIPTION
For each revisions view (All Markup, Simple Markup, No Markup, Original) and each case, builds a new document in a
hidden Word, makes tracked revisions, and prints what Word reports for the text (Range.Text, Start/End,
Characters.Count, the revisions in the target and in the document). It then converts with the add-in's real code
(tools/ConversionHarness.ps1) and prints the messages, the text, the equations, the fields and the revisions
afterwards; whether one undo per conversion restores the document; and, after saving as .docx and reopening, the
document as reopened, after Reject All, after rejecting only the revisions made by the conversion (told by
their date: the cases' earlier revisions, by another author or by the user, are dated 2026-01-01), and after Accept All.
With -Replace Pieces, the add-in's replacement is not used: the visible LaTeX is converted in a scratch document, and
in the case's document each part of the target outside earlier deletions is deleted, the first by inserting the
equation over it, in one custom undo record (a candidate way to keep earlier deletions apart).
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
    [string[]]$Case = @(),
    [ValidateSet('AddIn', 'Pieces')][string]$Replace = 'AddIn',
    # After the conversions, type Z at the selection, then press Backspace twice, printing the document after each.
    [switch]$Edit,
    # After rejecting the conversion's revisions, convert the targets again.
    [switch]$Again
)

. (Join-Path $PSScriptRoot 'ConversionHarness.ps1')

# Name = (RevisionsFilter.Markup, RevisionsFilter.View).
$views = [ordered]@{
    'All Markup'    = @(2, 0)
    'Simple Markup' = @(1, 0)
    'No Markup'     = @(0, 0)
    'Original'      = @(0, 1)
}

# From the first occurrence of $start to the next $end, inclusive.
function Get-Span($doc, [string]$start, [string]$end) {
    $range = Get-TextRange $doc $start
    $rest = $doc.Range($range.End, $doc.Content.End)
    if (-not $rest.Find.Execute($end)) { throw "'$end' not found" }
    return $doc.Range($range.Start, $rest.End)
}

function Get-TextRange($doc, [string]$text) {
    $range = $doc.Content
    if (-not $range.Find.Execute($text)) { throw "'$text' not found" }
    return $range
}

# Replaces the document's content with one paragraph of WordprocessingML runs, which may carry w:ins / w:del by
# another author ($coauthor), so that the revisions of the conversion can be told from earlier ones.
$coauthor = 'Coauthor A'
# Author of the revisions the helpers write: $coauthor, or Word's user name for earlier revisions of the user's own.
$script:earlierAuthor = $coauthor
$script:earlierDate = '2026-01-01T00:00:00Z'
function Set-Runs($doc, [string]$runs) { Set-Body $doc "<w:p>$runs</w:p>" }
function Set-Body($doc, [string]$body) {
    $w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    $package = '<?xml version="1.0" standalone="yes"?><pkg:package xmlns:pkg="http://schemas.microsoft.com/office/2006/xmlPackage">' +
        '<pkg:part pkg:name="/_rels/.rels" pkg:contentType="application/vnd.openxmlformats-package.relationships+xml"><pkg:xmlData>' +
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" ' +
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>' +
        '</Relationships></pkg:xmlData></pkg:part><pkg:part pkg:name="/word/document.xml" ' +
        'pkg:contentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"><pkg:xmlData>' +
        "<w:document xmlns:w=`"$w`"><w:body>$body</w:body></w:document>" +
        '</pkg:xmlData></pkg:part></pkg:package>'
    $doc.Content.InsertXML($package)
    # InsertXML leaves the document's own empty paragraph after the inserted one.
    $last = $doc.Paragraphs($doc.Paragraphs.Count).Range
    if ($doc.Paragraphs.Count -gt 1 -and $last.Text -eq "`r") { $null = $doc.Range($last.Start - 1, $last.Start).Delete() }
}
function Get-Move([string]$kind, [string]$text, [int]$id) {
    $attributes = "w:author=`"$script:earlierAuthor`" w:date=`"$script:earlierDate`""
    return "<w:$($kind)RangeStart w:id=`"$id`" $attributes w:name=`"move1`"/><w:$kind w:id=`"$($id + 1)`" $attributes>$(Get-Run $text)</w:$kind><w:$($kind)RangeEnd w:id=`"$id`"/>"
}
function Get-Run([string]$text) { return "<w:r><w:t xml:space=`"preserve`">$text</w:t></w:r>" }
function Get-Deleted([string]$text) { return "<w:del w:id=`"1`" w:author=`"$script:earlierAuthor`" w:date=`"$script:earlierDate`"><w:r><w:delText xml:space=`"preserve`">$text</w:delText></w:r></w:del>" }
function Get-Inserted([string]$text) { return "<w:ins w:id=`"2`" w:author=`"$script:earlierAuthor`" w:date=`"$script:earlierDate`">$(Get-Run $text)</w:ins>" }
# A paragraph whose mark is a tracked insertion ('ins') or deletion ('del'), or plain ('').
function Get-Paragraph([string]$runs, [string]$mark = '') {
    $properties = if ($mark) { "<w:pPr><w:rPr><w:$mark w:id=`"9`" w:author=`"$script:earlierAuthor`" w:date=`"$script:earlierDate`"/></w:rPr></w:pPr>" } else { '' }
    return "<w:p>$properties$runs</w:p>"
}
# Runs a setup with the user's own name on the earlier revisions.
function Use-OwnName([scriptblock]$setup, [int]$minutesAgo = -1) {
    $script:earlierAuthor = $script:HarnessWord.UserName
    if ($minutesAgo -ge 0) { $script:earlierDate = (Get-Date).AddMinutes(-$minutesAgo).ToString('yyyy-MM-ddTHH:mm:ssZ') }
    try { & $setup } finally { $script:earlierAuthor = $coauthor; $script:earlierDate = '2026-01-01T00:00:00Z' }
}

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
    'Coauthor-Inserted-Selection' = @{
        Setup   = { param($doc) Set-Runs $doc ((Get-Run '$a') + (Get-Inserted '+b') + (Get-Run '$')); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, 5) })
    }
    'Coauthor-Display-Deleted'    = @{
        Setup   = { param($doc) Set-Runs $doc ((Get-Run '$$a') + (Get-Deleted '+c') + (Get-Run '+b$$')); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Paragraphs(1).Range })
    }
    # Moves by another author: '+b' moved into the target from later in the paragraph, or out of it.
    'Coauthor-MovedIn-Selection'  = @{
        Setup   = { param($doc) Set-Runs $doc ((Get-Run '$a') + (Get-Move 'moveTo' '+b' 20) + (Get-Run '$ and ') + (Get-Move 'moveFrom' '+b' 10) + (Get-Run ' end')); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, 5) })
    }
    'Coauthor-MovedOut-Selection' = @{
        Setup   = { param($doc) Set-Runs $doc ((Get-Run '$a') + (Get-Move 'moveFrom' '+b' 10) + (Get-Run '$ and ') + (Get-Move 'moveTo' '+b' 20) + (Get-Run ' end')); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, 5) })
    }
    'Coauthor-MovedOut-Caret'     = @{
        Setup   = { param($doc) Set-Runs $doc ((Get-Run '$a') + (Get-Move 'moveFrom' '+b' 10) + (Get-Run '$ and ') + (Get-Move 'moveTo' '+b' 20) + (Get-Run ' end')); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(2, 2) })
    }
    # Earlier revisions of the user's own (Word's user name, an earlier date), as the A cases.
    'Own-Replaced-Selection'      = @{
        Setup   = { param($doc) Use-OwnName { Set-Runs $doc ((Get-Run '$a') + (Get-Deleted '+') + (Get-Inserted '-') + (Get-Run 'b$')) }; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, $doc.Content.End - 1) })
    }
    'Own-Deleted-Selection'       = @{
        Setup   = { param($doc) Use-OwnName { Set-Runs $doc ((Get-Run '$a') + (Get-Deleted '$') + (Get-Run '+b$')) }; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, $doc.Content.End - 1) })
    }
    'Own-Display-Deleted'         = @{
        Setup   = { param($doc) Use-OwnName { Set-Runs $doc ((Get-Run '$$a') + (Get-Deleted '+c') + (Get-Run '+b$$')) }; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Paragraphs(1).Range })
    }
    # The user's own deletion made 5 minutes / 1 minute / just before the conversion: does Word keep it apart?
    'Own5Min-Deleted-Selection'   = @{
        Setup   = { param($doc) Use-OwnName { Set-Runs $doc ((Get-Run '$a') + (Get-Deleted '$') + (Get-Run '+b$')) } 5; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, $doc.Content.End - 1) })
    }
    'Own1Min-Deleted-Selection'   = @{
        Setup   = { param($doc) Use-OwnName { Set-Runs $doc ((Get-Run '$a') + (Get-Deleted '$') + (Get-Run '+b$')) } 1; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, $doc.Content.End - 1) })
    }
    'OwnNow-Deleted-Selection'    = @{
        Setup   = { param($doc) Use-OwnName { Set-Runs $doc ((Get-Run '$a') + (Get-Deleted '$') + (Get-Run '+b$')) } 0; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, $doc.Content.End - 1) })
    }
    # '$a+' / 'b$ end' as two plain paragraphs, without Track Changes: what Accept All before converting gives for
    # ParaInserted-Inline-Selection.
    'Para-Plain-Inline-Selection' = @{
        Setup   = { param($doc) Set-Body $doc ((Get-Paragraph (Get-Run '$a+')) + (Get-Paragraph (Get-Run 'b$ end'))) }
        Targets = @({ param($doc) $doc.Range(0, 6) })
    }
    # Tracked paragraph marks by A. '$a+' / 'b$ end' with the first mark deleted (one paragraph once accepted) or
    # inserted (two paragraphs either way).
    'ParaDeleted-Inline-Caret'    = @{
        Setup   = { param($doc) Set-Body $doc ((Get-Paragraph (Get-Run '$a+') 'del') + (Get-Paragraph (Get-Run 'b$ end'))); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(2, 2) })
    }
    'ParaDeleted-Inline-Selection' = @{
        Setup   = { param($doc) Set-Body $doc ((Get-Paragraph (Get-Run '$a+') 'del') + (Get-Paragraph (Get-Run 'b$ end'))); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, 6) })
    }
    'ParaInserted-Inline-Selection' = @{
        Setup   = { param($doc) Set-Body $doc ((Get-Paragraph (Get-Run '$a+') 'ins') + (Get-Paragraph (Get-Run 'b$ end'))); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, 6) })
    }
    'Own-ParaDeleted-Inline-Selection' = @{
        Setup   = { param($doc) Use-OwnName { Set-Body $doc ((Get-Paragraph (Get-Run '$a+') 'del') + (Get-Paragraph (Get-Run 'b$ end'))) }; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, 6) })
    }
    # '\[' / 'a+b' / '\]' with the first two marks deleted by A (one paragraph '\[a+b\]' once accepted), all selected.
    'ParaDeleted-Display-Selection' = @{
        Setup   = { param($doc) Set-Body $doc ((Get-Paragraph (Get-Run '\[') 'del') + (Get-Paragraph (Get-Run 'a+b') 'del') + (Get-Paragraph (Get-Run '\]')) + (Get-Paragraph (Get-Run 'next'))); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, (Get-TextRange $doc '\]').End + 1) })
    }
    # '$$a+b$$' / 'next' with the first mark deleted by A: once accepted, '$$a+b$$next' is one paragraph.
    'ParaDeleted-AfterDisplay'    = @{
        Setup   = { param($doc) Set-Body $doc ((Get-Paragraph (Get-Run '$$a+b$$') 'del') + (Get-Paragraph (Get-Run 'next'))); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Paragraphs(1).Range })
    }
    # A label renamed by A from eq:old to eq:new, with \eqref{eq:new} and \eqref{eq:old} after it; and a plain label
    # eq:new with a reference renamed by A from eq:old to eq:new.
    'Label-Renamed'               = @{
        Setup   = { param($doc) Set-Body $doc ((Get-Paragraph ((Get-Run '\begin{equation}\label{eq:') + (Get-Deleted 'old') + (Get-Inserted 'new') + (Get-Run '} a+b \end{equation}'))) + (Get-Paragraph (Get-Run 'see \eqref{eq:new} and \eqref{eq:old}.'))); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) Get-Span $doc '\begin{equation}' '\end{equation}' }, { param($doc) Get-TextRange $doc '\eqref{eq:new}' }, { param($doc) Get-TextRange $doc '\eqref{eq:old}' })
    }
    'Reference-Renamed'           = @{
        Setup   = { param($doc) Set-Body $doc ((Get-Paragraph (Get-Run '\begin{equation}\label{eq:new} a+b \end{equation}')) + (Get-Paragraph ((Get-Run 'see \eqref{eq:') + (Get-Deleted 'old') + (Get-Inserted 'new') + (Get-Run '}.')))); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) Get-Span $doc '\begin{equation}' '\end{equation}' }, { param($doc) Get-Span $doc '\eqref{' '}' })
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
    return @($range.Revisions | ForEach-Object { "type $($_.Type)$(if ($_.Author -eq $coauthor) { ' by A' } elseif ($_.Date -lt [datetime]'2026-06-01') { ' earlier' } else { " $($_.Date.ToString('HH:mm'))" }) [$($_.Range.Start)-$($_.Range.End)] '$(Format-StoryText $_.Range.Text)'" })
}

function Get-Snapshot($doc) {
    $content = $doc.Content
    $fields = @($doc.Fields | ForEach-Object { "$($_.Type):'$(Format-StoryText $_.Result.Text)'" }) -join ' '
    return "text '$(Format-StoryText $content.Text)' [$($content.Start)-$($content.End)] chars $($content.Characters.Count) OMaths $($doc.OMaths.Count) paragraphs $($doc.Paragraphs.Count) fields [$fields] bookmarks [$(@($doc.Bookmarks | ForEach-Object { "$($_.Name)[$($_.Range.Start)-$($_.Range.End)]" }) -join ' ')] revisions [$((Get-Revisions $content) -join '; ')]"
}

# Paragraphs as text with the number of equations in each, to compare structures.
function Get-Paragraphs($doc) {
    return (@($doc.Paragraphs | ForEach-Object { "'$(Format-StoryText $_.Range.Text)' OMaths $($_.Range.OMaths.Count)" }) -join ' | ')
}

# Parts of the range outside tracked deletions and moved-from text.
function Get-VisiblePieces($range) {
    $hidden = @($range.Revisions | Where-Object { $_.Type -eq 2 -or $_.Type -eq 14 } |
        ForEach-Object { [pscustomobject]@{ Start = [Math]::Max($_.Range.Start, $range.Start); End = [Math]::Min($_.Range.End, $range.End) } } |
        Sort-Object Start)
    $pieces = @()
    $position = $range.Start
    foreach ($part in $hidden) {
        if ($part.Start -gt $position) { $pieces += [pscustomobject]@{ Start = $position; End = $part.Start } }
        $position = [Math]::Max($position, $part.End)
    }
    if ($range.End -gt $position) { $pieces += [pscustomobject]@{ Start = $position; End = $range.End } }
    return $pieces
}

# The candidate replacement of -Replace Pieces (see the description). Returns the lines to print.
function Invoke-PieceReplacement($doc, $range) {
    $display = $range.End -eq $range.Paragraphs($range.Paragraphs.Count).Range.End
    $pieces = @(Get-VisiblePieces $range)
    $texts = @($pieces | ForEach-Object { $doc.Range($_.Start, $_.End).Text })
    "  pieces: $(@($pieces | ForEach-Object { "[$($_.Start)-$($_.End)]" }) -join ' ') text '$(Format-StoryText ($texts -join ''))'"
    for ($i = 0; $i -lt $pieces.Count; $i++) {
        if ($texts[$i].Length -ne $pieces[$i].End - $pieces[$i].Start) { "  pieces: text length differs from the range; not replaced"; return }
    }
    $latex = ($texts -join '').TrimEnd("`r")
    $scratch = $script:HarnessWord.Documents.Add()
    $scratch.Content.Text = $latex
    $source = if ($display) { $scratch.Paragraphs(1).Range } else { $scratch.Range(0, $latex.Length) }
    foreach ($message in @(Invoke-Conversion $source | Where-Object { $_ })) { "  scratch message: $(Format-StoryText $message)" }
    if ($scratch.OMaths.Count -eq 0) { $scratch.Close([ref]0); "  scratch: not converted"; return }
    $xml = if ($display) { $scratch.OMaths(1).Range.Paragraphs(1).Range.WordOpenXML } else { $scratch.OMaths(1).Range.WordOpenXML }
    $scratch.Close([ref]0)
    $doc.Activate()
    $script:HarnessWord.UndoRecord.StartCustomRecord('Pieces')
    for ($i = $pieces.Count - 1; $i -ge 1; $i--) { $null = $doc.Range($pieces[$i].Start, $pieces[$i].End).Delete() }
    $paragraphs = $doc.Paragraphs.Count
    $doc.Range($pieces[0].Start, $pieces[0].End).InsertXML($xml)
    if (-not $display -and $doc.Paragraphs.Count -gt $paragraphs) {
        $mark = $doc.Range($pieces[0].Start, $pieces[0].Start).Paragraphs(1).Range.End - 1
        $null = $doc.Range($mark, $mark + 1).Delete()
    }
    $script:HarnessWord.UndoRecord.EndCustomRecord()
    # Place the caret as the add-in does after an inline equation.
    if (-not $display) {
        $math = $doc.OMaths(1)
        $doc.Range($math.Range.End, $math.Range.End).Select()
        $script:HarnessWord.Selection.MoveRight(1, 1) | Out-Null
    }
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
                if ($Replace -eq 'Pieces') { Invoke-PieceReplacement $doc $range }
                else {
                    $messages = @(Invoke-Conversion $range | Where-Object { $_ })
                    foreach ($message in $messages) { "  message: $(Format-StoryText $message)" }
                }
                if ((Get-Snapshot $doc) -ne $snapshot) { $converted++ }
                "  after:  $(Get-Snapshot $doc)"
                $selection = $script:HarnessWord.Selection
                "  selection [$($selection.Start)-$($selection.End)]"
            }

            if ($Edit -and $converted -gt 0) {
                $selection = $script:HarnessWord.Selection
                $selection.TypeText('Z')
                "  typed Z: $(Get-Snapshot $doc) selection [$($selection.Start)-$($selection.End)]"
                $selection.TypeBackspace()
                "  backspace: $(Get-Snapshot $doc) selection [$($selection.Start)-$($selection.End)]"
                $selection.TypeBackspace()
                "  backspace: $(Get-Snapshot $doc) selection [$($selection.Start)-$($selection.End)]"
                $doc.Close([ref]0)
                continue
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
                # Rejecting one revision can remove others (a field's), so look them up again after each.
                while ($own = @($reopened.Revisions | Where-Object { $_.Date -ge $began.AddMinutes(-1) }) | Select-Object -First 1) { $own.Reject() }
                "  reject the conversion's: $(Get-Snapshot $reopened)"
                if ($Again) {
                    foreach ($target in $definition.Targets) {
                        $range = & $target $reopened
                        foreach ($message in @(Invoke-Conversion $range | Where-Object { $_ })) { "  again, message: $(Format-StoryText $message)" }
                    }
                    "  converted again: $(Get-Snapshot $reopened)"
                }
                $reopened.Close([ref]0)
                $reopened = Open-Copy $saved 'accepted.docx' $setting
                $reopened.Revisions.AcceptAll()
                "  accept all: $(Get-Snapshot $reopened)"
                "  accept all paragraphs: $(Get-Paragraphs $reopened)"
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
