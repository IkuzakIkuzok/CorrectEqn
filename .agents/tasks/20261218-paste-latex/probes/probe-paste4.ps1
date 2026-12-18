# Probe 2: paste at a caret (prototype with the real InsertionState) compared with converting the same LaTeX
# typed in place and selected (the existing path). Hidden Word; Word must be closed.
param([string]$Log = (Join-Path $env:TEMP 'probe-paste4.log'), [string[]]$Only = @())
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\..\..\tools\ConversionHarness.ps1')
Start-ConversionHarness -Configuration Release
$word = $script:HarnessWord
$addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' }
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$stateType = $addin.GetType('CorrectEqn.InsertionState')
$covers = $addin.GetType('CorrectEqn.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
$finalParagraphs = $addin.GetType('CorrectEqn.TrackedText').GetMethod('FinalParagraphs', $flags)
$update = $addin.GetType('CorrectEqn.EquationFields').GetMethod('UpdateEquationNumbers', $flags)
$app = $word.psobject.BaseObject
Remove-Item $Log -ErrorAction SilentlyContinue
function Write-Log($line) { $s = "$(Get-Date -Format HH:mm:ss.fff) $line"; Add-Content -Path $Log -Value $s -Encoding UTF8; Write-Output $s }

function Story($doc, [int]$type) { Format-StoryText $doc.StoryRanges.Item($type).Text }
function Maths($doc, [int]$type) { (@($doc.StoryRanges.Item($type).OMaths | ForEach-Object { "t$($_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ' ') }
function Revs($doc) { (@($doc.Revisions | ForEach-Object { "$($_.Type):'$(Format-StoryText $_.Range.Text)'" }) -join ',') }
function State($doc, [int]$type) {
    $s = $word.Selection
    "text='$(Story $doc $type)' maths=[$(Maths $doc $type)] paras=$($doc.StoryRanges.Item($type).Paragraphs.Count) caret=$($s.Start)-$($s.End)/story$($s.StoryType) revs=[$(Revs $doc)]"
}
function Edit-After($doc, [int]$type) {
    $s = $word.Selection; $r = @()
    $s.TypeText('Z'); $r += "Z:'$(Story $doc $type)'"
    foreach ($i in 1..3) { $word.Selection.TypeBackspace(); $r += "BS$($i):'$(Story $doc $type)'@$($word.Selection.Start)-$($word.Selection.End)" }
    return ($r -join ' ')
}


function Paste-Reference($caret, [string]$name, $style) {
    $caret.Select(); $range = $word.Selection.Range.Duplicate
    $state = [Activator]::CreateInstance($stateType, $flags, $null, @($range.psobject.BaseObject), $null)
    try { $stateType.GetMethod('InsertReference', $flags).Invoke($state, @($app, $range.psobject.BaseObject, $name, $style)) }
    finally { $stateType.GetMethod('EndRecord', $flags).Invoke($state, @($app)) }
}
function Fields($doc, [int]$type) { (@($doc.StoryRanges.Item($type).Fields | ForEach-Object { "'$($_.Code.Text)'=>'$($_.Result.Text)'" }) -join ' ') }
$paren = [CorrectEqn.Core.EquationReferenceStyle]::Parenthesized
$plain = [CorrectEqn.Core.EquationReferenceStyle]::Number
foreach ($c in @(
    @{ Name = 'RefMain'; Track = $false; Story = 1; Style = $paren },
    @{ Name = 'RefMainPlain'; Track = $false; Story = 1; Style = $plain },
    @{ Name = 'RefMainTracked'; Track = $true; Story = 1; Style = $paren },
    @{ Name = 'RefFootnoteEnd'; Track = $false; Story = 2; Style = $paren })) {
    $t0 = Get-Date
    try {
        $doc = $word.Documents.Add(); $doc.Content.Text = "\begin{equation}a\label{eq:a}\end{equation}`rsee  here"
        Invoke-Conversion $doc.Paragraphs.Item(1).Range | Out-Null
        if ($c.Story -eq 1) { $p = $doc.Paragraphs.Item($doc.Paragraphs.Count).Range; $caret = $doc.Range($p.Start + 4, $p.Start + 4) }
        else { $f = $doc.Footnotes.Add($doc.Paragraphs.Item($doc.Paragraphs.Count).Range.Characters.Item(3)); $f.Range.Text = 'note '; $caret = $f.Range.Duplicate; $caret.SetRange($caret.End, $caret.End) }
        $before = Story $doc $c.Story
        $doc.TrackRevisions = $c.Track
        Paste-Reference $caret 'CEq_eq_ca' $c.Style
        Write-Log "$($c.Name) PASTE before='$before' | $(State $doc $c.Story) fields=[$(Fields $doc $c.Story)]"
        $word.Selection.TypeText('Z'); Write-Log "$($c.Name) TYPED '$(Story $doc $c.Story)' fields=[$(Fields $doc $c.Story)]"
        $doc.Undo(1) | Out-Null; $doc.Undo(1) | Out-Null
        Write-Log "$($c.Name) UNDO equal=$((Story $doc $c.Story) -eq $before) fields=[$(Fields $doc $c.Story)]"
        $doc.Redo(1) | Out-Null
        $path = "$env:TEMP\probe4-$($c.Name).docx"; $doc.SaveAs2([ref]$path, [ref]16); $doc.Close([ref]0)
        $doc = $word.Documents.Open($path); Write-Log "$($c.Name) REOPEN '$(Story $doc $c.Story)' fields=[$(Fields $doc $c.Story)]"; $doc.Close([ref]0)
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; Write-Log "$($c.Name) ERROR $($e.Message)"; foreach ($d in @($word.Documents)) { try { $d.Close([ref]0) } catch {} } }
    Write-Log "$($c.Name) duration $([int]((Get-Date) - $t0).TotalMilliseconds) ms"
}
Stop-ConversionHarness
