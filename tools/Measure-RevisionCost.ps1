# Times one conversion in documents with many earlier tracked deletions, in a hidden Word. Close Word first.
# Each try builds a fresh document of -Count paragraphs, each holding one deletion by another author, turns
# Track Changes on, and converts one equation in the first or the last paragraph.
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [int[]]$Count = @(0, 100, 300, 1000),
    [string[]]$Case = @(),
    [string]$Log,
    # Larger counts of a case are skipped once one of its tries takes longer than this.
    [double]$StopAfterSeconds = 60
)

. (Join-Path $PSScriptRoot 'ConversionHarness.ps1')

function Get-Body([int]$count, [string]$equation, [string]$where) {
    $parts = New-Object System.Collections.Generic.List[string]
    for ($id = 1; $id -le $count; $id++) {
        $parts.Add("<w:p><w:r><w:t xml:space=`"preserve`">Text $id </w:t></w:r>" +
            "<w:del w:id=`"$id`" w:author=`"Coauthor A`" w:date=`"2026-01-01T00:00:00Z`"><w:r><w:delText>gone</w:delText></w:r></w:del>" +
            "<w:r><w:t xml:space=`"preserve`"> more</w:t></w:r></w:p>")
    }
    $own = "<w:p><w:r><w:t xml:space=`"preserve`">$equation</w:t></w:r></w:p>"
    if ($where -eq 'first') { $parts.Insert(0, $own) } else { $parts.Add($own) }
    return [string]::Concat($parts)
}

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
}

# Equation text, where it is, and the range to select in its paragraph (selection or caret).
$cases = [ordered]@{
    'Inline-Selection-First' = @{ Text = 'x $a+b$ y'; Where = 'first'; Pick = { param($p) $p.Range.Start + 2 }, { param($p) $p.Range.Start + 7 } }
    'Inline-Caret-First'     = @{ Text = 'x $a+b$ y'; Where = 'first'; Pick = { param($p) $p.Range.Start + 4 }, { param($p) $p.Range.Start + 4 } }
    'Display-Selection-First' = @{ Text = '$$a+b$$'; Where = 'first'; Pick = { param($p) $p.Range.Start }, { param($p) $p.Range.End - 1 } }
    'Inline-Selection-Last'  = @{ Text = 'x $a+b$ y'; Where = 'last'; Pick = { param($p) $p.Range.Start + 2 }, { param($p) $p.Range.Start + 7 } }
    'Inline-Caret-Last'      = @{ Text = 'x $a+b$ y'; Where = 'last'; Pick = { param($p) $p.Range.Start + 4 }, { param($p) $p.Range.Start + 4 } }
    'Display-Selection-Last' = @{ Text = '$$a+b$$'; Where = 'last'; Pick = { param($p) $p.Range.Start }, { param($p) $p.Range.End - 1 } }
}

if (-not $Log) { $Log = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqn-revision-cost.log' }
# The input is written before a try, and its result is appended to the same line when it ends.
function Write-Try([string]$text, [switch]$End) {
    if ($End) { Write-Host $text } else { Write-Host -NoNewline $text }
    Add-Content -LiteralPath $Log -Value $text -NoNewline:(-not $End)
}
"Log: $Log"
Set-Content -LiteralPath $Log -Value "# $(Get-Date -Format s) $Configuration"

Start-ConversionHarness -Configuration $Configuration
try {
    $try = 0
    foreach ($name in $cases.Keys) {
        if ($Case.Count -and $Case -notcontains $name) { continue }
        $definition = $cases[$name]
        foreach ($n in $Count) {
            $try++
            Write-Try "$(Get-Date -Format HH:mm:ss) #$try [$name] revisions=$n ..."
            $doc = $script:HarnessWord.Documents.Add()
            try {
                Set-Body $doc (Get-Body $n $definition.Text $definition.Where)
                $doc.TrackRevisions = $true
                $paragraph = if ($definition.Where -eq 'first') { $doc.Paragraphs(1) } else {
                    # The last paragraph holding the equation (InsertXML may leave an empty one after it).
                    $last = $doc.Paragraphs($doc.Paragraphs.Count)
                    if ($last.Range.Text -eq "`r") { $last.Previous() } else { $last }
                }
                $range = $doc.Range((& $definition.Pick[0] $paragraph), (& $definition.Pick[1] $paragraph))
                $before = $doc.Revisions.Count
                $watch = [Diagnostics.Stopwatch]::StartNew()
                $messages = @(Invoke-Conversion $range | Where-Object { $_ })
                $seconds = $watch.Elapsed.TotalSeconds - 0.3 # Invoke-Conversion waits 300 ms for message boxes
                $result = if ($messages.Count) { 'MESSAGE ' + ($messages -join ' | ') }
                    elseif ($doc.OMaths.Count -ne 1) { "FAIL OMaths=$($doc.OMaths.Count)" }
                    else { "PASS (revisions $before -> $($doc.Revisions.Count))" }
                Write-Try (" {0} ({1:F2} s)" -f $result, $seconds) -End
            }
            finally { $doc.Close([ref]0) }
            if ($seconds -gt $StopAfterSeconds) { Write-Try "  skipping larger counts of $name" -End; break }
        }
    }
}
finally { Stop-ConversionHarness }
