# Probe: which equations does Word store differently from CorrectEqn's converter, and which of them does the writer
# refuse when read back (as the editor reads an existing equation)? Inserts, through the editor's insertion with
# conditions (no macros; the user's macros.tex is not read), every render sample (tools/render/samples/*.tsv), every
# symbol of LatexSymbols.Characters, Nary and Accents, the printable ASCII characters accepted in math, and hyphens,
# asterisks and apostrophes in text, upright and operator-name runs and primes; reads each
# equation back with OMath.Range.WordOpenXML; compares it with the converter's OMML; and writes it with
# OmmlLatexWriter.Write in its sample mode. Inline cases go in "see  here" (caret at 4), display cases in an empty
# paragraph. progress-read-back-sweep.log has one line per case. Close Word first; build with
# -p:EnableTestAutomation=true.
# The last line counts every outcome separately: planned, processed (= insertion and read-back reached), insertion
# failed (false, no single equation, or a message), read failed (WordOpenXML had no m:oMath or threw), refused by the
# writer (from Word / from the converter), skipped (= planned - processed - failed), and the exit code is 1 unless
# every planned case was processed with no failure, refusal or skip.
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release', [string]$ResultFile = 'result-read-back-sweep.txt')
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
. (Join-Path $root 'tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$progress = Join-Path $PSScriptRoot 'progress-read-back-sweep.log'
Remove-Item $progress -ErrorAction SilentlyContinue
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1}' -f (Get-Date), $what) }
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')
$out = New-Object System.Collections.Generic.List[string]
function Note([string]$line) { $out.Add($line); Write-Host $line }

Step 'start'
Start-ConversionHarness -Configuration $Configuration
Step 'harness started'
try {
    $bin = Join-Path $root "CorrectEqn\bin\$Configuration"
    Add-Type -Path (Join-Path $PSScriptRoot 'WordReadBack.cs') -ReferencedAssemblies (Join-Path $bin 'CorrectEqn.Core.dll'), System.Xml, System.Xml.Linq, System.Runtime, netstandard
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $conditionsType = $addin.GetType('CorrectEqn.Conversion.EditorConditions')
    $ctor = $conditionsType.GetConstructors($flags)[0]
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $empty = [CorrectEqn.Core.Latex.LatexMacros]::Empty

    $cases = New-Object System.Collections.Generic.List[object]
    foreach ($file in Get-ChildItem (Join-Path $root 'tools\render\samples') -Filter *.tsv) {
        foreach ($line in [IO.File]::ReadAllLines($file.FullName)) {
            if ($line.StartsWith('#') -or -not $line.Trim()) { continue }
            $parts = $line.Split("`t")
            $cases.Add(@("$($file.BaseName) $($parts[0])", $parts[1], $parts[2]))
        }
    }
    foreach ($command in [WordReadBack]::SymbolCommands('Characters')) { $cases.Add(@("symbol \$command", 'Inline', "a\$command b")) }
    foreach ($command in [WordReadBack]::SymbolCommands('Nary')) { $cases.Add(@("nary \$command", 'Display', "\$command x")) }
    foreach ($command in [WordReadBack]::SymbolCommands('Accents')) { $cases.Add(@("accent \$command", 'Inline', "\$command{x}")) }
    foreach ($c in '+-=<>()[]/|!?,;:.*''@'.ToCharArray()) { $cases.Add(@("ascii $c", 'Inline', "a$($c)b")) }
    foreach ($body in '\text{e-mail}', '\text{a*b}', "\text{it's}", '\mathrm{a-b}', '\operatorname{a-b}x', 'f^{\prime}', "f''", "f'''") {
        $cases.Add(@("text $body", 'Inline', $body))
    }
    Step "cases: $($cases.Count)"

    $counts = @{ same = 0; differs = 0; insertion = 0; read = 0; refusedWord = 0; refusedConverter = 0; error = 0; processed = 0 }
    $n = 0
    foreach ($case in $cases) {
        $n++
        $name, $mode, $body = $case
        $display = $mode -eq 'Display'
        $doc = $script:HarnessWord.Documents.Add()
        try {
            if ($display) { $doc.Content.Text = "`rend"; $position = 0 } else { $doc.Content.Text = "see  here`rend"; $position = 4 }
            $doc.Range($position, $position).Select()
            $null = [CorrectEqnHarness.DialogWatcher]::Take()
            $latex = if ($display) { "`$`$$body`$`$" } else { "`$$body`$" }
            $conditions = $ctor.Invoke(@($display, $empty))
            $result = $InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $latex, $false, $conditions))
            $null = [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
            $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
            if (-not $result -or $doc.OMaths.Count -ne 1 -or $messages.Count) {
                $counts.insertion++
                Note "$name | $mode | [$body] | insertion failed: $result, messages [$($messages -join ' / ')]"
                continue
            }
            $readError = "no m:oMath"
            try { $readBack = @([Xml.Linq.XElement]::Parse($doc.OMaths.Item(1).Range.WordOpenXML).Descendants($m + 'oMath'))[0] }
            catch { $readBack = $null; $readError = $_.Exception.Message }
            if ($null -eq $readBack) {
                $counts.read++
                Note "$name | $mode | [$body] | read failed: $readError"
                continue
            }
            $counts.processed++
            $converted = [WordReadBack]::Converted($body, $mode)
            $text = [WordReadBack]::TextDifferences($converted, $readBack)
            $structure = [WordReadBack]::StructureDifferences($converted, $readBack)
            $written = [WordReadBack]::Write($readBack, $mode)
            $original = [WordReadBack]::Write($converted, $mode)
            if ($written.StartsWith('NOT WRITABLE')) { $counts.refusedWord++ }
            if ($original.StartsWith('NOT WRITABLE')) { $counts.refusedConverter++ }
            if ($text -or $structure -or $written -ne $original) {
                $counts.differs++
                Note "$name | $mode | [$body] | text [$text] | structure [$structure] | written from Word $written | from converter $original"
            } else { $counts.same++ }
        }
        catch { $counts.error++; Note "$name | $mode | [$body] | ERROR $($_.Exception.Message)" }
        finally { $doc.Close([ref]0); Step "$n $name" }
    }
    $skipped = $cases.Count - $counts.processed - $counts.insertion - $counts.read - $counts.error
    Note ("== planned $($cases.Count), processed $($counts.processed) ($($counts.same) same, $($counts.differs) differ), " +
        "insertion failed $($counts.insertion), read failed $($counts.read), errors $($counts.error), " +
        "refused from Word $($counts.refusedWord), refused from converter $($counts.refusedConverter), skipped $skipped")
    $clean = $counts.processed -eq $cases.Count -and $counts.refusedWord -eq 0 -and $counts.refusedConverter -eq 0
}
finally { Stop-ConversionHarness; Step 'stopped' }
$out | Set-Content -Encoding utf8 (Join-Path $PSScriptRoot $ResultFile)
if (-not $clean) { exit 1 }
