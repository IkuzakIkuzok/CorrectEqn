<#
.SYNOPSIS
Probes what renaming a label does to references and equations that carry tracked changes, with Track Changes off
(task 20261220-rename-label), in a hidden Word.

.DESCRIPTION
Each case builds a document with `\begin{equation}x\label{eq:target}\end{equation}` and one reference to it, gives
the reference or the equation tracked changes in one way, turns Track Changes off and renames the label as the
rename would: adds CEq_eq_crenamed on the old bookmark's range, rewrites the codes of the references to the old
bookmark, deletes the old bookmark, all in one custom undo record. It prints, before and after the rename, each REF
field's code, result and the revisions over the field, then what the document shows after accepting every revision,
after rejecting every revision, after saving and reopening, and after one undo (each on a fresh copy of the case).
Cases:
  clean     the reference has no revisions
  inserted  the reference was converted with Track Changes on (not yet accepted)
  deleted   the reference was converted, then deleted with Track Changes on
  recoded   the reference's code was set again with Track Changes on (old code deleted, new code inserted)
  equation  the equation was converted with Track Changes on; the reference has no revisions
  formatted the reference was made bold with Track Changes on
With -Count it also times finding revisions over the references of a document built by tools/probes/ReferenceCostProbe.cs:
one Revisions.Count per story, against one per reference field, and (after ten typed edits) comparing the positions
of each story's revisions with each reference's.
Close Word first, and build the add-in with -p:EnableTestAutomation=true.
#>
param(
    [ValidateSet('Debug', 'Release')][string]$Configuration = 'Release',
    [ValidateSet('clean', 'inserted', 'deleted', 'recoded', 'equation', 'formatted')][string[]]$Case = @('clean', 'inserted', 'deleted', 'recoded', 'equation', 'formatted'),
    [int[]]$Count = @(),
    [string]$Log
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\harness\ConversionHarness.ps1')

$target = 'CEq_eq_ctarget'
$renamed = 'CEq_eq_crenamed'
$code = { param($name) " REF $name \h \* CHARFORMAT " }

if (-not $Log) { $Log = Join-Path ([IO.Path]::GetTempPath()) 'CorrectEqn-reference-revisions.log' }
function Write-Line([string]$text) {
    $line = "$(Get-Date -Format HH:mm:ss) $text"
    Write-Host $line
    Add-Content -LiteralPath $Log -Value $line
}
"Log: $Log"
Set-Content -LiteralPath $Log -Value "# $(Get-Date -Format s) $Configuration"

function Convert-Text($doc, [string]$text) {
    $range = $doc.Content
    if (-not $range.Find.Execute($text)) { throw "Not found: $text" }
    $messages = @(Invoke-Conversion $range | Where-Object { $_ })
    if ($messages.Count) { throw "Conversion messages for ${text}: $($messages -join ' | ')" }
}

function Get-FieldRange($field) { $field.Code.Document.Range($field.Code.Start - 1, $field.Result.End + 1) }

function Format-Revisions($range) {
    $parts = @()
    foreach ($revision in $range.Revisions) {
        $format = if ($revision.Type -eq 3) { " {$($revision.FormatDescription)}" } else { '' }
        $parts += "$($revision.Type):[$(Format-StoryText $revision.Range.Text)]$format"
    }
    if (-not $parts) { return 'none' }
    return $parts -join ' '
}

# The document's REF fields, its bookmarks and its text.
function Get-State($doc) {
    $parts = @()
    foreach ($field in $doc.Fields) {
        if ($field.Type -ne 3) { continue }
        $parts += "ref code=[$($field.Code.Text)] result=[$($field.Result.Text)] bold=$($field.Result.Bold) revisions=$(Format-Revisions (Get-FieldRange $field))"
    }
    $names = @($doc.Bookmarks | ForEach-Object { $_.Name })
    $parts += "bookmarks=[$($names -join ',')] doc revisions=$($doc.Revisions.Count)"
    $parts += "text=[$(Format-StoryText $doc.Content.Text)]"
    return $parts -join ' | '
}

function New-Case([string]$name) {
    $doc = $script:HarnessWord.Documents.Add()
    $doc.Content.Text = "\begin{equation}x\label{eq:target}\end{equation}`rsee \ref{eq:target} here"
    if ($name -eq 'equation') { $doc.TrackRevisions = $true }
    Convert-Text $doc '\begin{equation}x\label{eq:target}\end{equation}'
    $doc.TrackRevisions = $false
    if ($name -eq 'inserted') { $doc.TrackRevisions = $true }
    Convert-Text $doc '\ref{eq:target}'
    $doc.TrackRevisions = $false
    $field = @($doc.Fields | Where-Object { $_.Type -eq 3 })[0]
    if ($name -eq 'deleted') {
        $doc.TrackRevisions = $true
        (Get-FieldRange $field).Delete() | Out-Null
        $doc.TrackRevisions = $false
    }
    if ($name -eq 'formatted') {
        $doc.TrackRevisions = $true
        (Get-FieldRange $field).Bold = $true
        $doc.TrackRevisions = $false
    }
    if ($name -eq 'recoded') {
        $doc.TrackRevisions = $true
        $field.Code.Text = & $code $target
        $doc.TrackRevisions = $false
    }
    return $doc
}

# The rename, as the add-in would do it with Track Changes off.
function Invoke-Rename($doc) {
    $undo = $script:HarnessWord.UndoRecord
    $undo.StartCustomRecord('Rename label')
    try {
        [void]$doc.Bookmarks.Add($renamed, $doc.Bookmarks.Item($target).Range)
        $old = & $code $target
        foreach ($field in @($doc.Fields)) {
            if ($field.Type -eq 3 -and $field.Code.Text -eq $old) { $field.Code.Text = & $code $renamed }
        }
        $doc.Bookmarks.Item($target).Delete()
    }
    finally { $undo.EndCustomRecord() }
}

$saved = Join-Path $env:TEMP ('CorrectEqnRevisions-' + [guid]::NewGuid().ToString('N') + '.docx')
Start-ConversionHarness -Configuration $Configuration
try {
    foreach ($name in $Case) {
        foreach ($after in @('rename', 'accept', 'reject', 'reopen', 'undo')) {
            $doc = New-Case $name
            try {
                if ($after -eq 'rename') { Write-Line "[$name] before: $(Get-State $doc)" }
                Invoke-Rename $doc
                switch ($after) {
                    'rename' { }
                    'accept' { $doc.Revisions.AcceptAll() }
                    'reject' { $doc.Revisions.RejectAll() }
                    'reopen' {
                        $doc.SaveAs2([string]$saved, 16)
                        $doc.Close([ref]0)
                        $doc = $script:HarnessWord.Documents.Open([string]$saved)
                    }
                    'undo' { [void]$doc.Undo(1) }
                }
                if ($after -ne 'undo') { $doc.Fields.Update() | Out-Null }
                $label = if ($after -eq 'undo') { 'undo' } else { "$after, F9" }
                Write-Line "[$name] $label`: $(Get-State $doc)"
            }
            catch {
                $exception = if ($_.Exception.InnerException) { $_.Exception.InnerException } else { $_.Exception }
                Write-Line "[$name] $after ERROR $($exception.Message)"
            }
            finally { $doc.Close([ref]0) }
        }
    }

    if ($Count.Count) {
        Add-Type -AssemblyName office
        $interop = [Microsoft.Office.Interop.Word.Document].Assembly.Location
        $office = [Microsoft.Office.Core.MsoTriState].Assembly.Location
        $script:ProbePath = Join-Path $env:TEMP ('CorrectEqnProbe-' + [guid]::NewGuid().ToString('N') + '.dll')
        Add-Type -Path (Join-Path $PSScriptRoot 'ReferenceCostProbe.cs') -ReferencedAssemblies $interop, $office -OutputAssembly $script:ProbePath
        foreach ($layoutName in @('main', 'spread')) {
            foreach ($n in $Count) {
                $doc = $script:HarnessWord.Documents.Add()
                try {
                    $doc.Content.Text = "\begin{equation}x\label{eq:target}\end{equation}`r\begin{equation}y\label{eq:other}\end{equation}"
                    Convert-Text $doc '\begin{equation}x\label{eq:target}\end{equation}'
                    Convert-Text $doc '\begin{equation}y\label{eq:other}\end{equation}'
                    [void]$script:HarnessAutomation.Run($script:ProbePath, 'CorrectEqnProbe.ReferenceCost', 'Build', @($doc, $layoutName, $n, $target, 'CEq_eq_cother'))
                    $result = $script:HarnessAutomation.Run($script:ProbePath, 'CorrectEqnProbe.ReferenceCost', 'RevisionCheck', @($doc, $target))
                    Write-Line "[cost $layoutName] refs=$n $result"
                    $result = $script:HarnessAutomation.Run($script:ProbePath, 'CorrectEqnProbe.ReferenceCost', 'RevisionOverlap', @($doc, $target, 10))
                    Write-Line "[cost $layoutName] refs=$n by positions, 10 typed edits: $result"
                }
                finally { $doc.Close([ref]0) }
            }
        }
    }
}
finally {
    Stop-ConversionHarness
    if ($script:ProbePath) { Remove-Item -LiteralPath $script:ProbePath -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $saved -ErrorAction SilentlyContinue
}
