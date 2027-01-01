# Probe for task 20270101-inline-control-insertion: writes ScratchTemplate.dotx, a minimal WordprocessingML template
# (content types, package relationships, and a document part holding one empty paragraph; no styles or settings part).
# The entries are written in a fixed order with a fixed time, so the same input gives the same bytes.
param([string]$OutputPath = (Join-Path $PSScriptRoot 'ScratchTemplate.dotx'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
$utf8 = New-Object Text.UTF8Encoding $false
$entries = [ordered]@{
    '[Content_Types].xml' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.template.main+xml"/></Types>'
    '_rels/.rels' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>'
    'word/document.xml' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p/></w:body></w:document>'
}
$stream = New-Object IO.MemoryStream
$zip = New-Object IO.Compression.ZipArchive $stream, ([IO.Compression.ZipArchiveMode]::Create), $true
try {
    foreach ($name in $entries.Keys) {
        $entry = $zip.CreateEntry($name, [IO.Compression.CompressionLevel]::Optimal)
        $entry.LastWriteTime = New-Object DateTimeOffset 1980, 1, 1, 0, 0, 0, ([TimeSpan]::Zero)
        $writer = $entry.Open()
        try { $bytes = $utf8.GetBytes($entries[$name]); $writer.Write($bytes, 0, $bytes.Length) } finally { $writer.Dispose() }
    }
}
finally { $zip.Dispose() }
[IO.File]::WriteAllBytes($OutputPath, $stream.ToArray())
"wrote $OutputPath ($($stream.Length) bytes)"
