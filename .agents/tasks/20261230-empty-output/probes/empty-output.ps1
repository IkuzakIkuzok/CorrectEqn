# Word probe for task 20261230-empty-output (issue #63): what Word keeps of conversions whose OMML has little or no
# content, by the add-in's own conversion of a selection, Paste LaTeX at the caret and the editor at the caret.
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this> -Bin <test automation build folder>
param([Parameter(Mandatory = $true)][string]$Bin)
. (Join-Path $PSScriptRoot 'WordProbe.ps1')

function Format-Text([string]$t) {
    -join ($t.ToCharArray() | ForEach-Object {
        $c = [int]$_
        if ($_ -eq "`r") { '<P>' } elseif ($c -gt 126 -or $c -lt 32) { '{U+' + $c.ToString('X4') + '}' } else { [string]$_ } })
}
function Get-MathXml {
    $xml = $Doc.Content.WordOpenXML
    $found = [regex]::Matches($xml, '<m:oMathPara\b.*?</m:oMathPara>|<m:oMath\b(?:(?!<m:oMath\b).)*?</m:oMath>|<m:oMath\b[^>]*/>')
    if ($found.Count -eq 0) { return 'none' }
    ($found | ForEach-Object { $_.Value -replace ' w:rsid\w*="[^"]*"', '' -replace '<w:rPr>.*?</w:rPr>', '' -replace '<m:ctrlPr>.*?</m:ctrlPr>', '' -replace '<m:ctrlPr/>', '' }) -join ' | '
}
function Show-State([string]$Title) {
    $types = (@($Doc.OMaths) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ','
    $marks = (@($Doc.Bookmarks) | ForEach-Object { "$($_.Name)@$($_.Range.Start)-$($_.Range.End)" }) -join ','
    "-- $Title"
    "  text=[$(Format-Text $Doc.Content.Text)] maths=$($Doc.OMaths.Count) [$types] paras=$($Doc.Paragraphs.Count) sel=$($Word.Selection.Start)-$($Word.Selection.End) bookmarks=[$marks] fields=$($Doc.Fields.Count)"
    "  xml: $(Get-MathXml)"
}
# By position: Find reads ^ as a special character.
function Select-Text([string]$What) {
    $at = $Doc.Content.Text.IndexOf($What, [StringComparison]::Ordinal)
    if ($at -lt 0) { throw "not found: $What" }
    $Doc.Range($at, $at + $What.Length).Select()
}
function Invoke-Inline([string]$Latex) {
    [void](New-Doc "see $Latex here")
    Select-Text $Latex
    Invoke-Convert
    Show-State 'after conversion'
    "  undo: $($Doc.Undo(1))"; "  restored: [$(Format-Text $Doc.Content.Text)]"
}
function Invoke-Display([string]$Latex) {
    [void](New-Doc "a`r$Latex`rb")
    $Doc.Paragraphs.Item(2).Range.Select()
    Invoke-Convert
    Show-State 'after conversion'
    "  undo: $($Doc.Undo(1))"; "  restored: [$(Format-Text $Doc.Content.Text)]"
}
function Invoke-AtCaret([string]$Latex, [switch]$Editor) {
    [void](New-Doc 'see  here')
    $Doc.Range(4, 4).Select()
    if ($Editor) { Invoke-EditorInsert $Latex } else { Invoke-Paste $Latex }
    Show-State 'after insertion'
}
# The editor opened on an existing equation (ReadEquation, as the editor command does), then its replacement.
function New-Conditions {
    $covers = $Target.GetMethod('CoversWholeParagraphs', $BF).Invoke($null, [object[]]@($Word.Selection.Range.Duplicate))
    $Addin.GetType('CorrectEqn.Conversion.EditorConditions').GetConstructors($BF + [Reflection.BindingFlags]'Instance')[0].Invoke(@($covers, [CorrectEqn.Core.Latex.LatexMacros]::Empty))
}
function Invoke-EditorReplace([int]$Index, [string]$Text) {
    $equation = $Doc.OMaths.Item($Index); $equation.Range.Select()
    $conditions = New-Conditions
    [void]$Addin.GetType('CorrectEqn.Editor.LastEditorInsertion').GetMethod('Forget', $BF).Invoke($null, @())
    $refusal = $EditorCommand.GetMethod('ReadEquation', $BF).Invoke($null, [object[]]@($equation, $conditions, $null, $false))
    if ($null -ne $refusal) { return "ReadEquation refused: $refusal" }
    $equation.Range.Select()
    $r = $Converter.GetMethod('InsertFromEditor', $BF).Invoke($null, [object[]]@($Word.psobject.BaseObject, $Text, $true, $conditions))
    "editor replace returned $r, msg: [$(Get-Messages)]"
}
$results = @()
Start-Probe $Bin
try {
    $inline = @('\!', '\displaystyle', '\label{e}', '{}', '\textstyle', '\color{red}', '\mathrm{}', '{}{}', '\hfill',
        '\text{}', '\mathrm{\text{}}', '\,', '\ ', '~', '\quad', '\displaystyle\,', '\phantom{x}', '\vphantom{x}', '\mathstrut',
        '{}^{}', '{}_{}', '\left.\right.', '\begin{aligned}\end{aligned}', '\begin{matrix}\end{matrix}', '\mathrm{x}\!',
        '\label{e}x', '\operatorname{}', '\overset{}{}', '\sqrt{}', '\frac{}{}')
    foreach ($latex in $inline) { Invoke-Case "I inline `$$latex`$" { Invoke-Inline ('$' + $latex + '$') } }
    $display = @('\notag', '\nonumber', '\label{e}', '\[\displaystyle\]', '\[\label{e}\]', '\[\,\]', '\[\text{}\]',
        '\begin{align*}\end{align*}', '\begin{equation*}\end{equation*}', '\begin{equation}\end{equation}', '\[{}^{}\]')
    foreach ($latex in $display) { Invoke-Case "D display $latex" { Invoke-Display $latex } }
    Invoke-Case 'P paste $\!$ at a caret' { Invoke-AtCaret '$\!$' }
    Invoke-Case 'P paste $\,$ at a caret' { Invoke-AtCaret '$\,$' }
    Invoke-Case 'E editor $\!$ at a caret' { Invoke-AtCaret '$\!$' -Editor }
    Invoke-Case 'E editor $\text{}$ at a caret' { Invoke-AtCaret '$\text{}$' -Editor }
    Invoke-Case 'E editor $\displaystyle$ with $a$ selected' {
        [void](New-Doc 'see $a$ here'); Select-Text '$a$'; Invoke-Convert; Show-State 'before'
        $Doc.OMaths.Item(1).Range.Select(); Invoke-EditorInsert '$\displaystyle$'; Show-State 'after insertion'
    }
    Invoke-Case 'P paste $\displaystyle$ over the equation $a$' {
        [void](New-Doc 'see $a$ here'); Select-Text '$a$'; Invoke-Convert; Show-State 'before'
        $Doc.OMaths.Item(1).Range.Select(); Invoke-Paste '$\displaystyle$'; Show-State 'after paste'
    }
    Invoke-Case 'R editor opened on $a$, replaced with $\displaystyle$' {
        [void](New-Doc 'see $a$ here'); Select-Text '$a$'; Invoke-Convert; Show-State 'before'
        Invoke-EditorReplace 1 '$\displaystyle$'; Show-State 'after replacement'
    }
    Invoke-Case 'R editor opened on $a$, replaced with \text{}' {
        [void](New-Doc 'see $a$ here'); Select-Text '$a$'; Invoke-Convert; Show-State 'before'
        Invoke-EditorReplace 1 '\text{}'; Show-State 'after replacement'
    }
    Invoke-Case 'R editor opened on display \[x\], replaced with \notag' {
        [void](New-Doc "a`r\[x\]`rb"); $Doc.Paragraphs.Item(2).Range.Select(); Invoke-Convert; Show-State 'before'
        Invoke-EditorReplace 1 '\notag'; Show-State 'after replacement'
    }
    Invoke-Case 'R editor opened on numbered \begin{equation}x\label{eq:a}\end{equation}, replaced with \[\label{eq:a}\]' {
        [void](New-Doc "a`r\begin{equation}x\label{eq:a}\end{equation}`rb"); $Doc.Paragraphs.Item(2).Range.Select(); Invoke-Convert; Show-State 'before'
        Invoke-EditorReplace 1 '\[\label{eq:a}\]'; Show-State 'after replacement'
    }
    Invoke-Case 'P paste \notag over the paragraph' { [void](New-Doc "a`rx`rb"); $Doc.Paragraphs.Item(2).Range.Select(); Invoke-Paste '\notag'; Show-State 'after paste' }
    Invoke-Case 'I convert at the caret in $\displaystyle$' { [void](New-Doc 'see $\displaystyle$ here'); $Doc.Range(6, 6).Select(); Invoke-Convert; Show-State 'after conversion' }
    Invoke-Case 'I convert $\color{red}\hfill$ (approximation empty)' { Invoke-Inline '$\color{red}\hfill$' }
    Invoke-Case 'I convert $\hfill\,$ (approximation not empty)' { Invoke-Inline '$\hfill\,$' }
}
finally { Stop-Probe }
