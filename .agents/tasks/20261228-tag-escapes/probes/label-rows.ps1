# Probe for 20261228-tag-escapes, open question (g): what the Labels window reads from numbered rows. For each source,
# converts the display math with the built add-in (tools/harness/ConversionHarness.ps1, a build with
# -p:EnableTestAutomation=true), then reports the row's OMath.Functions (type, range text) and the rows that
# EquationLabelView.ReadRows returns (number text, label), as the Labels window lists them. Run once on main and once
# on the prototype (probes/prototype.diff); -Tag names the result file (result-label-rows-<Tag>.txt). Close Word first.
param(
    [Parameter(Mandatory = $true)][string]$Tag,
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release'
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$progress = Join-Path $PSScriptRoot "progress-label-rows-$Tag.log"
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1}' -f (Get-Date), $what) }
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }
function Show-Chars([string]$text) {
    if ($null -eq $text) { return '<null>' }
    ($text.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or [int]$_ -lt 32) { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join ''
}
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
function Get-RowValue($row, [string]$name) { $row.GetType().GetProperty($name, $script:flags).GetValue($row) }

$sources = @(
    'x\tag{A}', 'x\tag{1}', 'x\tag{1.2}', 'x\tag{AB}\label{e}', 'x\tag{$A$}', 'x\tag{a$\alpha$b}', 'x\tag{\&}',
    'x\tag{\#1}', 'x\tag{a#b}', 'x\tag*{B}', 'x\tag{a\&b}', '\begin{equation}x\label{f}\end{equation}',
    '\begin{align}a&=b\tag{x\&y}\\c&=d\end{align}'
)

Step "start $Tag"
Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $ReadRows = $addin.GetType('CorrectEqn.Numbering.EquationLabelView').GetMethod('ReadRows', $flags)
    foreach ($source in $sources) {
        $begin = Get-Date
        Note "== $source"
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $doc.Content.Text = '\[' + $source + '\]'
            $range = $doc.Paragraphs.Item(1).Range
            $range.SetRange($range.Start, $range.End - 1)
            $messages = Invoke-Conversion $range
            if ($messages) { Note "  messages: $($messages -join ' | ')"; continue }
            $equation = $doc.OMaths.Item(1)
            foreach ($function in $equation.Functions) {
                if ($function.Type -ne 6) { Note "  top function $($function.Type) [$(Show-Chars $function.Range.Text)]"; continue }
                $rows = $function.EqArray.E
                for ($i = 1; $i -le $rows.Count; $i++) {
                    $parts = @()
                    foreach ($part in $rows.Item($i).Functions) { $parts += "$($part.Type) [$(Show-Chars $part.Range.Text)]" }
                    Note "  row $i text [$(Show-Chars $rows.Item($i).Range.Text)] functions: $($parts -join ', ')"
                }
            }
            $listed = $ReadRows.Invoke($null, [object[]]@($doc.Content))
            if (@($listed).Count -eq 0) { Note '  ReadRows: none' }
            foreach ($row in $listed) {
                $label = Get-RowValue $row 'Label'
                Note "  ReadRows: number [$(Show-Chars ([string](Get-RowValue $row 'Number')))] label $(if ($null -eq $label) { '-' } else { $label })"
            }
        }
        catch { Note "  ERROR: $($_.Exception.Message)" }
        finally {
            $doc.Close([ref]0)
            Step ('{0} {1:N1} s' -f $source, ((Get-Date) - $begin).TotalSeconds)
        }
    }
}
finally { Stop-ConversionHarness; Step "end $Tag" }
$out | Set-Content -LiteralPath (Join-Path $PSScriptRoot "result-label-rows-$Tag.txt") -Encoding utf8
