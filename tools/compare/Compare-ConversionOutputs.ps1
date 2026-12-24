<#
.SYNOPSIS
Converts the same inputs with two builds of CorrectEqn.Core.dll and lists every input whose result differs, to check
that a refactoring leaves the conversion output unchanged.

.DESCRIPTION
The inputs are every string literal in the .cs files under CorrectEqn.Core.Tests, searched recursively (regular
and verbatim; interpolated strings and literals with escapes Regex.Unescape cannot read are skipped), the LaTeX
column of every tools/render/samples/*.tsv file, and, with -InputList, every line of that file (for example the
output of tools/compare/New-BracketInputs.ps1). Each input is converted in Display and Inline
mode, both with OmmlConverter.Convert (strict) and with OmmlConverter.ConvertApproximately, with no macros. A result
is the OMML (unformatted), the approximation list (approximate conversion), or the error kind, position and detail.

With -Readers, each input adds five cases. EquationSource.Read and structure-mode LatexFind.Find (looking for "x")
each run with and without whole-paragraph coverage. LatexFind.Find also searches "x" for the input as a fragment
without whole-paragraph coverage. These cases compare readings, errors and match spans.

Each build runs in its own PowerShell process, because two assemblies with the same name cannot be loaded into one
process. Most string literals are not LaTeX; they convert (or fail) the same way in both builds and are not reported.

The script prints each differing case (input, mode, conversion, and both results) and a summary line, and exits with
1 when any case differs.

.EXAMPLE
git archive --format=zip -o $env:TEMP\base.zip main; Expand-Archive $env:TEMP\base.zip $env:TEMP\base
MSBuild $env:TEMP\base\CorrectEqn.Core\CorrectEqn.Core.csproj -restore -p:Configuration=Release
powershell -ExecutionPolicy Bypass -File tools/compare/Compare-ConversionOutputs.ps1 `
    -Baseline $env:TEMP\base\CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll `
    -Candidate CorrectEqn.Core\bin\Release\net472\CorrectEqn.Core.dll
#>
param(
    [Parameter(Mandatory = $true)][string]$Baseline,
    [Parameter(Mandatory = $true)][string]$Candidate,
    # A UTF-8 file with one more input per line.
    [string]$InputList,
    [string]$WorkDir = (Join-Path $env:TEMP 'CorrectEqn-conversion-compare'),
    # Internal: run as the worker process for one build.
    [string]$Worker,
    [string]$InputFile,
    [string]$OutFile,
    [switch]$Readers
)

$ErrorActionPreference = 'Stop'

$readerCases = if ($Readers) {
    foreach ($covers in $false, $true) {
        , @('EquationSource.Read', $covers)
        , @('LatexFind.Find text', $covers)
    }
    , @('LatexFind.Find fragment', $false)
}

function Get-ReaderResult([string]$Latex, [string]$Reader, [bool]$Covers, $Macros) {
    if ($Reader -eq 'EquationSource.Read') {
        $reading = [CorrectEqn.Core.EquationSource]::Read($Latex, { $Covers }, $Macros)
        $format = [System.Xml.Linq.SaveOptions]::DisableFormatting
        $result = [ordered]@{
            Kind = $reading.Kind
            Body = $reading.Input.Body
            Mode = $reading.Input.Mode
            Paragraph = $null
            ApproximateParagraph = $null
            Approximations = $reading.Approximation.Approximations
            ErrorKind = $reading.Error.Kind
            Position = $reading.Error.Position
            Detail = $reading.Error.Detail
            ErrorSource = $reading.ErrorSource
            ErrorPosition = $reading.ErrorPosition
        }
        if ($null -ne $reading.Paragraph) { $result.Paragraph = $reading.Paragraph.ToString($format) }
        if ($null -ne $reading.Approximation) { $result.ApproximateParagraph = $reading.Approximation.Paragraph.ToString($format) }
    }
    else {
        $options = [CorrectEqn.Core.Editor.LatexFindOptions]::new('Structure', $false, $Covers, $Macros)
        $found = if ($Reader -eq 'LatexFind.Find text') {
            [CorrectEqn.Core.Editor.LatexFind]::Find($Latex, 'x', $options)
        }
        else {
            [CorrectEqn.Core.Editor.LatexFind]::Find('x', $Latex, $options)
        }
        $result = [ordered]@{
            Failure = $found.Failure
            FailurePosition = $found.FailurePosition
            ErrorKind = $found.Error.Kind
            Position = $found.Error.Position
            Matches = $found.Matches
        }
    }
    ConvertTo-Json -InputObject $result -Depth 4 -Compress
}

function Convert-Inputs([string]$Dll, [string]$InputPath, [string]$OutPath) {
    Add-Type -AssemblyName System.Xml.Linq
    Add-Type -Path $Dll
    # LatexMacros moved from CorrectEqn.Core to CorrectEqn.Core.Latex; find it by name so builds of either layout compare.
    $macros = [Reflection.Assembly]::LoadFrom($Dll).GetTypes() | Where-Object { $_.Name -eq 'LatexMacros' } | Select-Object -First 1
    $inputs = Get-Content -LiteralPath $InputPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $results = foreach ($latex in $inputs) {
        foreach ($mode in 'Display', 'Inline') {
            $input = New-Object CorrectEqn.Core.LatexInput($latex, [CorrectEqn.Core.MathMode]$mode)
            foreach ($approximate in $false, $true) {
                try {
                    if ($approximate) {
                        $conversion = [CorrectEqn.Core.OmmlConverter]::ConvertApproximately($input, $macros::Empty)
                        $entries = @($conversion.Approximations | ForEach-Object { "$($_.Kind)|$($_.Command)|$($_.Original)|$($_.Replacement)" }) -join "`n"
                        $result = $conversion.Paragraph.ToString([System.Xml.Linq.SaveOptions]::DisableFormatting) + "`napproximations:`n" + $entries
                    }
                    else {
                        $result = [CorrectEqn.Core.OmmlConverter]::Convert($input).ToString([System.Xml.Linq.SaveOptions]::DisableFormatting)
                    }
                }
                catch [CorrectEqn.Core.LatexConversionException] {
                    $e = $_.Exception
                    $result = "error: $($e.Kind) at $($e.Position): $($e.Detail)"
                }
                catch {
                    $result = "exception: $($_.Exception.GetType().FullName): $($_.Exception.Message)"
                }
                $result
            }
        }
        foreach ($readerCase in $readerCases) {
            Get-ReaderResult $latex $readerCase[0] $readerCase[1] $macros::Empty
        }
    }
    ConvertTo-Json -InputObject @($results) -Compress | Set-Content -LiteralPath $OutPath -Encoding UTF8
}

if ($Worker) {
    Convert-Inputs $Worker $InputFile $OutFile
    return
}

$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$inputs = [System.Collections.Generic.List[string]]::new()
$seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
function Add-Input([string]$Text) { if ($Text.Length -gt 0 -and $seen.Add($Text)) { $inputs.Add($Text) } }

$literal = [regex]'(?<![$\w])(?:@"(?<verbatim>(?:[^"]|"")*)"|"(?<regular>(?:[^"\\\r\n]|\\.)*)")'
foreach ($file in Get-ChildItem (Join-Path $root 'CorrectEqn.Core.Tests') -Filter *.cs -Recurse | Where-Object { $_.FullName -notmatch '\\(bin|obj)\\' }) {
    $code = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
    foreach ($match in $literal.Matches($code)) {
        if ($match.Groups['verbatim'].Success) { Add-Input ($match.Groups['verbatim'].Value -replace '""', '"') }
        # Regex.Unescape cannot read C# escapes such as \U0001D465; such a literal is skipped.
        else { try { Add-Input ([regex]::Unescape($match.Groups['regular'].Value)) } catch [ArgumentException] { } }
    }
}
foreach ($file in Get-ChildItem (Join-Path $root 'tools\render\samples') -Filter *.tsv) {
    foreach ($line in Get-Content -LiteralPath $file.FullName -Encoding UTF8) {
        if ($line -eq '' -or $line.StartsWith('#')) { continue }
        $fields = $line.Split("`t", 3)
        if ($fields.Count -eq 3) { Add-Input $fields[2] }
    }
}

if ($InputList) {
    foreach ($line in Get-Content -LiteralPath $InputList -Encoding UTF8) { Add-Input $line }
}

New-Item -ItemType Directory -Force $WorkDir | Out-Null
$inputPath = Join-Path $WorkDir 'inputs.json'
ConvertTo-Json -InputObject @($inputs) -Compress | Set-Content -LiteralPath $inputPath -Encoding UTF8
$builds = @{ baseline = (Resolve-Path $Baseline).Path; candidate = (Resolve-Path $Candidate).Path }
$outputs = @{}
$workerOptions = @(if ($Readers) { '-Readers' })
foreach ($name in 'baseline', 'candidate') {
    $outPath = Join-Path $WorkDir "$name.json"
    & powershell -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -Baseline x -Candidate x `
        -Worker $builds[$name] -InputFile $inputPath -OutFile $outPath @workerOptions
    if ($LASTEXITCODE -ne 0) { throw "The $name worker failed." }
    # Windows PowerShell's ConvertFrom-Json returns a JSON array as one object; do not wrap it in @().
    $outputs[$name] = Get-Content -LiteralPath $outPath -Raw -Encoding UTF8 | ConvertFrom-Json
}

$cases = foreach ($latex in $inputs) {
    foreach ($mode in 'Display', 'Inline') {
        foreach ($kind in 'strict', 'approximate') { , @($latex, $mode, $kind) }
    }
    foreach ($readerCase in $readerCases) { , @($latex, $readerCase[0], "covers=$($readerCase[1])") }
}
foreach ($name in 'baseline', 'candidate') {
    if ($outputs[$name].Count -ne $cases.Count) { throw "The $name worker returned $($outputs[$name].Count) results for $($cases.Count) cases." }
}
$differences = 0
for ($i = 0; $i -lt $cases.Count; $i++) {
    if ($outputs.baseline[$i] -ceq $outputs.candidate[$i]) { continue }
    $differences++
    $latex, $mode, $kind = $cases[$i]
    "--- $latex  [$mode, $kind]"
    "baseline:  $($outputs.baseline[$i])"
    "candidate: $($outputs.candidate[$i])"
}
"$($inputs.Count) inputs, $($cases.Count) cases, $differences differ."
if ($differences -gt 0) { exit 1 }
