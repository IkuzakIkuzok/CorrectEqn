# Word probe for task 20261230-field-code-selection (issue #81): what the add-in does with a selection or a caret inside
# a field's code, and which of its checks throws. Each case prints the selection, the result of each check called on
# its own (with the exception's add-in stack frames when one throws), and then the conversion, paste or editor insertion.
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this> -Bin <test automation build folder>
param([Parameter(Mandatory = $true)][string]$Bin)
. (Join-Path $PSScriptRoot 'WordProbe.ps1')

function Format-Text([string]$t) {
    -join ($t.ToCharArray() | ForEach-Object {
        $c = [int]$_
        if ($_ -eq "`r") { '<P>' } elseif ($c -eq 19) { '{' } elseif ($c -eq 20) { '|' } elseif ($c -eq 21) { '}' }
        elseif ($c -gt 126 -or $c -lt 32) { '{U+' + $c.ToString('X4') + '}' } else { [string]$_ } })
}
function Show-State([string]$Title) {
    $maths = (@($Doc.OMaths) | ForEach-Object { "$([int]$_.Type)@$($_.Range.Start)-$($_.Range.End)" }) -join ','
    "-- $Title text=[$(Format-Text $Doc.Content.Text)] maths=[$maths] fields=$($Doc.Fields.Count) sel=$($Word.Selection.Start)-$($Word.Selection.End)"
}
function Show-Fields { foreach ($f in @($Doc.Fields)) { "  field type $([int]$f.Type) code $($f.Code.Start)-$($f.Code.End) [$(Format-Text $f.Code.Text)] result $($f.Result.Start)-$($f.Result.End) [$(Format-Text $f.Result.Text)]" } }
function Invoke-Check([string]$Name, [object[]]$Arguments) {
    try {
        $method = $Target.GetMethod($Name, $BF)
        $value = $method.Invoke($null, $Arguments)
        "  $Name -> [$value]"
    }
    catch {
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
        $frames = ($e.StackTrace -split "`n" | Where-Object { $_ -match 'CorrectEqn' } | ForEach-Object { $_.Trim() -replace '^\S+\s+', '' -replace ' in .*', '' }) -join ' <- '
        "  $Name THROWS $($e.GetType().Name) 0x$($e.HResult.ToString('X8')) [$($e.Message)] at $frames"
    }
}
# Calls the reads IsPlainText makes, one by one, on the selection.
function Show-Reads {
    $r = $Word.Selection.Range.Duplicate
    foreach ($read in @(
            { $r.Text }, { $r.OMaths.Count }, { $r.Fields.Count }, { $r.InlineShapes.Count }, { $r.ShapeRange.Count },
            { $r.Sections.Count }, { $r.Tables.Count }, { $r.WordOpenXML.Length },
            { $p = $r.Duplicate; [void]$p.Expand(4); "$($p.Start)-$($p.End) fields $($p.Fields.Count)" },
            { $r.Paragraphs.Item(1).Range.Start }, { $r.Revisions.Count })) {
        try { "  read {$read} -> [$(& $read)]" } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; "  read {$read} THROWS 0x$($e.HResult.ToString('X8')) [$($e.Message)]" }
    }
}
function Invoke-Checks {
    $r = $Word.Selection.Range.Duplicate
    "selected $($Word.Selection.Start)-$($Word.Selection.End) [$(Format-Text $Word.Selection.Text)] Selection.Fields $($Word.Selection.Fields.Count)"
    $tracking = $false
    Invoke-Check 'CheckSelectionStory' @($r, $tracking)
    Invoke-Check 'SelectionRefusal' @($r.Duplicate)
    Invoke-Check 'IsPlainText' @($r.Duplicate)
    Invoke-Check 'CoversWholeParagraphs' @($r.Duplicate)
    Show-Reads
}
# Heading `Intro`, then `text` followed by a REF field to the heading, then `  \[x\]  ` and `b`.
function New-RefDoc {
    [void](New-Doc "Intro`rtext`r  \[x\]  `rb")
    $Doc.Paragraphs.Item(1).Style = -2
    $end = $Doc.Paragraphs.Item(2).Range.End - 1; $Doc.Range($end, $end).Select()
    $Word.Selection.InsertCrossReference(1, -1, 1)
    $script:Field = $Doc.Fields.Item(1)
    Show-Fields
}
# `see ` followed by a PAGE field and ` here`.
function New-PageDoc {
    [void](New-Doc "see  here")
    [void]$Doc.Fields.Add($Doc.Range(4, 4), 33)
    $script:Field = $Doc.Fields.Item(1)
    Show-Fields
}
function Select-Code([int]$From, [int]$To) { $Doc.Range($Field.Code.Start + $From, $Field.Code.Start + $To).Select() }
function With-FieldCodes([scriptblock]$Body) {
    $view = $Word.ActiveWindow.View; $before = $view.ShowFieldCodes
    try { $view.ShowFieldCodes = $true; & $Body } finally { $view.ShowFieldCodes = $before }
}

