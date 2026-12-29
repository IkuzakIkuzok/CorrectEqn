# Word probe for task 20261229-tracked-label-replace (issue #58): replacing a labelled equation from the LaTeX editor
# or by Paste LaTeX while Track Changes is on, and the related cases (label dropped, renamed, referenced, \tag,
# several labels, Track Changes off), with Accept All and Reject All afterwards.
#
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this script> -Bin <folder with CorrectEqn.dll> [-Only T1,T2]
param([Parameter(Mandatory = $true)][string]$Bin, [string[]]$Only = @())
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'WordProbe.ps1')
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })

$eqA = '\begin{equation}a\label{eq:a}\end{equation}'
$eqC = '\begin{equation}c\label{eq:a}\end{equation}'
$refA = 'see \ref{eq:a}.'

# Paragraphs $Lines; each of $Convert is found and converted with Track Changes off.
function New-Converted([string[]]$Lines, [string[]]$Convert) {
    [void](New-Doc ($Lines -join "`r"))
    $Doc.TrackRevisions = $false
    foreach ($text in $Convert) {
        $r = $Doc.Content.Duplicate
        if (-not $r.Find.Execute($text)) { throw "Not found: $text" }
        $r.Select(); $m = Invoke-Convert
        if ($m -ne 'msg: []') { throw "Setup conversion of $text : $m" }
    }
}
function Get-Snapshot([switch]$NoSelection) {
    $sel = if ($NoSelection) { '' } else { " sel=$($Word.Selection.Start)-$($Word.Selection.End)" }
    $parts = @("tracking=$($Doc.TrackRevisions) text=[$(Show $Doc.Content)] maths=$($Doc.OMaths.Count) paras=$($Doc.Paragraphs.Count)$sel")
    foreach ($b in @($Doc.Bookmarks)) { $parts += "bookmark $($b.Name) $($b.Range.Start)-$($b.Range.End) [$(Show $b.Range)]" }
    foreach ($f in @($Doc.Fields)) { $parts += "field type=$($f.Type) [$($f.Code.Text)]=[$(Show $f.Result)]" }
    foreach ($v in @($Doc.Revisions)) { $parts += "revision type=$($v.Type) $($v.Range.Start)-$($v.Range.End) [$(Show $v.Range)]" }
    $parts
}
# The document without the selection: the editor and paste select the equation before replacing it.
function Get-Fingerprint { (Get-Snapshot -NoSelection) -join '|' }
function Show-Snapshot([string]$Title) { "-- $Title"; Get-Snapshot | ForEach-Object { "  $_" } }
# Replaces equation $Index (1-based in Document.OMaths) from the editor, as Test-EditorReferences.ps1 does.
function Invoke-EditorReplace([int]$Index, [string]$Text) {
    $equation = $Doc.OMaths.Item($Index)
    $equation.Range.Select()
    $covers = $Target.GetMethod('CoversWholeParagraphs', $BF).Invoke($null, [object[]]@($Word.Selection.Range.Duplicate))
    $conditions = $Addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($BF + [Reflection.BindingFlags]'Instance')[0].Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
    [void]$Addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $BF).Invoke($null, @())
    $refusal = $EditorCommand.GetMethod('ReadEquation', $BF).Invoke($null, [object[]]@($equation, $conditions, $null, $false))
    if ($null -ne $refusal) { return "ReadEquation refused: $refusal" }
    $equation.Range.Select()
    $r = $Converter.GetMethod('InsertFromEditor', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $Text, $true, $conditions))
    "editor replace returned $r, msg: [$(Get-Messages)]"
}
function Invoke-PasteReplace([int]$Index, [string]$Text) { $Doc.OMaths.Item($Index).Range.Select(); Invoke-Paste $Text }
function Test-Undo([string]$Before) {
    [void]$Doc.Undo(1); $same = (Get-Fingerprint) -eq $Before; "undo once restores: $same"
    if (-not $same) { Show-Snapshot 'after one undo' }
}
# Track Changes is turned off first, so the field update is not itself tracked.
function Show-Accept { $Doc.TrackRevisions = $false; $Doc.Revisions.AcceptAll(); [void]$Doc.Fields.Update(); Show-Snapshot 'after AcceptAll and Fields.Update' }
function Show-Reject { $Doc.TrackRevisions = $false; $Doc.Revisions.RejectAll(); [void]$Doc.Fields.Update(); Show-Snapshot 'after RejectAll and Fields.Update' }
function Run([string]$Name, [scriptblock]$Body) {
    if ($Only.Count -and -not ($Only | Where-Object { $Name -like "$_ *" })) { return }
    Write-Host "$(Get-Date -Format HH:mm:ss) start $Name"
    Invoke-Case $Name $Body
}
# Common shape: set up, Track Changes on, replace, show; then optional after-step.
function Invoke-Replace([string[]]$Lines, [string[]]$Convert, [scriptblock]$Replace, [switch]$Off, [ValidateSet('', 'Accept', 'Reject', 'Undo')][string]$After = '') {
    New-Converted $Lines $Convert
    if (-not $Off) { $Doc.TrackRevisions = $true }
    Show-Snapshot 'before'
    $before = Get-Fingerprint
    & $Replace
    Show-Snapshot 'after replacement'
    "unchanged: $((Get-Fingerprint) -eq $before)"
    switch ($After) { 'Accept' { Show-Accept } 'Reject' { Show-Reject } 'Undo' { Test-Undo $before } }
}

