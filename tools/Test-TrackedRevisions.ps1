# Checks conversions in a hidden Word. Close Word first. -Write creates the manual test fixture.
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string[]]$View = @(),
    [string[]]$Case = @(),
    [string]$Write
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
function Set-Body($doc, [string]$body, $destination = $null) {
    $w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    $package = '<?xml version="1.0" standalone="yes"?><pkg:package xmlns:pkg="http://schemas.microsoft.com/office/2006/xmlPackage">' +
        '<pkg:part pkg:name="/_rels/.rels" pkg:contentType="application/vnd.openxmlformats-package.relationships+xml"><pkg:xmlData>' +
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" ' +
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>' +
        '</Relationships></pkg:xmlData></pkg:part><pkg:part pkg:name="/word/document.xml" ' +
        'pkg:contentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"><pkg:xmlData>' +
        "<w:document xmlns:w=`"$w`"><w:body>$body</w:body></w:document>" +
        '</pkg:xmlData></pkg:part></pkg:package>'
    if ($destination) { $destination.InsertXML($package); return }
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
function Use-OwnName([scriptblock]$setup) {
    $script:earlierAuthor = $script:HarnessWord.UserName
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
    # A20/A25: a clean display paragraph followed by 'next', selected up to the closing '$$', as a whole paragraph,
    # and from the caret. Original refuses all three with Track Changes on.
    'CleanDisplay-Dollars-Selection' = @{
        Setup   = { param($doc) Set-CleanDisplay $doc }
        Targets = @({ param($doc) $doc.Range(0, 7) })
    }
    'CleanDisplay-Paragraph-Selection' = @{
        Setup   = { param($doc) Set-CleanDisplay $doc }
        Targets = @({ param($doc) $doc.Range(0, 8) })
    }
    'CleanDisplay-Caret' = @{
        Setup   = { param($doc) Set-CleanDisplay $doc }
        Targets = @({ param($doc) $doc.Range(3, 3) })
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
    'ParaDeletedAround-Inline-Selection' = @{
        Setup   = {
            param($doc)
            Set-Body $doc ((Get-Paragraph (Get-Run 'p') 'del') + (Get-Paragraph (Get-Run 'q')) +
                (Get-Paragraph (Get-Run 'x $a+b$ y')) +
                (Get-Paragraph (Get-Run 'r') 'del') + (Get-Paragraph (Get-Run 's')))
            $doc.TrackRevisions = $true
        }
        Targets = @({ param($doc) Get-TextRange $doc '$a+b$' })
    }
    'ParaDeletedAround-Display-Selection' = @{
        Setup   = {
            param($doc)
            Set-Body $doc ((Get-Paragraph (Get-Run 'p') 'del') + (Get-Paragraph (Get-Run 'q')) +
                (Get-Paragraph (Get-Run '$$a+b$$')) +
                (Get-Paragraph (Get-Run 'next') 'del') + (Get-Paragraph (Get-Run 's')))
            $doc.TrackRevisions = $true
        }
        Targets = @({ param($doc) (Get-TextRange $doc '$$a+b$$').Paragraphs.Item(1).Range })
    }
    'Display-LongHiddenNext' = @{
        Setup   = {
            param($doc)
            Set-Body $doc ((Get-Paragraph (Get-Run '$$a+b$$')) +
                (Get-Paragraph ((Get-Deleted ('z' * 300)) + (Get-Run 'next'))))
            $doc.TrackRevisions = $true
        }
        Targets = @({ param($doc) $doc.Range(0, 8) })
    }
    'ParaInserted-Inline-Selection' = @{
        Setup   = { param($doc) Set-Body $doc ((Get-Paragraph (Get-Run '$a+') 'ins') + (Get-Paragraph (Get-Run 'b$ end'))); $doc.TrackRevisions = $true }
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
        Targets = @({ param($doc) $doc.Range(0, 8) })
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
    # Numbered equation, then a reference to it, with Track Changes on and no earlier revisions.
    'Numbered-Reference-On'       = @{
        Setup   = { param($doc) $doc.Content.Text = "\begin{equation}\label{eq:x} a+b \end{equation}`rsee \ref{eq:x}."; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Paragraphs(1).Range }, { param($doc) Get-TextRange $doc '\ref{eq:x}' })
    }

    'Own-Inserted-Selection' = @{
        Setup = { param($doc) Use-OwnName { Set-Runs $doc ((Get-Run '$a') + (Get-Inserted '+b') + (Get-Run '$')) }; $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Range(0, 5) })
    }
    'Display-Next' = @{
        Setup = { param($doc) Set-Body $doc ((Get-Display) + (Get-Paragraph (Get-Run 'next'))); $doc.TrackRevisions = $true }
        Targets = @({ param($doc) $doc.Paragraphs(1).Range })
    }
    'Reference-Deleted' = @{
        Setup = {
            param($doc)
            Set-Body $doc ((Get-Paragraph (Get-Run '\begin{equation}\label{eq:x} a+b \end{equation}')) +
                (Get-Paragraph (Get-Run 'see \ref{eq:x}.')) +
                (Get-Paragraph ((Get-Run 'see \eqref{eq:x') + (Get-Deleted 'y') + (Get-Run '}.'))))
            $doc.TrackRevisions = $true
        }
        Targets = @({ param($doc) $doc.Paragraphs(1).Range }, { param($doc) Get-TextRange $doc '\ref{eq:x}' },
            { param($doc) $r = Get-TextRange $doc '\eqref{'; $doc.Range($r.End + 2, $r.End + 2) })
    }
    'Inside-Deletion' = @{
        Setup = { param($doc) $doc.Content.Text = '$a+c+b$'; $doc.TrackRevisions = $true; $doc.Range(2, 4).Text = '' }
        Targets = @({ param($doc) $doc.Range(3, 3) })
    }
    'Error-Selection' = @{
        Setup = { param($doc) $doc.Content.Text = '$a$+\foo$'; $doc.TrackRevisions = $true; $null = $doc.Range(2, 3).Delete() }
        Targets = @({ param($doc) $doc.Range(0, 9) })
    }
    'Footnote-Inline' = @{
        Setup = { param($doc) Set-Note $doc (Get-Paragraph ((Get-Run '$a') + (Get-Deleted '+') + (Get-Inserted '-') + (Get-Run 'b$'))) }
        Targets = @({ param($doc) Get-NoteTarget $doc })
    }
    'Footnote-Display' = @{
        Setup = { param($doc) Set-Note $doc (Get-Display) }
        Targets = @({ param($doc) Get-NoteTarget $doc })
    }
}

