# Probe for task 20270101-inline-control-insertion: the LaTeX Editor inserts while its modal window is open. Shows a
# modal form owned by Word's window inside Word and calls InsertFromEditor from it (ModalProbe.cs), into a rich text
# content control, Track Changes off and on; then types after the result.
#   powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 <this> -Configuration Release
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')
. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
$dll = Join-Path $env:TEMP ('ModalProbe-' + [guid]::NewGuid().ToString('N') + '.dll')
Add-Type -Path (Join-Path $PSScriptRoot 'ModalProbe.cs') -ReferencedAssemblies System.Windows.Forms, System.Core -OutputAssembly $dll
Start-ConversionHarness -Configuration $Configuration
try {
    "Word $($script:HarnessWord.Build)"
    foreach ($tracked in $false, $true) {
        "== tracked=$tracked"
        $doc = $script:HarnessWord.Documents.Add()
        $doc.Content.Text = 'see y z here'
        $r = $doc.Content; [void]$r.Find.Execute('y z')
        $c = $doc.ContentControls.Add(0, $r)
        $doc.TrackRevisions = $tracked
        $p = $c.Range.Start + 2
        $doc.Range($p, $p).Select()
        $result = $script:HarnessAutomation.Run($dll, 'ModalProbe', 'Run', [object[]]@($script:HarnessWord.psobject.BaseObject, '$q$'))
        [void][CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)
        "modal: $result messages: $([CorrectEqnHarness.DialogWatcher]::Take() -join ' || ')"
        "active is doc=$($script:HarnessWord.ActiveDocument.FullName -eq $doc.FullName) documents=$($script:HarnessWord.Documents.Count)"
        "text=[$(Format-StoryText $doc.Content.Text)] control [$($c.Range.Start)-$($c.Range.End)] '$(Format-StoryText $c.Range.Text)' maths=$($doc.OMaths.Count) revisions=$($doc.Revisions.Count)"
        $s = $script:HarnessWord.Selection
        "caret $($s.Start)-$($s.End) in control=$($s.Range.ParentContentControl.ID -eq $c.ID)"
        $s.TypeText('w')
        "typed w: text=[$(Format-StoryText $doc.Content.Text)] control '$(Format-StoryText $c.Range.Text)'"
        if ($tracked) { $doc.Revisions.RejectAll(); "reject all: text=[$(Format-StoryText $doc.Content.Text)] control '$(Format-StoryText $c.Range.Text)' revisions=$($doc.Revisions.Count)" }
        $doc.Close([ref]0)
    }
}
finally { Stop-ConversionHarness }
'done'
