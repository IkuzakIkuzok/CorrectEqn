<#
Probe for 20261224-editor-source-restore: does renaming the label of an equation inserted from the editor change the
equation's m:oMath (as read from OMath.Range.WordOpenXML), so that the remembered text is not restored? Inserts
numbered equations through InsertFromEditor, holds the range and m:oMath as the design does, renames the label with
EquationLabelView.RenameLabel (as the Labels window does), and compares. Also prints where the label's bookmark is.
Needs an EnableTestAutomation build; close Word first.
#>
param([ValidateSet('Debug', 'Release')][string]$Configuration = 'Release')

. (Join-Path $PSScriptRoot '..\..\..\..\tools\harness\ConversionHarness.ps1')
Add-Type -AssemblyName System.Xml.Linq
$flags = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$m = [Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/officeDocument/2006/math')

function Out([string]$text) { Write-Output "  $text" }

function Insert([string]$text, [bool]$covers) {
    $null = [CorrectEqnHarness.DialogWatcher]::Take()
    $conditions = $script:conditionsConstructor.Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
    $result = $script:InsertFromEditor.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $text, $false, $conditions))
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'The dialog watcher did not complete a sweep.' }
    $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
    Out "insert [$text] -> $result $(if ($messages) { 'messages: ' + ($messages -join ' | ') })"
}

function Omml($range) {
    @([Xml.Linq.XElement]::Parse($range.WordOpenXML).Descendants($m + 'oMath'))[0].ToString([Xml.Linq.SaveOptions]::DisableFormatting)
}

function Bookmarks($doc) {
    foreach ($b in $doc.Bookmarks) { "$($b.Name) $($b.Range.Start)-$($b.Range.End)" }
}

function Rename([string]$old, [string]$new) {
    $whole = $doc.Content
    $rows = $script:ReadRows.Invoke($null, [object[]]@($whole))
    $row = $null
    foreach ($r in $rows) { if ($r.GetType().GetProperty('Label', $flags).GetValue($r) -eq $old) { $row = $r } }
    if ($null -eq $row) { throw "No row with label $old" }
    $null = [CorrectEqnHarness.DialogWatcher]::Take()
    $result = $script:RenameLabel.Invoke($null, [object[]]@($script:HarnessWord.psobject.BaseObject, $row, $new))
    if (-not [CorrectEqnHarness.DialogWatcher]::WaitForSweep(5000)) { throw 'sweep' }
    $messages = @([CorrectEqnHarness.DialogWatcher]::Take())
    Out "rename ${old} -> ${new}: $result $(if ($messages) { 'messages: ' + ($messages -join ' | ') })"
}

function Probe([string]$name, [scriptblock]$setup, [string]$source, [string]$old, [string]$new) {
    Write-Output "== $name"
    $script:doc = $script:HarnessWord.Documents.Add(); $doc = $script:doc
    try {
        & $setup
        $equation = $script:target.Invoke()
        $held = $equation.Range.Duplicate
        $omml = Omml $held
        Out "held $($held.Start)-$($held.End); m:oMath contains bookmark elements: $($omml -match 'bookmark'); contains [$old]: $($omml.Contains($old))"
        Out "bookmarks before: $((Bookmarks $doc) -join '; ')"
        Out "paragraph XML contains CEq bookmark: $(([Xml.Linq.XElement]::Parse($held.Paragraphs.Item(1).Range.WordOpenXML)).ToString().Contains('CEq_'))"
        Rename $old $new
        Out "bookmarks after: $((Bookmarks $doc) -join '; ')"
        $now = $script:target.Invoke()
        Out "IsEqual: $($held.IsEqual($now.Range)); m:oMath same: $((Omml $now.Range) -ceq $omml)"
        $nowOmml = Omml $now.Range
        $pattern = 'w:bookmarkStart[^>]*'
        Out "bookmark elements held: $(([regex]::Matches($omml, $pattern) | ForEach-Object Value) -join ' ; ')"
        Out "bookmark elements now:  $(([regex]::Matches($nowOmml, $pattern) | ForEach-Object Value) -join ' ; ')"
        $oldName = 'CEq_' + ($old -replace ':', '_c'); $newName = 'CEq_' + ($new -replace ':', '_c')
        Out "m:oMath equal after replacing $oldName with ${newName}: $($omml.Replace($oldName, $newName) -ceq $nowOmml)"
        Out "fields in held range: $($held.Fields.Count); text [$(Format-StoryText $held.Text)]"
    }
    catch { Write-Output "  ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
    finally { foreach ($open in @($script:HarnessWord.Documents)) { Close-HarnessDocument $open } }
}

Start-ConversionHarness -Configuration $Configuration
try {
    $addin = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'CorrectEqn' } | Select-Object -First 1
    $conditionsConstructor = $addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($flags)[0]
    $InsertFromEditor = $addin.GetType('CorrectEqn.Conversion.LatexSelectionConverter').GetMethod('InsertFromEditor', $flags)
    $view = $addin.GetType('CorrectEqn.Numbering.EquationLabelView')
    $ReadRows = $view.GetMethod('ReadRows', $flags)
    $RenameLabel = $view.GetMethod('RenameLabel', $flags)

    # 1. A numbered equation with a label, no references.
    $script:target = { $script:doc.OMaths.Item(1) }
    Probe 'R1 numbered, no reference' {
        $script:doc.Content.Text = "before`r`rafter"
        $p = $script:doc.Paragraphs.Item(2).Range.Start; $script:doc.Range($p, $p).Select()
        Insert '\begin{equation}x \label{eq:b}\end{equation}' $true
    } '' 'eq:b' 'eq:c'
    # 2. The same, with a reference in the text.
    Probe 'R2 numbered, referenced' {
        $script:doc.Content.Text = "before`r`rsee "
        $p = $script:doc.Paragraphs.Item(2).Range.Start; $script:doc.Range($p, $p).Select()
        Insert '\begin{equation}x \label{eq:b}\end{equation}' $true
        $end = $script:doc.Content.End - 1; $script:doc.Range($end, $end).Select()
        Insert '\eqref{eq:b}' $false
    } '' 'eq:b' 'eq:c'
    # 3. A \tag with a label (inline tag text).
    Probe 'R3 tag with label' {
        $script:doc.Content.Text = "before`r`rafter"
        $p = $script:doc.Paragraphs.Item(2).Range.Start; $script:doc.Range($p, $p).Select()
        Insert '\begin{equation}x \tag{A}\label{eq:b}\end{equation}' $true
    } '' 'eq:b' 'eq:c'
}
finally { Stop-ConversionHarness }
