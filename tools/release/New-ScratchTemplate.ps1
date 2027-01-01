# Regenerate the minimal Word template with Windows PowerShell 5.1.
param(
    [string]$OutputPath = (Join-Path $PSScriptRoot '..\..\CorrectEqn\Resources\ScratchTemplate.dotx')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression

# No settings or styles. Keep the entry order and timestamps fixed for reproducible bytes.
$parts = [ordered]@{
    '[Content_Types].xml' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.template.main+xml"/></Types>'
    '_rels/.rels' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>'
    'word/document.xml' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p/></w:body></w:document>'
}
$stream = [IO.MemoryStream]::new()
$zip = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($name in $parts.Keys) {
        $entry = $zip.CreateEntry($name, [IO.Compression.CompressionLevel]::Optimal)
        $entry.LastWriteTime = [DateTimeOffset]::new(1980, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
        $bytes = [Text.Encoding]::UTF8.GetBytes($parts[$name])
        $writer = $entry.Open()
        try { $writer.Write($bytes, 0, $bytes.Length) }
        finally { $writer.Dispose() }
    }
}
finally { $zip.Dispose() }
[IO.File]::WriteAllBytes($OutputPath, $stream.ToArray())
