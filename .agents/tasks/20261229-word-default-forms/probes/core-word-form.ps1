# Writes each case of a TSV file (mode I or D, a tab, the LaTeX) with one CorrectEqn.Core.dll: the converter's own
# m:oMath, its simulated Word form (word-form.ps1), and the converter's form with only m:chr removed from each
# m:groupChrPr (the "chr only" column; an m:groupChrPr Word keeps but without m:chr).
param([Parameter(Mandatory = $true)][string]$Dll, [Parameter(Mandatory = $true)][string]$Cases)
$ErrorActionPreference = 'Stop'
[void][Reflection.Assembly]::LoadFrom((Resolve-Path $Dll).Path); Add-Type -AssemblyName System.Xml.Linq
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'word-form.ps1')
function Write-Latex($o, $mode) { try { [CorrectEqn.Core.Writing.OmmlLatexWriter]::Write($o, $mode) } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "REFUSED $($e.Message)" } }
foreach ($line in Get-Content -LiteralPath $Cases -Encoding UTF8) {
    if (-not $line -or $line.StartsWith('#')) { continue }
    $mode, $tex = $line -split "`t", 2
    $mm = if ($mode -eq 'D') { 1 } else { 0 }
    $o = @(([CorrectEqn.Core.OmmlConverter]::Convert((New-Object CorrectEqn.Core.LatexInput($tex, $mm)))).Descendants($m + 'oMath'))[0]
    $chrOnly = New-Object Xml.Linq.XElement($o); @($chrOnly.Descendants($m + 'groupChrPr') | ForEach-Object { @($_.Elements($m + 'chr')) }) | ForEach-Object { $_.Remove() }
    $chrColumn = if (@($o.Descendants($m + 'groupChrPr')).Count) { " | chr only: $(Write-Latex $chrOnly $mm)" } else { '' }
    "$mode $tex | converter: $(Write-Latex $o $mm) | word: $(Write-Latex (Get-WordForm $o) $mm)$chrColumn"
}