function Set-CleanDisplay($doc) { $doc.Content.Text = '$$a+b$$' + "`rnext"; $doc.TrackRevisions = $true }
function Get-Display { Get-Paragraph ((Get-Run '$$a') + (Get-Deleted '+c') + (Get-Run '+b$$')) }
function Set-Note($doc, $body) {
    $doc.Content.Text = 'main'
    $note = $doc.Footnotes.Add($doc.Range(4, 4))
    # Keep InsertXML away from the end of the note. Remove the guard after importing the revisions.
    $note.Range.Text = "intro`rX`rZ"
    $r = $note.Range
    $r.SetRange($r.End - 3, $r.End - 2)
    Set-Body $doc $body $r
    $r = $note.Range
    if ($r.Text -notmatch '\r+Z$') { throw 'Missing footnote guard' }
    $r.SetRange($r.End - $Matches[0].Length, $r.End)
    $r.Text = ''
    $target = Get-NoteTarget $doc
    $expected = if ($name -eq 'Footnote-Inline') { '$a+-b$' } else { '$$a+c+b$$' }
    if ($note.Range.Text -cne "intro`r$expected" -or $target.Text -cne $expected) {
        throw "Unexpected footnote content [$($note.Range.Text)]"
    }
    $changes = foreach ($revision in $target.Revisions) {
        if ($revision.Author -cne $coauthor) { throw "Unexpected footnote author [$($revision.Author)]" }
        "$($revision.Type):$($revision.Range.Text)"
    }
    $wanted = if ($name -eq 'Footnote-Inline') { '1:-,2:+' } else { '2:+c' }
    if (($changes | Sort-Object) -join ',' -cne $wanted) { throw "Unexpected footnote revisions [$changes]" }
    $doc.TrackRevisions = $true
}
function Get-NoteTarget($doc) {
    $r = $doc.Footnotes.Item(1).Range
    $r.SetRange($r.Start + 6, $r.End)
    return $r
}

