# Windows PowerShell 5.1. Check the file and the resource in a built or published add-in.
param(
    [ValidateSet('File', 'Manifest')][string[]]$Case = @('File', 'Manifest'),
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [string]$AssemblyPath
)

$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '..\..\CorrectEqn'
$path = Join-Path $project 'Resources\ScratchTemplate.dotx'
if (!$AssemblyPath) { $AssemblyPath = Join-Path $project "bin\$Configuration\CorrectEqn.dll" }

function Test-StreamBytes([IO.Stream]$stream, [byte[]]$expected, [string]$difference) {
    try {
        $content = [IO.MemoryStream]::new()
        $stream.CopyTo($content)
        if (![Linq.Enumerable]::SequenceEqual($expected, $content.ToArray())) { throw $difference }
    }
    finally { $stream.Dispose() }
}

function Test-TemplateFile {
    $temp = [IO.Path]::GetTempFileName()
    try {
        powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '..\release\New-ScratchTemplate.ps1') -OutputPath $temp
        if ($LASTEXITCODE -ne 0) { throw "T1: New-ScratchTemplate.ps1 exited with $LASTEXITCODE" }
        if (![Linq.Enumerable]::SequenceEqual($bytes, [IO.File]::ReadAllBytes($temp))) {
            throw 'T1: regenerated template differs from ScratchTemplate.dotx'
        }
        Write-Output 'PASS T1: identical bytes'
    }
    finally { Remove-Item -LiteralPath $temp }

    Add-Type -AssemblyName System.IO.Compression
    $expected = [ordered]@{
        '[Content_Types].xml' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.template.main+xml"/></Types>'
        '_rels/.rels' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>'
        'word/document.xml' = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p/></w:body></w:document>'
    }
    $zip = [IO.Compression.ZipArchive]::new([IO.MemoryStream]::new($bytes))
    try {
        if ($zip.Entries.Count -ne $expected.Count) {
            throw "T2: expected $($expected.Count) entries, got $($zip.Entries.Count)"
        }
        $index = 0
        foreach ($name in $expected.Keys) {
            $entry = $zip.Entries[$index++]
            if (!$entry.FullName.Equals($name)) { throw "T2: expected $name at entry $index, got $($entry.FullName)" }
            $part = [Text.Encoding]::UTF8.GetBytes($expected[$name])
            Test-StreamBytes $entry.Open() $part "T2: unexpected contents of $name"
        }
    }
    finally { $zip.Dispose() }
    Write-Output 'PASS T2: three template parts in order with exact UTF-8 contents'
}

function Test-TemplateManifest {
    $resource = 'CorrectEqn.Resources.ScratchTemplate.dotx'
    $assembly = [Reflection.Assembly]::ReflectionOnlyLoadFrom([IO.Path]::GetFullPath($AssemblyPath))
    $stream = $assembly.GetManifestResourceStream($resource)
    if ($null -eq $stream) { throw "Missing $resource in $AssemblyPath" }
    Test-StreamBytes $stream $bytes "$resource in $AssemblyPath differs from ScratchTemplate.dotx"
    Write-Output "PASS: embedded $resource matches ScratchTemplate.dotx in $AssemblyPath"
}

try {
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($Case -contains 'File') { Test-TemplateFile }
    if ($Case -contains 'Manifest') { Test-TemplateManifest }
}
catch {
    Write-Output "FAIL: $($_.Exception.Message)"
    exit 1
}
exit 0