Start-Probe $Bin
try {
    Invoke-Case 'F1 REF field: 5 characters inside the code selected (the issue)' {
        New-RefDoc; Select-Code 2 7; Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F2 REF field, field codes shown: 5 characters inside the code selected' {
        New-RefDoc; With-FieldCodes { Select-Code 2 7; Invoke-Checks; Invoke-Convert; Show-State 'after' }
    }
    Invoke-Case 'F3 PAGE field: 3 characters inside the code selected' {
        New-PageDoc; Select-Code 1 4; Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F4 PAGE field, field codes shown: 3 characters inside the code selected' {
        New-PageDoc; With-FieldCodes { Select-Code 1 4; Invoke-Checks; Invoke-Convert; Show-State 'after' }
    }
    Invoke-Case 'F5 PAGE field: the whole code selected' {
        New-PageDoc; $Field.Code.Select(); Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F6 PAGE field: from inside the code into the text after the field' {
        New-PageDoc; $Doc.Range($Field.Code.Start + 2, $Field.Result.End + 3).Select(); Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F7 PAGE field: from the text before into the code' {
        New-PageDoc; $Doc.Range(1, $Field.Code.Start + 3).Select(); Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F8 PAGE field: caret inside the code, converted' {
        New-PageDoc; Select-Code 2 2; Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F9 PAGE field: caret inside the code, field codes shown, converted' {
        New-PageDoc; With-FieldCodes { Select-Code 2 2; Invoke-Checks; Invoke-Convert; Show-State 'after' }
    }
    Invoke-Case 'F10 PAGE field: 3 characters inside the code selected, Paste LaTeX $y$' {
        New-PageDoc; Select-Code 1 4; Invoke-Paste '$y$'; Show-State 'after'
    }
    Invoke-Case 'F11 PAGE field: caret inside the code, Paste LaTeX $y$' {
        New-PageDoc; Select-Code 2 2; Invoke-Paste '$y$'; Show-State 'after'
    }
    Invoke-Case 'F12 PAGE field: 3 characters inside the code selected, editor $y$' {
        New-PageDoc; Select-Code 1 4; Invoke-EditorInsert '$y$'; Show-State 'after'
    }
    Invoke-Case 'F13 PAGE field: the field result selected (control)' {
        New-PageDoc; $Field.Result.Select(); Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F14 REF field: the LaTeX in the next paragraph selected (control)' {
        New-RefDoc; $p = $Doc.Paragraphs.Item(3).Range; $s = $p.Start + 2; $Doc.Range($s, $s + 5).Select(); Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F15 PAGE field with its own code shown (Field.ShowCodes, as Shift+F9): 3 characters inside the code selected' {
        New-PageDoc; $Field.ShowCodes = $true; Select-Code 1 4; Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F16 field codes shown, 3 characters inside the code selected, field codes hidden again' {
        New-PageDoc
        $view = $Word.ActiveWindow.View; $before = $view.ShowFieldCodes
        try { $view.ShowFieldCodes = $true; Select-Code 1 4; $view.ShowFieldCodes = $false } finally { $view.ShowFieldCodes = $before }
        "  ShowFieldCodes $($view.ShowFieldCodes)"
        Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
    Invoke-Case 'F17 PAGE field: 3 characters inside the code selected, the editor target check (as opening the editor)' {
        New-PageDoc; Select-Code 1 4
        $equation = $null
        Invoke-Check 'CheckEditorTarget' @($Word.Selection.Range.Duplicate, $equation)
        Invoke-Check 'CheckPasteTarget' @($Word.Selection.Range.Duplicate, $equation)
    }
    Invoke-Case 'F18 REF field: the whole field from its start character to its end character selected' {
        New-RefDoc; $Doc.Range($Field.Code.Start - 1, $Field.Result.End + 1).Select(); Invoke-Checks; Invoke-Convert; Show-State 'after'
    }
}
finally { Stop-Probe }
