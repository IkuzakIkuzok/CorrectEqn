# Word probe for task 20261230-display-spaces: what Word's collections report for the white space after \[x\] in
# a¶\[x\]  ¶b (positions 7-9), and what survives when the paragraph's text (2-9) is replaced, with Word calls only.
# Usage (Word closed): tools/harness/Invoke-OnOwnDesktop.ps1 <this> -Bin <test automation build folder>
param([Parameter(Mandatory = $true)][string]$Bin)
. (Join-Path $PSScriptRoot 'WordProbe.ps1')

function Get-Codes([int]$From, [int]$To) {
    $items = for ($p = $From; $p -lt $To; $p++) { $t = [string]$Doc.Range($p, $p + 1).Text; "$p=[" + (($t.ToCharArray() | ForEach-Object { [int]$_ }) -join ',') + ']' }
    $items -join ' '
}
function Get-Marks($range) { (@($range.Bookmarks) | ForEach-Object { "$($_.Name)@$($_.Range.Start)-$($_.Range.End)" }) -join ',' }
function Show-Area([string]$Title) {
    $area = $Doc.Range(7, 9)
    "$Title area 7-9: bookmarks=[$(Get-Marks $area)] comments=$($area.Comments.Count) controls=$($area.ContentControls.Count) fields=$($area.Fields.Count) revisions=$($area.Revisions.Count)"
    "  all bookmarks: [$(Get-Marks $Doc.Content)] comments=$($Doc.Comments.Count) controls=$($Doc.ContentControls.Count) fields=$($Doc.Fields.Count)"
    "  positions: $(Get-Codes 7 9)"
}
function Invoke-Replace { $Doc.Range(2, 9).Text = 'y'; "  replaced 2-9: text=[$($Doc.Content.Text -replace "`r", '<P>')]" }

Start-Probe $Bin
try {
    Invoke-Case 'K1 bookmarks around the spaces' {
        [void](New-Doc "a`r\[x\]  `rb")
        foreach ($b in @(('inside', 7, 9), ('part', 6, 8), ('span', 2, 9), ('para', 2, 10), ('point', 8, 8), ('edge', 7, 7), ('end', 9, 9), ('one', 8, 9))) {
            [void]$Doc.Bookmarks.Add($b[0], $Doc.Range($b[1], $b[2]))
        }
        Show-Area 'before'
        Invoke-Replace
        "  after: [$(Get-Marks $Doc.Content)]"
    }
    Invoke-Case 'K2 hidden bookmark (_Hidden) inside the spaces' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Bookmarks.Add('_Hidden', $Doc.Range(7, 9))
        "  ShowHidden=$($Doc.Bookmarks.ShowHidden)"
        Show-Area 'before'
        $Doc.Bookmarks.ShowHidden = $true; "  with ShowHidden: area=[$(Get-Marks $Doc.Range(7, 9))]"; $Doc.Bookmarks.ShowHidden = $false
    }
    Invoke-Case 'K7 scope of Bookmarks.ShowHidden: set on one document, read on another (restored after)' {
        $first = New-Doc "a"; $second = $Word.Documents.Add()
        $before = @($first.Bookmarks.ShowHidden, $second.Bookmarks.ShowHidden)
        try {
            $first.Bookmarks.ShowHidden = $true
            "  set on first: first=$($first.Bookmarks.ShowHidden) second=$($second.Bookmarks.ShowHidden)"
            $third = $Word.Documents.Add(); "  new document after it: $($third.Bookmarks.ShowHidden)"
        }
        finally { $first.Bookmarks.ShowHidden = $before[0]; "  restored: first=$($first.Bookmarks.ShowHidden) second=$($second.Bookmarks.ShowHidden)" }
    }
    Invoke-Case 'K8 comment on text in a text box' {
        [void](New-Doc 'body'); $box = $Doc.Shapes.AddTextbox(1, 10, 10, 200, 100).TextFrame.TextRange; $box.Text = 'a  b'
        $part = $box.Duplicate; $part.SetRange($box.Start + 1, $box.Start + 3)
        try { [void]$Doc.Comments.Add($part, 'note'); "  added: comments=$($Doc.Comments.Count) scope story $([int]$Doc.Comments.Item(1).Scope.StoryType)" }
        catch { "  Comments.Add throws: $($_.Exception.Message)" }
    }
    Invoke-Case 'K9 Bookmarks.Exists and Item for hidden names with ShowHidden false' {
        $d = New-Doc "a`r\[x\]  `rb"; [void]$d.Bookmarks.Add('_Ref1', $d.Range(7, 9)); [void]$d.Bookmarks.Add('_GoBack', $d.Range(9, 9))
        "  ShowHidden=$($d.Bookmarks.ShowHidden) Count=$($d.Bookmarks.Count)"
        foreach ($n in '_Ref1', '_GoBack', '_None') {
            $item = try { $r = $d.Bookmarks.Item($n).Range; "$($r.Start)-$($r.End)" } catch { "throws: $($_.Exception.Message)" }
            "  $($n): Exists=$($d.Bookmarks.Exists($n)) Item=$item"
        }
    }
    Invoke-Case 'K3 comment on the spaces' {
        [void](New-Doc "a`r\[x\]  `rb"); [void]$Doc.Comments.Add($Doc.Range(7, 9), 'note')
        "  text=[$($Doc.Content.Text -replace "`r", '<P>')]"
        $c = $Doc.Comments.Item(1).Scope; "  scope $($c.Start)-$($c.End)"
        $area = $Doc.Range($c.Start, $c.End); "  comments in scope range: $($area.Comments.Count); in 2-$($c.Start): $($Doc.Range(2, $c.Start).Comments.Count)"
        $Doc.Range(2, $c.End).Text = 'y'; "  replaced 2-$($c.End): comments=$($Doc.Comments.Count) text=[$($Doc.Content.Text -replace "`r", '<P>')]"
    }
    Invoke-Case 'K4 content control on the spaces' {
        [void](New-Doc "a`r\[x\]  `rb"); $cc = $Doc.ContentControls.Add(1, $Doc.Range(7, 9))
        "  control $($cc.Range.Start)-$($cc.Range.End) text=[$($Doc.Content.Text -replace "`r", '<P>')] paras=$($Doc.Paragraphs.Count)"
        "  covers for \[x\] selected: $(Get-Covers $Doc.Range(2, 7))"
    }
    Invoke-Case 'K5 field with an empty result in the spaces' {
        [void](New-Doc "a`r\[x\]  `rb"); $f = $Doc.Fields.Add($Doc.Range(8, 8), -1, 'SET v 1', $false)
        "  text=[$($Doc.Content.Text -replace "`r", '<P>')] fields=$($Doc.Fields.Count) result=[$($f.Result.Text)]"
        $p = $Doc.Paragraphs.Item(2).Range; "  para 2 $($p.Start)-$($p.End); covers for \[x\]: $(Get-Covers $Doc.Range(2, 7))"
        "  positions: $(Get-Codes $p.Start $p.End)"
    }
    Invoke-Case 'K6 tracked deletion in the spaces, Track Changes off at conversion' {
        [void](New-Doc "a`r\[x\] old `rb"); $Doc.TrackRevisions = $true; [void]$Doc.Range(8, 11).Delete(); $Doc.TrackRevisions = $false
        "  text=[$($Doc.Content.Text -replace "`r", '<P>')] revisions=$($Doc.Revisions.Count); covers for \[x\]: $(Get-Covers $Doc.Range(2, 7))"
    }
}
finally { Stop-Probe }