Start-Probe $Bin
try {
    Run 'T1 editor keeps referenced label, accept' { Invoke-Replace @($eqA, $refA) @($eqA, '\ref{eq:a}') { Invoke-EditorReplace 1 $eqC } -After Accept }
    Run 'T2 editor keeps referenced label, reject' { Invoke-Replace @($eqA, $refA) @($eqA, '\ref{eq:a}') { Invoke-EditorReplace 1 $eqC } -After Reject }
    Run 'T3 editor keeps referenced label, undo' { Invoke-Replace @($eqA, $refA) @($eqA, '\ref{eq:a}') { Invoke-EditorReplace 1 $eqC } -After Undo }
    Run 'T4 paste keeps referenced label, accept' { Invoke-Replace @($eqA, $refA) @($eqA, '\ref{eq:a}') { Invoke-PasteReplace 1 $eqC } -After Accept }
    Run 'T5 editor keeps unreferenced label, accept' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 $eqC } -After Accept }
    Run 'T6 paste keeps unreferenced label' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-PasteReplace 1 $eqC } }
    Run 'T7 editor new label eq:b, unreferenced, accept' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 '\begin{equation}c\label{eq:b}\end{equation}' } -After Accept }
    Run 'T8 editor new label eq:b, unreferenced, reject' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 '\begin{equation}c\label{eq:b}\end{equation}' } -After Reject }
    Run 'T9 editor drops unreferenced label, accept' { Invoke-Replace @($eqA, 'end') @($eqA) { Invoke-EditorReplace 1 '\begin{equation}c\end{equation}' } -After Accept }
    Run 'T10 editor drops referenced label' { Invoke-Replace @($eqA, $refA) @($eqA, '\ref{eq:a}') { Invoke-EditorReplace 1 '\begin{equation}c\end{equation}' } }
    Run 'T11 tracking off, editor keeps referenced label' { Invoke-Replace @($eqA, $refA) @($eqA, '\ref{eq:a}') { Invoke-EditorReplace 1 $eqC } -Off }
    Run 'T12 tracking off, paste keeps referenced label' { Invoke-Replace @($eqA, $refA) @($eqA, '\ref{eq:a}') { Invoke-PasteReplace 1 $eqC } -Off }
    Run 'T13 editor, numbered equation without label' { Invoke-Replace @('\begin{equation}a\end{equation}', 'end') @('\begin{equation}a\end{equation}') { Invoke-EditorReplace 1 '\begin{equation}c\end{equation}' } -After Accept }
    Run 'T14 editor, tag label kept' { Invoke-Replace @('\begin{equation}a\tag{A}\label{eq:t}\end{equation}', 'see \ref{eq:t}.') @('\begin{equation}a\tag{A}\label{eq:t}\end{equation}', '\ref{eq:t}') { Invoke-EditorReplace 1 '\begin{equation}c\tag{C}\label{eq:t}\end{equation}' } -After Accept }
    $align = '\begin{align}a\label{eq:a}\\b\label{eq:b}\end{align}'
    Run 'T15 editor, two labels kept in swapped order' { Invoke-Replace @($align, 'end') @($align) { Invoke-EditorReplace 1 '\begin{align}c\label{eq:b}\\d\label{eq:a}\end{align}' } }
    Run 'T16 editor, eq:a dropped unreferenced, eq:b kept' { Invoke-Replace @($align, 'end') @($align) { Invoke-EditorReplace 1 '\begin{align}c\\d\label{eq:b}\end{align}' } }
    Run 'T17 editor, eq:a dropped referenced, eq:b kept' { Invoke-Replace @($align, $refA) @($align, '\ref{eq:a}') { Invoke-EditorReplace 1 '\begin{align}c\\d\label{eq:b}\end{align}' } }
    Run 'T18 editor, keep label, second equation' { Invoke-Replace @('\begin{equation}x\end{equation}', $eqA, $refA) @('\begin{equation}x\end{equation}', $eqA, '\ref{eq:a}') { Invoke-EditorReplace 2 $eqC } -After Accept }
    Run 'T20 editor, numbered equation without label, undo' { Invoke-Replace @('\begin{equation}a\end{equation}', 'end') @('\begin{equation}a\end{equation}') { Invoke-EditorReplace 1 '\begin{equation}c\end{equation}' } -After Undo }
    Run 'T21 tracking off, editor keeps referenced label, undo' { Invoke-Replace @($eqA, $refA) @($eqA, '\ref{eq:a}') { Invoke-EditorReplace 1 $eqC } -Off -After Undo }
    Run 'T22 paste keeps referenced label, undo' { Invoke-Replace @($eqA, $refA) @($eqA, '\ref{eq:a}') { Invoke-PasteReplace 1 $eqC } -After Undo }
    Run 'T19 paste reference over labelled unreferenced equation' { Invoke-Replace @($eqA, '\begin{equation}y\label{eq:b}\end{equation}', 'end') @($eqA, '\begin{equation}y\label{eq:b}\end{equation}') { Invoke-PasteReplace 2 '\ref{eq:a}' } -After Accept }
}
finally { Stop-Probe }