foreach ($stem in 'Coauthor-Deleted','Coauthor-Inserted','Coauthor-MovedIn','Own-Deleted','Own-Inserted','Own-Replaced') {
    $cases["$stem-Caret"] = @{ Setup = $cases["$stem-Selection"].Setup; Targets = $cases['Deleted-Caret'].Targets }
}
foreach ($mode in 'Selection','Caret') {
    $cases["TrackingOff-$mode"] = @{
        Setup = { param($doc) & $cases['Coauthor-Deleted-Selection'].Setup $doc; $doc.TrackRevisions = $false }
        Targets = $cases["Coauthor-Deleted-$mode"].Targets
    }
}

# Expectations shared by the selection and caret variants. Reject is the text after Reject All.
# Cases with dated revisions instead reject just the conversions and compare the full snapshot.
# Word returns equation letters as Unicode math italic (h is U+210E, outside the run).
function ConvertTo-MathItalic([string]$text) {
    -join ($text.ToCharArray() | ForEach-Object {
        if ($_ -eq 'h') { [string][char]0x210E }
        elseif ($_ -ge 'a' -and $_ -le 'z') { [char]::ConvertFromUtf32(0x1D44E + [int]$_ - [int][char]'a') }
        else { [string]$_ }
    })
}

$minus = "a$([char]0x2212)b"
$expectations = @{
    'TrackingOn-Clean' = @{ Math = 'a+b'; Original = $true; Reject = 'x $a+b$ y' } # A1
    'RevisionElsewhere-On' = @{ Math = 'a+b'; Reject = 'x $a+b$ y z' } # A2
    'RevisionElsewhere-Off' = @{ Math = 'a+b'; Original = $true; Reject = "x $(ConvertTo-MathItalic 'a+b') y z" }
    Deleted = @{ Math = 'a+b'; Original = $true; Reject = '$a$+b$' } # A3
    Replaced = @{ Math = $minus; Reject = '$a+b$' } # A4
    Inserted = @{ Math = 'a+b'; Reject = '$a$' } # A5
    Formatted = @{ Math = 'a+b'; Reject = '$a+b$' } # A6
    'Coauthor-Replaced' = @{ Math = $minus; Original = $true } # A7
    'Coauthor-Inserted' = @{ Math = 'a+b'; Original = $true }
    'Coauthor-Deleted' = @{ Math = 'a+b'; Original = $true }
    'Coauthor-MovedIn' = @{ Math = 'a+b' } # A8
    'Coauthor-MovedOut' = @{ Math = 'a' }
    'Coauthor-Display-Deleted' = @{ Math = 'a+b'; Next = '' } # A9
    'Display-Next' = @{ Math = 'a+b'; Next = 'next' }
    'Display-LongHiddenNext' = @{ Math = 'a+b'; Next = 'next' }
    'ParaDeletedAround-Inline' = @{ Math = 'a+b'; Text = "pq`rx $(ConvertTo-MathItalic 'a+b') y`rrs`r" }
    'ParaDeletedAround-Display' = @{ Math = 'a+b'; Next = 'next' }
    'CleanDisplay-Dollars' = @{ Math = 'a+b'; Next = 'next'; Original = $true; Reject = '$$a+b$$' + "`rnext" } # A25
    'CleanDisplay-Paragraph' = @{ Math = 'a+b'; Next = 'next'; Original = $true; Reject = '$$a+b$$' + "`rnext" } # A25
    'CleanDisplay' = @{ Math = 'a+b'; Next = 'next'; Original = $true; Reject = '$$a+b$$' + "`rnext" } # A25
    'Numbered-Reference-On' = @{ Ref = '1'; Reject = "\begin{equation}\label{eq:x} a+b \end{equation}`rsee \ref{eq:x}." } # A10
    'Reference-Deleted' = @{ Ref = '(1)' } # A11
    'Own-Replaced' = @{ Math = $minus } # A12
    'Own-Deleted' = @{ Math = 'a+b' }
    'Own-Inserted' = @{ Math = 'a+b' }
    'ParaDeleted-Inline' = @{ Math = 'a+b'; Text = "$(ConvertTo-MathItalic 'a+b') end`r"; Original = $true } # A13
    'ParaInserted-Inline' = @{ Math = 'a+b'; Text = "$(ConvertTo-MathItalic 'a+b')`r end`r" } # A14
    'ParaDeleted-Display' = @{ Math = 'a+b'; Next = 'next' } # A15
    'ParaDeleted-AfterDisplay' = @{ Error = 'Select the whole paragraph to convert a display equation.' } # A16
    'Label-Renamed' = @{ Ref = '(1)' } # A17
    'Reference-Renamed' = @{ Ref = '(1)' } # A18
    TrackingOff = @{ Error = 'The LaTeX has tracked changes, and converting it now would accept them. Turn on Track Changes, or accept or reject the changes first.' } # A19
    'Inside-Deletion' = @{ Math = 'a+b'; Reject = '$a+c+b$' } # A21
    Error = @{ Error = 'Unsupported command' }
    'Footnote-Inline' = @{ Math = $minus } # A22
    'Footnote-Display' = @{ Math = 'a+b'; Next = '' }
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

function Get-Story($doc) {
    if (!$doc.Footnotes.Count) { return $doc.Content }
    $story = $doc.Footnotes.Item(1).Range.Duplicate
    $null = $story.Expand(6) # wdStory
    return $story
}

function Get-Snapshot($doc) {
    $story = Get-Story $doc
    $math = @($story.OMaths | ForEach-Object { "$($_.Type):$($_.Range.Text)" })
    $fields = @($story.Fields | ForEach-Object { "$($_.Type):$($_.Code.Text):$($_.Result.Text)" })
    $marks = @($doc.Bookmarks | ForEach-Object { "$($_.Name):$($_.Range.Start)-$($_.Range.End)" })
    $revisions = @($story.Revisions | ForEach-Object {
        "$($_.Type):$($_.Author):$($_.Date.ToString('yyyyMMddHHmm')):$($_.Range.Start)-$($_.Range.End):$($_.Range.Text)"
    })
    return Format-StoryText "$($doc.Content.Text)|$($story.Text)|$($story.Paragraphs.Count)|$math|$fields|$marks|$revisions"
}

function Check($actual, $expected, $what) {
    if ($actual -cne $expected) {
        $script:failures++
        Write-Host "FAIL $viewName / $name / $what expected [$expected], got [$actual]"
    }
}

function Test-Refusal($doc, $range, $reason) {
    $range.Select()
    $selection = $script:HarnessWord.Selection
    $bounds = "$($selection.StoryType):$($selection.Start)-$($selection.End)"
    $before = Get-Snapshot $doc
    $trackingBefore = $doc.TrackRevisions
    $doc.UndoClear()
    $message = @(Invoke-Conversion $range | Where-Object { $_ }) -join '|'
    Check ($message.StartsWith("CorrectEqn: $reason")) $true "refusal ($message)"
    if ($name -eq 'Error-Selection') {
        $marker = "$([char]0x27e8)here$([char]0x27e9)"
        Check ($message.Replace($marker, '').EndsWith('a+\foo')) $true 'final error context'
    }
    Check (Get-Snapshot $doc) $before 'refusal document'
    Check $doc.TrackRevisions $trackingBefore 'refusal tracking'
    Check $doc.ActiveWindow.View.RevisionsFilter.View $setting[1] 'refusal view'
    Check $doc.ActiveWindow.View.RevisionsFilter.Markup $setting[0] 'refusal markup'
    Check "$($selection.StoryType):$($selection.Start)-$($selection.End)" $bounds 'refusal selection'
    Check ($doc.Undo(1)) $false 'refusal undo list'
}

function Test-Bookmark($doc) {
    Check ($doc.Bookmarks.Exists('CEq_eq_cnew')) $true 'new bookmark'
    Check ($doc.Bookmarks.Exists('CEq_eq_cold')) $false 'old bookmark'
    Check ($doc.Bookmarks.Exists('CEq_eq_coldnew')) $false 'combined bookmark'
}

function Test-Result($doc, $step) {
    $story = Get-Story $doc
    $selection = $script:HarnessWord.Selection
    Check $selection.Start $selection.End 'collapsed caret'
    Check $selection.StoryType $story.StoryType 'caret story'
    Check $story.OMaths.Count 1 'equation count'
    $math = $story.OMaths.Item(1)
    if ($step -gt 0) {
        $field = $story.Fields.Item($story.Fields.Count)
        Check $field.Type 3 'REF field'
        Check $field.Result.Text '1' 'field result'
        $paren = $expect.Ref -eq '(1)' -and !($name -eq 'Reference-Deleted' -and $step -eq 1)
        Check $selection.Start ($field.Result.End + 1 + [int]$paren) 'reference caret'
        if ($paren) {
            Check ($doc.Range($field.Code.Start - 2, $field.Result.End + 2).Text) '(1)' 'parentheses'
        }
    } elseif ($expect.Ref) {
        Check ($math.Range.Text.Contains('(1)')) $true 'equation number'
        if ($name -eq 'Label-Renamed') { Test-Bookmark $doc }
        Check $selection.Start (Get-TextRange $doc 'see ').Start 'following paragraph'
    } else {
        Check ($math.Range.Text.Trim("`r")) (ConvertTo-MathItalic $expect.Math) 'equation text'
        if ($expect.ContainsKey('Next')) {
            Check $math.Type 0 'display'
            if ($name -eq 'ParaDeletedAround-Display-Selection') {
                # The deleted mark between 'next' and 's' makes the trailing text view-dependent.
                Check $selection.Start (Get-TextRange $doc $expect.Next).Start 'next paragraph start'
                return
            }
            # The displayed paragraph can start inside hidden deletions. These fixtures end
            # with either the literal 'next' or an empty paragraph in the same story.
            $next = $story.Duplicate
            $next.Start = $story.End - 1 - $expect.Next.Length
            Check $selection.Start $next.Start 'next paragraph start'
            if ($viewName -eq 'All Markup' -and $expect.Next -eq '') {
                $character = $next.Paragraphs.Item(1).Range
                while ($character.Start -lt $next.Start) {
                    $character.End = $character.Start + 1
                    Check ($character.Revisions.Count -gt 0 -and $character.Revisions.Item(1).Type -eq 2) $true 'deleted prefix'
                    $character.Start = $character.End
                }
            }
            Check $next.Text "$($expect.Next)`r" 'next paragraph'
        } else {
            Check $selection.Start $math.Range.End 'inline caret'
            if ($name -like 'ParaDeleted-Inline*' -or $name -eq 'ParaDeletedAround-Inline-Selection') { Check $math.Type 1 'inline type' }
        }
    }
    if ($name -like 'RevisionElsewhere*') {
        $last = $doc.Range($doc.Content.End - 2, $doc.Content.End - 1)
        Check $last.Revisions.Count 1 'outside revision'
        Check $last.Revisions.Item(1).Type 2 'outside deletion'
        Check $last.Revisions.Item(1).Author $outsideAuthor 'outside author'
    }
    if ($name -eq 'TrackingOn-Clean' -or $name -like 'RevisionElsewhere*') {
        $types = @($story.Revisions | ForEach-Object { $_.Type } | Sort-Object) -join ','
        $wanted = switch ($name) { 'TrackingOn-Clean' { '1,2' } 'RevisionElsewhere-On' { '1,2,2' } default { '2' } }
        Check $types $wanted 'revision types'
        if ($name -eq 'TrackingOn-Clean') {
            $insertion = $story.Revisions | Where-Object { $_.Type -eq 1 }
            Check $insertion.Range.End $math.Range.End 'insertion ends at inline equation'
        }
    }
}

# Repeat with the setup changes accepted first. Fixed selections crossing deleted characters shrink.
function Get-Baseline {
    $plain = $script:HarnessWord.Documents.Add()
    try {
        Set-View $plain $views['All Markup']
        & $definition.Setup $plain
        $plain.TrackRevisions = $false
        $plain.AcceptAllRevisions()
        for ($i = 0; $i -lt $steps; $i++) {
            $range = switch ($name) {
                'Deleted-Selection' { $plain.Range(0, 5) }
                'ParaDeleted-Inline-Selection' { $plain.Range(0, 5) }
                'Coauthor-MovedOut-Selection' { $plain.Range(0, 3) }
                default { & $definition.Targets[$i] $plain }
            }
            Check (@(Invoke-Conversion $range) -join '|') '' 'untracked baseline'
        }
        return Get-Snapshot $plain
    } finally { $plain.Close([ref]0) }
}

function Test-Case {
    $doc = $script:HarnessWord.Documents.Add()
    Set-View $doc $views['All Markup']
    & $definition.Setup $doc
    if ($viewName -eq 'Original') {
        # A20 needs a reopened document for Original to take effect.
        $path = Join-Path $script:workFolder 'original.docx'
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $doc = $script:HarnessWord.Documents.Open([string]$path)
    }
    Set-View $doc $setting
    $setupRevisions = (Get-Story $doc).Revisions
    if ($name -notin 'TrackingOn-Clean', 'Numbered-Reference-On' -and $name -notlike 'CleanDisplay-*') {
        Check ($setupRevisions.Count -gt 0) $true 'setup revisions'
    }
    if ($name -like 'Coauthor-Moved*') {
        Check (@($setupRevisions | ForEach-Object { $_.Type } | Sort-Object) -join ',') '14,15' 'move setup'
    }
    if (!$expect.Reject -and $name -ne 'Error-Selection') {
        $author = if ($name -like 'Own-*') { $script:HarnessWord.UserName } else { $coauthor }
        foreach ($revision in $setupRevisions) {
            Check $revision.Author $author 'setup author'
            Check ($revision.Date -lt [datetime]'2026-06-01') $true 'setup date'
        }
    }
    $tracking = $doc.TrackRevisions
    $reason = $expect.Error
    if ($viewName -eq 'Original') {
        # A20: Original refuses every conversion while Track Changes is on.
        Check $doc.ActiveWindow.View.RevisionsFilter.View 1 'Original view set'
        if ($doc.TrackRevisions) {
            $reason = 'Track Changes is on and the Original view is shown, where the converted equation would not be visible. Switch to a view that shows the changes (for example Simple Markup) and convert again.'
        }
    }
    if ($reason) {
        Test-Refusal $doc (& $definition.Targets[0] $doc) $reason
        return
    }
    Check $tracking ($name -ne 'RevisionElsewhere-Off') 'setup tracking'
    $main = $doc.Content.Text
    if ($name -like 'RevisionElsewhere*') { $outsideAuthor = $doc.Content.Revisions.Item(1).Author }
    $before = Get-Snapshot $doc
    $steps = $definition.Targets.Count
    if ($name -eq 'Label-Renamed') { $steps-- }
    $history = @()
    for ($i = 0; $i -lt $steps; $i++) {
        $range = & $definition.Targets[$i] $doc
        $history += Get-Snapshot $doc
        Check (@(Invoke-Conversion $range) -join '|') '' "conversion $i"
        Check $doc.TrackRevisions $tracking 'tracking'
        Check $doc.ActiveWindow.View.RevisionsFilter.View $setting[1] 'view'
        Check $doc.ActiveWindow.View.RevisionsFilter.Markup $setting[0] 'markup'
        if ($viewName -eq 'Original') { Set-View $doc $views['All Markup'] }
        Test-Result $doc $i
        if ($name -like 'Footnote-*') { Check $doc.Content.Text $main 'main story' }
        Set-View $doc $setting
    }
    if ($tracking -and $viewName -ne 'Original') {
        $insertions = @((Get-Story $doc).Revisions | Where-Object { $_.Type -eq 1 -and $_.Range.OMaths.Count })
        Check ($insertions.Count -gt 0) $true 'tracked equation insertion'
    }
    $after = Get-Snapshot $doc
    for ($i = $steps - 1; $i -ge 0; $i--) {
        $null = $doc.Undo(1)
        Check (Get-Snapshot $doc) $history[$i] "undo $i"
    }
    $null = $doc.Redo($steps)
    Check (Get-Snapshot $doc) $after 'redo'
    if ($name -eq 'Label-Renamed') {
        Test-Refusal $doc (& $definition.Targets[2] $doc) 'Label not found: eq:old'
    }
    $saved = Join-Path $script:workFolder 'converted.docx'
    $doc.SaveAs2([string]$saved, 16)
    $doc.Close([ref]0)
    $copy = Open-Copy $saved 'reject.docx' $setting
    Check (Get-Snapshot $copy) $after 'reopened'
    if ($expect.Reject) {
        $copy.RejectAllRevisions()
        Check $copy.Content.Text "$($expect.Reject)`r" 'reject all'
        Check $copy.Content.Revisions.Count 0 'remaining revisions'
    } else {
        # Rejecting a field can remove several revisions. Refresh the collection each time.
        $limit = (Get-Story $copy).Revisions.Count
        while ($own = (Get-Story $copy).Revisions | Where-Object { $_.Date -ge [datetime]'2026-06-01' } | Select-Object -First 1) {
            if ($limit-- -le 0) { throw 'Reject made no progress' }
            $own.Reject()
        }
        Check (Get-Snapshot $copy) $before 'reject only conversions'
        if ($name -eq 'Label-Renamed') {
            Check ($copy.Bookmarks.Exists('CEq_eq_cnew')) $false 'bookmark after rejection'
            Check (@(Invoke-Conversion (& $definition.Targets[0] $copy)) -join '|') '' 'convert again'
            Test-Bookmark $copy
        }
    }
    $copy.Close([ref]0)
    $copy = Open-Copy $saved 'accept.docx' $setting
    $copy.AcceptAllRevisions()
    if ($expect.Text) { Check $copy.Content.Text $expect.Text 'accepted paragraphs' }
    if ($name -eq 'Numbered-Reference-On') {
        Check $copy.Paragraphs.Count 2 'accepted paragraph count'
        Check $copy.Paragraphs(2).Range.Text "see 1.`r" 'accepted reference'
    }
    if ($name -eq 'ParaDeleted-Display-Selection') { Check $copy.Paragraphs.Count 2 'accepted display paragraphs' }
    if ($name -eq 'ParaDeletedAround-Display-Selection') { Check $copy.Paragraphs.Count 3 'accepted display paragraphs' }
    if ($name -eq 'Display-LongHiddenNext') { Check $copy.Paragraphs.Count 2 'accepted display paragraphs' }
    Check (Get-Snapshot $copy) (Get-Baseline) 'accept all vs untracked'
    $copy.Close([ref]0)
}

$script:failures = 0
$script:workFolder = Join-Path ([IO.Path]::GetTempPath()) ("CorrectEqn-revisions-" + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory $script:workFolder
Start-ConversionHarness -Configuration $Configuration
try {
    $probe = $script:HarnessWord.Documents.Add()
    $start = @($probe.ActiveWindow.View.RevisionsFilter.Markup, $probe.ActiveWindow.View.RevisionsFilter.View)
    if ($Write) {
        Set-View $probe $views['All Markup']
        & $cases['Coauthor-Replaced-Selection'].Setup $probe
        $probe.SaveAs2([IO.Path]::GetFullPath($Write), 16)
        return
    }
    $probe.Close([ref]0)
    foreach ($viewName in $views.Keys) {
        if ($View.Count -and $View -notcontains $viewName) { continue }
        $setting = $views[$viewName]
        foreach ($name in $cases.Keys) {
            if ($Case.Count -and $Case -notcontains $name) { continue }
            $definition = $cases[$name]
            $expect = $expectations[$name -replace '-(Selection|Caret)$','']
            if (!$expect) { throw "Missing expectation for $name" }
            if ($viewName -eq 'Original' -and !$expect.Original) { continue }
            if ($name -eq 'Inside-Deletion' -and $viewName -ne 'All Markup') { continue }
            "$viewName / $name"
            try { Test-Case }
            catch { $script:failures++; "FAIL $viewName / $name / $_ at $($_.InvocationInfo.ScriptLineNumber)" }
            finally { foreach ($open in @($script:HarnessWord.Documents)) { $open.Close([ref]0) } }
        }
    }
}
finally {
    try {
        if ($start) {
            $restore = $script:HarnessWord.Documents.Add()
            Set-View $restore $start
            $restore.Close([ref]0)
        }
    } finally {
        Stop-ConversionHarness
        Remove-Item -LiteralPath $script:workFolder -Recurse -Force -ErrorAction SilentlyContinue
    }
}
"$script:failures failures"
if ($script:failures) { exit 1 }
