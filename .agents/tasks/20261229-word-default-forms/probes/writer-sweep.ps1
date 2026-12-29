# Writes every input the conversion comparison uses (string literals of CorrectEqn.Core.Tests and the render samples'
# LaTeX column) with one CorrectEqn.Core.dll: for each input and mode that converts strictly, the converter's own
# m:oMath and its simulated Word form (see word-form.ps1). One TSV line per case: mode, input, converter result, Word result.
# Run once per build and compare the files.
param([Parameter(Mandatory = $true)][string]$Dll, [Parameter(Mandatory = $true)][string]$Out, [string]$Root)
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = (Resolve-Path (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..\..\..\..')).Path }
if (-not (Test-Path (Join-Path $Root 'CorrectEqn.Core.Tests'))) { throw "Not the repository root: $Root" }
[void][Reflection.Assembly]::LoadFrom((Resolve-Path $Dll).Path); Add-Type -AssemblyName System.Xml.Linq
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'word-form.ps1')
function Write-Latex($o, $mode) { try { [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($o, $mode).Replace("`r", "").Replace("`n", "~") } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "REFUSED $($e.Message)" } }
$inputs = [System.Collections.Generic.List[string]]::new(); $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
function Add-Input([string]$Text) { if ($Text.Length -gt 0 -and $seen.Add($Text)) { $inputs.Add($Text) } }
$literal = [regex]'(?<![$\w])(?:@"(?<verbatim>(?:[^"]|"")*)"|"(?<regular>(?:[^"\\\r\n]|\\.)*)")'
foreach ($file in Get-ChildItem (Join-Path $Root 'CorrectEqn.Core.Tests') -Filter *.cs -Recurse | Where-Object { $_.FullName -notmatch '\\(bin|obj)\\' }) {
    foreach ($match in $literal.Matches((Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8))) {
        if ($match.Groups['verbatim'].Success) { Add-Input ($match.Groups['verbatim'].Value -replace '""', '"') }
        else { try { Add-Input ([regex]::Unescape($match.Groups['regular'].Value)) } catch [ArgumentException] { } }
    }
}
foreach ($file in Get-ChildItem (Join-Path $Root 'tools\render\samples') -Filter *.tsv) {
    foreach ($line in Get-Content -LiteralPath $file.FullName -Encoding UTF8) { if ($line -and -not $line.StartsWith('#')) { $f = $line.Split("`t", 3); if ($f.Count -eq 3) { Add-Input $f[2] } } }
}
$lines = foreach ($latex in $inputs) {
    if ($latex -match "[`r`n`t]") { continue }
    foreach ($mode in 'Display', 'Inline') {
        try { $o = @(([CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($latex, [CorrectEqn.Core.MathMode]$mode)))).Descendants($m + 'oMath'))[0] } catch { continue }
        if ($null -eq $o) { continue }
        "$mode`t$latex`t$(Write-Latex $o $mode)`t$(Write-Latex (Get-WordForm $o) $mode)"
    }
}
$lines | Set-Content -LiteralPath $Out -Encoding UTF8
"$($inputs.Count) inputs, $(@($lines).Count) cases"
