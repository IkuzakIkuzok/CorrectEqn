<#
Probe for task 20261231-display-trailing-text (issue #64): conversion, paste and the editor with text
beside a display environment, in hidden Word. Use a test automation build; close Word first.
#>
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')

function Show($label, $messages) {
    "== $label"
    "   messages: $(if (@($messages).Count) { @($messages) -join ' | ' } else { '(none)' })"
    $maths = foreach ($m in $doc.OMaths) { "$([int]$m.Type)@$($m.Range.Start)-$($m.Range.End)" }
    "   text=[$(Format-StoryText $doc.Content.Text)] maths=$($doc.OMaths.Count) [$($maths -join ',')] paras=$($doc.Paragraphs.Count) undo=$($doc.Undo(0))"
}

function Editor($range, [string]$text) {
    $range.Select()
    [void][CorrectEqnHarness.DialogWatcher]::Take()
    $covers = $coversWholeParagraphs.Invoke($null, @($script:HarnessWord.Selection.Range.Duplicate))
    $conditions = $conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
    $result = $insertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $false, $conditions))
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'no sweep' }
    "   editor result=$result"
    return [CorrectEqnHarness.DialogWatcher]::Take()
}

Start-ConversionHarness -Configuration $Configuration
try {
    "Word $($script:HarnessWord.Build)"
    $addin = $script:HarnessConvert.DeclaringType.Assembly
    $flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
    $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($false))
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $coversWholeParagraphs = $addin.GetType('CorrectEqn.Conversion.ConversionTarget').GetMethod('CoversWholeParagraphs', $flags)
    $insertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $readRows = $addin.GetType('CorrectEqn.Numbering.EquationLabelView').GetMethod('ReadRows', $flags)
    foreach ($source in '\begin{equation}x=1\end{equation}.', 'a\begin{equation}x=1\end{equation}', '\begin{align*}a\\b\end{align*}.', '\begin{equation}x=1.\end{equation}', '\begin{equation}x=1\end{equation}') {
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $doc.Content.Text = $source
            $m = @(Invoke-Conversion $doc.Paragraphs.Item(1).Range); Show "convert paragraph [$source]" $m
            if ($doc.OMaths.Count) { "   label rows=$(@($readRows.Invoke($null, [object[]]@($doc.Paragraphs.Item(1).Range))).Count)" }
        } finally { Close-HarnessDocument $doc }
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $doc.Content.Text = "p1`r`rp3"
            $m = @(Invoke-Paste $doc.Range(3, 3) $source); Show "paste in empty paragraph [$source]" $m
        } finally { Close-HarnessDocument $doc }
        $doc = $script:HarnessWord.Documents.Add()
        try {
            $doc.Content.Text = "p1`r`rp3"
            $m = @(Editor $doc.Range(3, 3) $source); Show "editor in empty paragraph [$source]" $m
        } finally { Close-HarnessDocument $doc }
    }
    $doc = $script:HarnessWord.Documents.Add()
    try {
        $doc.Content.Text = 'see \begin{equation}x\end{equation}. here'
        $m = @(Invoke-Conversion $doc.Range(4, 37)); Show 'convert part of a paragraph [\begin{equation}x\end{equation}.]' $m
    } finally { Close-HarnessDocument $doc }
    $doc = $script:HarnessWord.Documents.Add()
    try {
        $doc.Content.Text = '\begin{equation}x=1\end{equation}.'
        $null = $addin.GetType('CorrectEqn.UI.UiStrings').GetMethod('UseForTests', $flags).Invoke($null, @($true))
        $m = @(Invoke-Conversion $doc.Paragraphs.Item(1).Range); Show 'convert paragraph, Japanese strings' $m
    } finally { Close-HarnessDocument $doc }
}
finally { Stop-ConversionHarness }
'done'
