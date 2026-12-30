# Probe for issue #80 (task 20261230-page-break-revisions): which ways of putting a page break (U+000C) before a
# paragraph mark leave a paragraph that ends at the page break, and whether reading Revisions then hangs Word.
# Word calls only (no add-in). Each case runs in a PowerShell and a Word of its own (-Single); a watchdog kills Word
# when a step takes longer than its limit, and the parent ends a case that does not finish. Run with Word closed:
#   powershell -ExecutionPolicy Bypass -File tools/harness/Invoke-OnOwnDesktop.ps1 -TimeoutSeconds 1500 <this> [-Case P1,P2]
param([string[]]$Case = @(), [string]$Single = '')
. (Join-Path $PSScriptRoot 'WordProbe.ps1')
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
Add-Type -TypeDefinition @'
using System; using System.Diagnostics; using System.Threading;
public static class PageBreakWatchdog {
  static Timer timer; public static bool Fired; public static string Log;
  public static void Arm(int pid, int ms) { Fired = false; timer = new Timer(_ => {
    string result; try { Process.GetProcessById(pid).Kill(); Fired = true; result = "killed " + pid; } catch (Exception e) { result = "kill failed: " + e.Message; }
    if (Log != null) System.IO.File.AppendAllText(Log, DateTime.Now.ToString("HH:mm:ss") + " watchdog " + result + Environment.NewLine); }, null, ms, Timeout.Infinite); }
  public static void Disarm() { if (timer != null) { timer.Dispose(); timer = null; } } }
'@

$work = Join-Path $env:TEMP 'ceq-page-break'
if (-not $Single) {
    if (Test-Path $work) { Remove-Item -Recurse -Force $work }
    $null = New-Item -ItemType Directory $work
}
$progress = Join-Path $work 'progress.log'
[PageBreakWatchdog]::Log = $progress
$FF = [string][char]12

function Format-Text([string]$text) {
    if ($null -eq $text) { return '<null>' }
    return $text.Replace("`r", '<CR>').Replace($FF, '<FF>').Replace([string][char]11, '<VT>').Replace([string][char]7, '<CELL>')
}

function Start-Word {
    if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Word is running; close it first.' }
    $path = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Winword.exe').'(default)'
    $psi = New-Object Diagnostics.ProcessStartInfo($path, '/a /q /w')
    $psi.UseShellExecute = $false
    $script:WordProcess = [Diagnostics.Process]::Start($psi)
    Set-Content -Path (Join-Path $work "word-$Single.pid") -Value $WordProcess.Id
    $window = $null
    for ($i = 0; $i -lt 80 -and -not $window; $i++) { Start-Sleep -Milliseconds 500; $window = [LabelProbeWindows]::WordWindow($WordProcess.Id) }
    if (-not $window) { throw 'No Word window object.' }
    $script:Word = $window.Application
    $Word.DisplayAlerts = 0
    $script:Killed = $false
}

function Stop-Word {
    if (-not $WordProcess.HasExited -and -not $Killed) {
        [PageBreakWatchdog]::Arm($WordProcess.Id, 30000)
        try { foreach ($d in @($Word.Documents)) { $d.Close([ref]0) }; $Word.Quit([ref]0) } catch { "  quit error: $($_.Exception.Message)" }
        finally { [PageBreakWatchdog]::Disarm() }
    }
    if (-not $WordProcess.WaitForExit(30000)) { $WordProcess.Kill(); [void]$WordProcess.WaitForExit(10000); '  word killed at stop' }
}

# Runs one Word step under the watchdog; prints its value or HANG, and logs time, case, step, result, duration.
function Step([string]$what, [scriptblock]$body, [int]$limit = 20000) {
    if ($Killed) { return }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    [PageBreakWatchdog]::Arm($WordProcess.Id, $limit)
    $result = $null
    try { $result = (& $body) -join ' ' }
    catch { $result = "ERROR $($_.Exception.Message)" }
    finally { [PageBreakWatchdog]::Disarm() }
    if ([PageBreakWatchdog]::Fired) { $result = "HANG (Word killed after $limit ms)"; $script:Killed = $true }
    $line = "  $($what): $result ($($watch.ElapsedMilliseconds) ms)"
    $line
    Add-Content -Path $progress -Value "$(Get-Date -Format HH:mm:ss) $script:caseName $what -> $result ($($watch.ElapsedMilliseconds) ms)"
}

function Show-Doc($doc, [string]$label = 'doc') {
    Step "$label paragraphs" {
        $i = 0
        foreach ($p in $doc.Paragraphs) { $i++; "[$i $($p.Range.Start)-$($p.Range.End) $(Format-Text $p.Range.Text)]" }
    }
    Step "$label text" { Format-Text $doc.Content.Text }
}

function Test-Revisions($doc, [string]$label = 'doc') {
    Step "$label Range(0,1).Revisions.Count" { $doc.Range(0, 1).Revisions.Count }
    Step "$label Revisions.Count" { $doc.Revisions.Count }
}

function Show-And-Test($doc, [string]$label = 'doc') { Show-Doc $doc $label; Test-Revisions $doc $label }

function Get-BodyXml([string]$path) {
    $zip = [IO.Compression.ZipFile]::OpenRead($path)
    try {
        $reader = New-Object IO.StreamReader($zip.GetEntry('word/document.xml').Open())
        $xml = $reader.ReadToEnd(); $reader.Close()
    }
    finally { $zip.Dispose() }
    if ($xml -match '(?s)<w:body>(.*?)<w:sectPr') { return $Matches[1] -replace ' w:rsid\w*="[0-9A-F]+"', '' }
    return $xml
}

# Writes a .docx whose body is $body, from the empty document saved in $work\empty.docx.
function New-Docx([string]$name, [string]$body) {
    $path = Join-Path $work $name
    Copy-Item (Join-Path $work 'empty.docx') $path
    $zip = [IO.Compression.ZipFile]::Open($path, 'Update')
    try {
        $entry = $zip.GetEntry('word/document.xml')
        $reader = New-Object IO.StreamReader($entry.Open()); $xml = $reader.ReadToEnd(); $reader.Close()
        $xml = [regex]::Replace($xml, '(?s)(<w:body>).*?(<w:sectPr)', { param($m) $m.Groups[1].Value + $body + $m.Groups[2].Value })
        $entry.Delete()
        $writer = New-Object IO.StreamWriter($zip.CreateEntry('word/document.xml').Open(), (New-Object Text.UTF8Encoding($false)))
        $writer.Write($xml); $writer.Close()
    }
    finally { $zip.Dispose() }
    return $path
}

function P([string]$text) { "<w:p><w:r><w:t xml:space=`"preserve`">$text</w:t></w:r></w:p>" }
$pageRun = '<w:r><w:br w:type="page"/></w:r>'
function Run([string]$text) { "<w:r><w:t xml:space=`"preserve`">$text</w:t></w:r>" }

function New-HangDoc { $d = $Word.Documents.Add(); $d.Content.Text = "a`rx$FF`rb"; return $d }

# Each ^m match: its range, the end of its paragraph and of its section; "ENDS PARAGRAPH" when the page break is the
# paragraph's last character and the section goes on (the shape of the hanging state).
function Find-BreakList($doc) {
    $r = $doc.Content; $f = $r.Find; $f.ClearFormatting(); $f.Text = '^m'; $f.Forward = $true; $f.Wrap = 0; $f.Format = $false; $f.MatchWildcards = $false
    $n = 0
    while ($f.Execute() -and $n -lt 1000) {
        $n++
        $paragraph = $r.Paragraphs.Item(1).Range; $section = $r.Sections.Item(1).Range
        $flag = if ($paragraph.End -eq $r.End -and $section.End -ne $r.End) { ' ENDS PARAGRAPH' } else { '' }
        "[$($r.Start)-$($r.End) $(Format-Text $r.Text) paragraph $($paragraph.Start)-$($paragraph.End) section end $($section.End)$flag]"
        $r.Collapse(0)
    }
}
function Find-Breaks($doc) { Step 'find ^m' { $w = [Diagnostics.Stopwatch]::StartNew(); $list = @(Find-BreakList $doc); "$($list -join ' ') ($($list.Count) in $($w.ElapsedMilliseconds) ms)" } }
function Get-ParagraphXml($range) {
    $xml = $range.WordOpenXML
    if ($xml -match '(?s)<w:body>(.*?)<w:sectPr') { return ($Matches[1] -replace ' w:rsid\w*="[0-9A-F]+"', '' -replace ' w14:\w+="[0-9A-F]+"', '') }
    return "no body ($($xml.Length) characters)"
}

# The detection Option A would use: read the main story's text once; for each U+000C in it, read the one-character
# range at that position, its paragraph's end and its section's end. FLAG = the page break ends its paragraph and the
# section goes on. MISMATCH = the character at that position is not U+000C (text and range positions differ).
function Get-Detection($doc) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $story = $doc.StoryRanges.Item(1); $text = $story.Text; $read = $watch.ElapsedMilliseconds
    $found = @(); $i = $text.IndexOf([char]12)
    while ($i -ge 0) {
        $r = $doc.Range($story.Start + $i, $story.Start + $i + 1)
        if ($r.Text -ne $FF) { $found += "MISMATCH@$i[$(Format-Text $r.Text)]" }
        else {
            $paragraphEnd = $r.Paragraphs.Item(1).Range.End; $sectionEnd = $r.Sections.Item(1).Range.End
            if ($paragraphEnd -eq $r.End -and $sectionEnd -ne $r.End) { $found += "FLAG@$i" }
        }
        $i = $text.IndexOf([char]12, $i + 1)
    }
    $count = ($text.ToCharArray() | Where-Object { $_ -eq [char]12 }).Count
    "page or section breaks $count; $($found -join ' '); text read $read ms, total $($watch.ElapsedMilliseconds) ms"
}
function Detect($doc, [string]$label = '') { $name = "detect $label".Trim(); Step $name { Get-Detection $doc } }

function New-MixedDoc {
    $d = $Word.Documents.Add(); $d.Content.Text = "see  here`rhid den`rfoot`rcell`rmath`rctl`rend"
    $null = $d.Fields.Add($d.Range(4, 4), 33)
    $p = $d.Paragraphs.Item(2).Range; $d.Range($p.Start + 3, $p.Start + 4).Font.Hidden = $true
    $p = $d.Paragraphs.Item(3).Range; $null = $d.Footnotes.Add($d.Range($p.End - 1, $p.End - 1), [Type]::Missing, 'note')
    $p = $d.Paragraphs.Item(4).Range; $null = $d.Tables.Add($p, 1, 2)
    $p = $d.Paragraphs.Item($d.Paragraphs.Count - 2).Range; $m = $d.Range($p.Start, $p.End - 1); $null = $m.OMaths.Add($m)
    $p = $d.Paragraphs.Item($d.Paragraphs.Count - 1).Range; $null = $d.ContentControls.Add(1, $d.Range($p.Start, $p.End - 1))
    $e = $d.Content.End - 1; $d.Range($e, $e).InsertAfter("x$FF`ry")
    return $d
}

# The detection in C#, as the add-in would run it (in this process, through the same COM calls).
$interop = ([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'Microsoft.Office.Interop.Word' }).Location
Add-Type -ReferencedAssemblies $interop -TypeDefinition @'
using System; using System.Diagnostics; using System.Text; using Word = Microsoft.Office.Interop.Word;
public static class PageBreakDetection {
  public static string Detect(object document, bool codes, bool hidden) {
    var doc = (Word.Document)document; var watch = Stopwatch.StartNew();
    var story = doc.StoryRanges[Word.WdStoryType.wdMainTextStory];
    story.TextRetrievalMode.IncludeFieldCodes = codes; story.TextRetrievalMode.IncludeHiddenText = hidden;
    var text = story.Text; var read = watch.ElapsedMilliseconds; var found = new StringBuilder(); int breaks = 0;
    for (var i = text.IndexOf('\f'); i >= 0; i = text.IndexOf('\f', i + 1)) {
      breaks++;
      var r = doc.Range(story.Start + i, story.Start + i + 1);
      if (r.Text != "\f") { found.Append(" MISMATCH@" + i); continue; }
      if (r.Paragraphs[1].Range.End == r.End && r.Sections[1].Range.End != r.End) found.Append(" FLAG@" + i);
    }
    return "breaks " + breaks + ";" + found + "; text read " + read + " ms, total " + watch.ElapsedMilliseconds + " ms";
  }
  // Walks the main story from page break to page break with MoveUntil. A break preceded by a paragraph mark (its own
  // paragraph) is skipped without further reads; for the others, FLAG when it ends its paragraph and the section goes on.
  public static string Walk(object document) {
    var doc = (Word.Document)document; var watch = Stopwatch.StartNew();
    var story = doc.StoryRanges[Word.WdStoryType.wdMainTextStory]; var end = story.End;
    var r = doc.Range(story.Start, story.Start); var found = new StringBuilder(); int breaks = 0, checks = 0;
    object ff = "\f";
    while (r.Start < end) {
      var from = r.Start; var moved = r.MoveUntil(ref ff);
      if (r.Start >= end) break;
      if (moved == 0 && r.Start == from && doc.Range(from, from + 1).Text != "\f") { found.Append(" STOPPED@" + from); break; }
      var p = r.Start; var around = doc.Range(Math.Max(story.Start, p - 1), Math.Min(end, p + 2)).Text;
      var at = p - Math.Max(story.Start, p - 1);
      if (around.Length <= at || around[at] != '\f') { found.Append(" NOT-FF@" + p + "[" + around.Replace("\r", "<CR>") + "]"); r.SetRange(p + 1, p + 1); continue; }
      breaks++;
      if (at == 0 || around[at - 1] != '\r') {
        checks++; var b = doc.Range(p, p + 1);
        if (b.Paragraphs[1].Range.End == p + 1 && b.Sections[1].Range.End != p + 1) found.Append(" FLAG@" + p);
      }
      r.SetRange(p + 1, p + 1);
    }
    return "breaks " + breaks + ", checked " + checks + ";" + found + "; " + watch.ElapsedMilliseconds + " ms";
  }
  public static string Times(object document) {
    var doc = (Word.Document)document; var story = doc.StoryRanges[Word.WdStoryType.wdMainTextStory];
    var w = Stopwatch.StartNew(); var text = story.Text; long tText = w.ElapsedMilliseconds;
    long tRange = 0, tPara = 0, tSect = 0, tCount = 0; int n = 0;
    w.Restart(); var aligned = text.Length == story.End - story.Start; var paragraphs = story.Paragraphs.Count; var sections = story.Sections.Count; tCount = w.ElapsedMilliseconds;
    for (var i = text.IndexOf('\f'); i >= 0; i = text.IndexOf('\f', i + 1)) {
      n++; var p = story.Start + i;
      w.Restart(); var r = doc.Range(p, p + 1); var t = r.Text; tRange += w.ElapsedMilliseconds;
      w.Restart(); var pe = r.Paragraphs[1].Range.End; tPara += w.ElapsedMilliseconds;
      w.Restart(); var se = r.Sections[1].Range.End; tSect += w.ElapsedMilliseconds;
    }
    return "breaks " + n + "; text " + tText + " ms (length " + text.Length + ", story " + (story.End - story.Start) + ", aligned " + aligned + "); Paragraphs.Count " + paragraphs + " Sections.Count " + sections + " " + tCount + " ms; Range+Text " + tRange + " ms, Paragraphs[1] " + tPara + " ms, Sections[1] " + tSect + " ms";
  }
  public static string Formula(object document) {
    var doc = (Word.Document)document; var w = Stopwatch.StartNew();
    var story = doc.StoryRanges[Word.WdStoryType.wdMainTextStory]; story.TextRetrievalMode.IncludeHiddenText = true; story.TextRetrievalMode.IncludeFieldCodes = false;
    var text = story.Text; int marks = 0; foreach (var c in text) if (c == '\r') marks++;
    var tText = w.ElapsedMilliseconds; var paragraphs = story.Paragraphs.Count; var tPara = w.ElapsedMilliseconds - tText; var sections = story.Sections.Count;
    var expected = marks + sections - 1;
    return (paragraphs == expected ? "EQUAL" : "DIFFERENT") + ": paragraphs " + paragraphs + ", marks " + marks + ", sections " + sections + "; text " + tText + " ms, Paragraphs.Count " + tPara + " ms, total " + w.ElapsedMilliseconds + " ms";
  }
  // Reads the story text once. Only a break not preceded by a paragraph mark is a candidate. Its range position is
  // the text index when the character there is the break; otherwise the k-th break is found with MoveUntil.
  public static string Hybrid(object document) {
    var doc = (Word.Document)document; var watch = Stopwatch.StartNew();
    var story = doc.StoryRanges[Word.WdStoryType.wdMainTextStory]; var text = story.Text; var read = watch.ElapsedMilliseconds;
    var found = new StringBuilder(); int breaks = 0, candidates = 0, walked = 0; object ff = "\f";
    for (var i = text.IndexOf('\f'); i >= 0; i = text.IndexOf('\f', i + 1)) {
      breaks++;
      if (i > 0 && text[i - 1] == '\r') continue;
      candidates++;
      var p = story.Start + i;
      if (doc.Range(p, p + 1).Text != "\f") {
        var r = doc.Range(story.Start, story.Start); var k = 0;
        while (true) { r.MoveUntil(ref ff); walked++; if (doc.Range(r.Start, r.Start + 1).Text != "\f") { p = -1; break; } if (++k == breaks) { p = r.Start; break; } r.SetRange(r.Start + 1, r.Start + 1); }
        if (p < 0) { found.Append(" LOST@" + i); continue; }
      }
      var b = doc.Range(p, p + 1);
      if (b.Paragraphs[1].Range.End == p + 1 && b.Sections[1].Range.End != p + 1) found.Append(" FLAG@" + p);
    }
    return "breaks " + breaks + ", candidates " + candidates + ", MoveUntil calls " + walked + ";" + found + "; text read " + read + " ms, total " + watch.ElapsedMilliseconds + " ms";
  } }
'@

function Get-MoveUntilWalk($doc) { [PageBreakDetection]::Walk($doc.psobject.BaseObject) }

function Get-XmlBreaks($doc) {
    $w = [Diagnostics.Stopwatch]::StartNew(); $xml = $doc.StoryRanges.Item(1).WordOpenXML; $t = $w.ElapsedMilliseconds
    $page = ([regex]::Matches($xml, '<w:br w:type="page"/>')).Count; $sect = ([regex]::Matches($xml, '<w:sectPr')).Count
    $text = $doc.StoryRanges.Item(1).Text; $ff = ($text.ToCharArray() | Where-Object { $_ -eq [char]12 }).Count
    "page br $page, sectPr $sect, FF in text $ff, XML $($xml.Length) characters in $t ms"
}

function Get-Formula($doc) { [PageBreakDetection]::Formula($doc.psobject.BaseObject) }

# P23-P27 use the clipboard; the parent saves its text first and puts it back at the end (other formats are lost).
function Set-ClipboardText([string]$text) { Add-Type -AssemblyName System.Windows.Forms; [Windows.Forms.Clipboard]::SetText($text) }
function Test-Paste([scriptblock]$paste, [string]$before = '') {
    $d = $Word.Documents.Add()
    if ($before) { $d.Content.Text = "$before`rend"; $d.Range($before.Length + 1, $before.Length + 1).Select() }
    Step 'paste' { & $paste; 'ok' }
    Show-And-Test $d
}

$cases = [ordered]@{
    P1 = @('Content.Text a<CR>x<FF><CR>b (the issue)', { $d = $Word.Documents.Add(); $d.Content.Text = "a`rx$FF`rb"; Show-And-Test $d })
    P2 = @('Content.Text a<CR>x<FF>y<CR>b', { $d = $Word.Documents.Add(); $d.Content.Text = "a`rx$($FF)y`rb"; Show-And-Test $d })
    P3 = @('Content.Text abc<FF>second (control, no paragraph mark after the break)', { $d = $Word.Documents.Add(); $d.Content.Text = "abc$($FF)second"; Show-And-Test $d })
    P4 = @('Range.InsertAfter a<CR>x<FF><CR>b on an empty document', { $d = $Word.Documents.Add(); $d.Range(0, 0).InsertAfter("a`rx$FF`rb"); Show-And-Test $d })
    P5 = @('Range.Text of 3-4 (y) set to <FF> in a<CR>xy<CR>b', { $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb"; $d.Range(3, 4).Text = $FF; Show-And-Test $d })
    P6 = @('Selection.TypeText a<CR>x<FF><CR>b', { $d = $Word.Documents.Add(); $Word.Selection.TypeText("a`rx$FF`rb"); Show-And-Test $d })
    P7 = @('Find and replace y with ^m in a<CR>xy<CR>b', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb"
        Step 'replace' { $f = $d.Content.Find; $f.ClearFormatting(); $f.Replacement.ClearFormatting(); $f.Execute('y', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2) }
        Show-And-Test $d })
    P8 = @('Find and replace y with ^12 in a<CR>xy<CR>b', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb"
        Step 'replace' { $f = $d.Content.Find; $f.ClearFormatting(); $f.Replacement.ClearFormatting(); $f.Execute('y', $false, $false, $false, $false, $false, $true, 0, $false, '^12', 2) }
        Show-And-Test $d })
    P9 = @('InsertBreak(7) between x and y in a<CR>xy<CR>b (Ctrl+Enter mid-paragraph)', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb"; $d.Range(3, 3).Select(); $Word.Selection.InsertBreak(7); Show-And-Test $d })
    P10 = @('InsertBreak(7) at the end of x in a<CR>x<CR>b, then TypeText y', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rx`rb"; $d.Range(3, 3).Select(); $Word.Selection.InsertBreak(7); $Word.Selection.TypeText('y'); Show-And-Test $d })
    P11 = @('Compatibility mode 14 (Word 2010), InsertBreak(7) between x and y', {
        $d = $Word.Documents.Add(); $d.SetCompatibilityMode(14); $d.Content.Text = "a`rxy`rb"; $d.Range(3, 3).Select(); $Word.Selection.InsertBreak(7)
        Step 'CompatibilityMode' { $d.CompatibilityMode }; Show-And-Test $d })
    P12 = @('Compatibility mode 11 (Word 2003), InsertBreak(7) between x and y', {
        $d = $Word.Documents.Add(); $d.SetCompatibilityMode(11); $d.Content.Text = "a`rxy`rb"; $d.Range(3, 3).Select(); $Word.Selection.InsertBreak(7)
        Step 'CompatibilityMode' { $d.CompatibilityMode }; Show-And-Test $d })
    P13 = @('Content.Text a<CR>x<FF><CR>b saved as docx (before any Revisions read), reopened', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rx$FF`rb"; Show-Doc $d
        $path = Join-Path $work 'p13.docx'
        Step 'save' { $d.SaveAs2([string]$path, 16); $d.Close(0); 'saved' } 60000
        if (Test-Path $path) { "  saved body: $(Get-BodyXml $path)" }
        $r = $null; Step 'open' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000
        if ($script:r) { Show-And-Test $script:r 'reopened' } })
    P14 = @('docx: a | x + page break run | b (a break at the end of a paragraph, as python-docx run.add_break)', {
        $path = New-Docx 'p14.docx' ((P 'a') + '<w:p>' + (Run 'x') + $pageRun + '</w:p>' + (P 'b'))
        Step 'open' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000; Show-And-Test $script:r })
    P15 = @('docx: a | x + page break run + y | b', {
        $path = New-Docx 'p15.docx' ((P 'a') + '<w:p>' + (Run 'x') + $pageRun + (Run 'y') + '</w:p>' + (P 'b'))
        Step 'open' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000; Show-And-Test $script:r })
    P16 = @('docx: a | page break run alone (python-docx add_page_break) | b', {
        $path = New-Docx 'p16.docx' ((P 'a') + '<w:p>' + $pageRun + '</w:p>' + (P 'b'))
        Step 'open' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000; Show-And-Test $script:r })
    P17 = @('docx P14 and P15 inserted with InsertFile at the end of a new document', {
        $a = New-Docx 'p17a.docx' ((P 'a') + '<w:p>' + (Run 'x') + $pageRun + '</w:p>' + (P 'b'))
        $b = New-Docx 'p17b.docx' ((P 'c') + '<w:p>' + (Run 'x') + $pageRun + (Run 'y') + '</w:p>' + (P 'd'))
        $d = $Word.Documents.Add(); $d.Content.Text = 'start'
        Step 'InsertFile P14' { $d.Content.InsertParagraphAfter(); $e = $d.Content.End - 1; $d.Range($e, $e).InsertFile($a); 'ok' } 60000
        Step 'InsertFile P15' { $d.Content.InsertParagraphAfter(); $e = $d.Content.End - 1; $d.Range($e, $e).InsertFile($b); 'ok' } 60000
        Show-And-Test $d })
    P18 = @('docx P15 copied into a new document through FormattedText (no clipboard)', {
        $path = New-Docx 'p18.docx' ((P 'a') + '<w:p>' + (Run 'x') + $pageRun + (Run 'y') + '</w:p>' + (P 'b'))
        Step 'open' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000
        $d = $Word.Documents.Add(); $d.Content.Text = 'start'
        Step 'FormattedText' { $e = $d.Content.End - 1; $d.Range($e, $e).FormattedText = $script:r.Content.FormattedText; 'ok' }
        Show-And-Test $d 'target' })
    P19 = @('Plain text file a<CRLF>x<FF><CRLF>b opened and inserted with InsertFile', {
        $path = Join-Path $work 'p19.txt'; [IO.File]::WriteAllText($path, "a`r`nx$FF`r`nb`r`n", (New-Object Text.ASCIIEncoding))
        Step 'open' { $script:r = $Word.Documents.Open($path, $false, $false, $false, '', '', $false, '', '', 4); 'opened' } 60000
        Show-And-Test $script:r 'opened'
        if (-not $Killed) {
            $d = $Word.Documents.Add(); $d.Content.Text = 'start'
            Step 'InsertFile' { $d.Content.InsertParagraphAfter(); $e = $d.Content.End - 1; $d.Range($e, $e).InsertFile($path); 'ok' } 60000
            Show-And-Test $d 'inserted' } })
    P20 = @('RTF file a\par x\page\par b\par opened and inserted with InsertFile', {
        $path = Join-Path $work 'p20.rtf'; [IO.File]::WriteAllText($path, '{\rtf1\ansi a\par x\page\par b\par}', (New-Object Text.ASCIIEncoding))
        Step 'open' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000
        Show-And-Test $script:r 'opened'
        if (-not $Killed) {
            $d = $Word.Documents.Add(); $d.Content.Text = 'start'
            Step 'InsertFile' { $d.Content.InsertParagraphAfter(); $e = $d.Content.End - 1; $d.Range($e, $e).InsertFile($path); 'ok' } 60000
            Show-And-Test $d 'inserted' } })
    P21 = @('RTF file a\par x\page y\par b\par opened', {
        $path = Join-Path $work 'p21.rtf'; [IO.File]::WriteAllText($path, '{\rtf1\ansi a\par x\page y\par b\par}', (New-Object Text.ASCIIEncoding))
        Step 'open' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000
        Show-And-Test $script:r 'opened' })
    P22 = @('Content.Text a<CR>x<FF><CR>b: which reads hang (Paragraphs, Range.Text, Range.Revisions of paragraph 4, TrackRevisions)', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rx$FF`rb"
        Step 'TrackRevisions' { $d.TrackRevisions }
        Step 'Paragraphs.Count' { $d.Paragraphs.Count }
        Step 'last paragraph Revisions.Count' { $d.Paragraphs.Last.Range.Revisions.Count }
        Step 'Range(0,1).Revisions.Count' { $d.Range(0, 1).Revisions.Count } })
    P23 = @('Clipboard text a<CRLF>x<FF><CRLF>b pasted with Selection.Paste', { Set-ClipboardText "a`r`nx$FF`r`nb"; Test-Paste { $Word.Selection.Paste() } })
    P24 = @('Clipboard text a<CRLF>x<FF><CRLF>b pasted with PasteSpecial as unformatted text', { Set-ClipboardText "a`r`nx$FF`r`nb"; Test-Paste { $Word.Selection.PasteSpecial([Type]::Missing, $false, 0, $false, 2) } })
    P25 = @('Clipboard text a<CRLF>x<FF><CRLF>b pasted with PasteAndFormat (keep text only)', { Set-ClipboardText "a`r`nx$FF`r`nb"; Test-Paste { $Word.Selection.PasteAndFormat(22) } })
    P26 = @('Clipboard text a<LF>x<FF><LF>b (Unix line ends) pasted with Selection.Paste', { Set-ClipboardText "a`nx$FF`nb"; Test-Paste { $Word.Selection.Paste() } })
    P27 = @('Clipboard text x<FF><CRLF>y pasted with Selection.Paste between two paragraphs', { Set-ClipboardText "x$FF`r`ny"; Test-Paste { $Word.Selection.Paste() } 'start' })
    P28 = @('Detection on the Content.Text state: find ^m, then the paragraph and section ends of each match', { $d = New-HangDoc; Find-Breaks $d; Test-Revisions $d })
    P29 = @('Detection on the find-and-replace state (P7)', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb"
        $f = $d.Content.Find; [void]$f.Execute('y', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2)
        Find-Breaks $d; Test-Revisions $d })
    P30 = @('Detection with a page break from InsertBreak(7) and a next-page section break from InsertBreak(2)', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rx`ry`rb"; $d.Range(3, 3).Select(); $Word.Selection.InsertBreak(7)
        $e = $d.Paragraphs.Item($d.Paragraphs.Count - 1).Range.End - 1; $d.Range($e, $e).Select(); $Word.Selection.InsertBreak(2)
        Show-Doc $d; Find-Breaks $d; Test-Revisions $d })
    P31 = @('Paragraph XML of the hanging (P1) state', { $d = New-HangDoc; Step 'paragraph 2 WordOpenXML body' { Get-ParagraphXml $d.Paragraphs.Item(2).Range }; Test-Revisions $d })
    P32 = @('Paragraph XML of the find-and-replace (P7) state', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb"
        $f = $d.Content.Find; [void]$f.Execute('y', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2)
        Step 'paragraph 2 WordOpenXML body' { Get-ParagraphXml $d.Paragraphs.Item(2).Range }; Test-Revisions $d })
    P33 = @('Detection time: 3000 paragraphs with 50 page breaks from InsertBreak(7), and with none', {
        $d = $Word.Documents.Add(); $d.Content.Text = ((1..3000 | ForEach-Object { "line $_" }) -join "`r")
        Step 'no breaks: find' { $w = [Diagnostics.Stopwatch]::StartNew(); $n = @(Find-BreakList $d).Count; "$n matches in $($w.ElapsedMilliseconds) ms" }
        Step 'insert 50 breaks' { foreach ($i in 1..50) { $p = $d.Paragraphs.Item($i * 50).Range; $d.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }; 'ok' } 120000
        Step '50 breaks: find' { $w = [Diagnostics.Stopwatch]::StartNew(); $n = @(Find-BreakList $d).Count; "$n matches in $($w.ElapsedMilliseconds) ms" } 120000
        Step 'Revisions.Count' { $d.Revisions.Count } })
    P34 = @('Repair: the hanging state typed with TypeText, then one Undo', {
        $d = $Word.Documents.Add(); $d.Content.Text = "start`rend"; $d.Range(6, 6).Select(); $Word.Selection.TypeText("x$FF`ry")
        Show-Doc $d; Step 'Undo(1)' { $d.Undo(1) }; Show-And-Test $d })
    P35 = @('Repair: delete the page break (2-4 x<FF>, the FF at 3)', { $d = New-HangDoc; Step 'delete FF' { $d.Range(3, 4).Delete() }; Show-And-Test $d })
    P36 = @('Repair: delete the empty paragraph after the page break (4-5)', { $d = New-HangDoc; Step 'delete paragraph mark' { $d.Range(4, 5).Delete() }; Show-And-Test $d })
    P37 = @('Repair: delete the page break and insert one with InsertBreak(7) at 3', {
        $d = New-HangDoc; Step 'delete FF' { $d.Range(3, 4).Delete() }; Step 'InsertBreak' { $d.Range(3, 3).Select(); $Word.Selection.InsertBreak(7); 'ok' }; Show-And-Test $d })
    P38 = @('Word operation on the hanging state: TrackRevisions set to true', { $d = New-HangDoc; Step 'TrackRevisions = true' { $d.TrackRevisions = $true; $d.TrackRevisions }; Step 'type z with tracking on' { $d.Range(0, 0).InsertBefore('z'); 'ok' }; Show-Doc $d })
    P39 = @('Word operation on the hanging state: Revisions.AcceptAll', { $d = New-HangDoc; Step 'AcceptAll' { $d.Revisions.AcceptAll(); 'ok' } })
    P40 = @('Word operation on the hanging state: the vertical Reviewing Pane (SplitSpecial 20)', { $d = New-HangDoc; Step 'SplitSpecial' { $Word.ActiveWindow.View.SplitSpecial = 20; $Word.ActiveWindow.View.SplitSpecial } })
    P41 = @('Word operation on the hanging state: save as docx, then read Revisions of the document still open', {
        $d = New-HangDoc; $path = Join-Path $work 'p41.docx'
        Step 'save' { $d.SaveAs2([string]$path, 16); 'saved' } 60000
        Step 'Revisions.Count of the saved, still open document' { $d.Revisions.Count } })
    P42 = @('Candidate detection on the Content.Text state, then Save (not SaveAs2), then again', {
        $d = $Word.Documents.Add(); $path = Join-Path $work 'p42.docx'; $d.SaveAs2([string]$path, 16)
        $d.Content.Text = "a`rx$FF`rb"; Detect $d; Step 'Save' { $d.Save(); 'saved' } 60000; Detect $d 'after save'; Show-And-Test $d })
    P43 = @('Candidate detection on a TypeText state between paragraphs, then Save, then again', {
        $d = $Word.Documents.Add(); $path = Join-Path $work 'p43.docx'; $d.Content.Text = "start`rend"; $d.SaveAs2([string]$path, 16)
        $d.Range(6, 6).Select(); $Word.Selection.TypeText("x$FF`ry"); Detect $d; Step 'Save' { $d.Save(); 'saved' } 60000; Detect $d 'after save'; Show-And-Test $d })
    P44 = @('Candidate detection on the find-and-replace state (P7), then Save, then again', {
        $d = $Word.Documents.Add(); $path = Join-Path $work 'p44.docx'; $d.Content.Text = "a`rxy`rb"; $d.SaveAs2([string]$path, 16)
        $f = $d.Content.Find; [void]$f.Execute('y', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2)
        Detect $d; Step 'Save' { $d.Save(); 'saved' } 60000; Detect $d 'after save'; Show-And-Test $d })
    P45 = @('Candidate detection with a page break from InsertBreak(7) and a next-page section break from InsertBreak(2) (no flag expected)', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rx`ry`rb"; $d.Range(3, 3).Select(); $Word.Selection.InsertBreak(7)
        $e = $d.Paragraphs.Item($d.Paragraphs.Count - 1).Range.End - 1; $d.Range($e, $e).Select(); $Word.Selection.InsertBreak(2)
        Detect $d; Test-Revisions $d })
    P46 = @('Candidate detection with a PAGE field (codes hidden), hidden text, a footnote, a table, an inline equation and a content control before the hanging state', {
        $d = $Word.Documents.Add(); $d.Content.Text = "see  here`rhid den`rfoot`rcell`rmath`rctl`rend"
        $null = $d.Fields.Add($d.Range(4, 4), 33)
        $p = $d.Paragraphs.Item(2).Range; $d.Range($p.Start + 3, $p.Start + 4).Font.Hidden = $true
        $p = $d.Paragraphs.Item(3).Range; $null = $d.Footnotes.Add($d.Range($p.End - 1, $p.End - 1), [Type]::Missing, 'note')
        $p = $d.Paragraphs.Item(4).Range; $null = $d.Tables.Add($p, 1, 2)
        $p = $d.Paragraphs.Item($d.Paragraphs.Count - 2).Range; $m = $d.Range($p.Start, $p.End - 1); $null = $m.OMaths.Add($m)
        $p = $d.Paragraphs.Item($d.Paragraphs.Count - 1).Range; $null = $d.ContentControls.Add(1, $d.Range($p.Start, $p.End - 1))
        $e = $d.Content.End - 1; $d.Range($e, $e).InsertAfter("x$FF`ry")
        Show-Doc $d
        Step 'lengths' { $c = $d.Content; "Content $($c.Start)-$($c.End), Text length $($c.Text.Length)" }
        Detect $d; Test-Revisions $d })
    P47 = @('The hanging string typed into a text box: Revisions of the document', {
        $d = $Word.Documents.Add(); $d.Content.Text = 'body'
        $box = $d.Shapes.AddTextbox(1, 100, 100, 200, 100); $box.TextFrame.TextRange.Text = 'box'
        Step 'InsertAfter in the box' { $box.TextFrame.TextRange.InsertAfter("`rx$FF`ry"); Format-Text $box.TextFrame.TextRange.Text }
        Step 'box paragraphs' { foreach ($p in $box.TextFrame.TextRange.Paragraphs) { "[$($p.Range.Start)-$($p.Range.End) $(Format-Text $p.Range.Text)]" } }
        Test-Revisions $d })
    P48 = @('The hanging string in the primary header: Revisions of the document', {
        $d = $Word.Documents.Add(); $d.Content.Text = 'body'
        $h = $d.Sections.Item(1).Headers.Item(1).Range
        Step 'InsertAfter in the header' { $h.Text = 'head'; $h.InsertAfter("`rx$FF`ry"); Format-Text $d.Sections.Item(1).Headers.Item(1).Range.Text }
        Test-Revisions $d })
    P49 = @('Detection time: 10000 paragraphs, 50 page breaks from InsertBreak(7) and one section break', {
        $d = $Word.Documents.Add(); $d.Content.Text = ((1..10000 | ForEach-Object { "line $_" }) -join "`r")
        Step 'no breaks' { Get-Detection $d }
        Step 'insert breaks' { foreach ($i in 1..50) { $p = $d.Paragraphs.Item($i * 190).Range; $d.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }
            $p = $d.Paragraphs.Item(5000).Range; $d.Range($p.End - 1, $p.End - 1).Select(); $Word.Selection.InsertBreak(2); 'ok' } 180000
        Step '50 page breaks, 1 section break' { Get-Detection $d } 60000
        Test-Revisions $d })
    P50 = @('Repair: the hanging state saved, closed and reopened', {
        $d = $Word.Documents.Add(); $path = Join-Path $work 'p50.docx'; $d.SaveAs2([string]$path, 16); $d.Content.Text = "a`rx$FF`rb"
        Detect $d; Step 'Save and Close' { $d.Save(); $d.Close(0); 'ok' } 60000
        Step 'reopen' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000
        Detect $script:r 'reopened'; Show-And-Test $script:r 'reopened' })
    P51 = @('Repair: the hanging state in a saved document, saved under a new name with SaveAs2', {
        $d = $Word.Documents.Add(); $d.SaveAs2([string](Join-Path $work 'p51a.docx'), 16); $d.Content.Text = "a`rx$FF`rb"
        Step 'SaveAs2 new name' { $d.SaveAs2([string](Join-Path $work 'p51b.docx'), 16); 'saved' } 60000
        Detect $d 'after SaveAs2'; Show-And-Test $d })
    P52 = @('Repair: the hanging state in a new document, saved for the first time with SaveAs2 (as P41)', {
        $d = New-HangDoc; Step 'SaveAs2 first' { $d.SaveAs2([string](Join-Path $work 'p52.docx'), 16); 'saved' } 60000
        Detect $d 'after first save'; Show-And-Test $d })
    P53 = @('Repair: the find-and-replace state (P7) saved, closed and reopened', {
        $d = $Word.Documents.Add(); $path = Join-Path $work 'p53.docx'; $d.Content.Text = "a`rxy`rb"; $d.SaveAs2([string]$path, 16)
        $f = $d.Content.Find; [void]$f.Execute('y', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2)
        Detect $d; Step 'Save and Close' { $d.Save(); $d.Close(0); 'ok' } 60000
        Step 'reopen' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000
        Detect $script:r 'reopened'; Show-And-Test $script:r 'reopened' })
    P54 = @('Repair: the find-and-replace state (P7) in a saved document, saved under a new name', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb"; $d.SaveAs2([string](Join-Path $work 'p54a.docx'), 16)
        $f = $d.Content.Find; [void]$f.Execute('y', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2)
        Step 'SaveAs2 new name' { $d.SaveAs2([string](Join-Path $work 'p54b.docx'), 16); 'saved' } 60000
        Detect $d 'after SaveAs2'; Show-And-Test $d })
    P55 = @('Positions: the P46 document read with TextRetrievalMode (field codes, hidden text) set on the story range', {
        $d = New-MixedDoc
        foreach ($mode in @(@($false, $false), @($true, $false), @($false, $true), @($true, $true))) {
            $name = "codes $($mode[0]) hidden $($mode[1])"
            Step $name { $c = $d.StoryRanges.Item(1); $c.TextRetrievalMode.IncludeFieldCodes = $mode[0]; $c.TextRetrievalMode.IncludeHiddenText = $mode[1]
                $t = $c.Text; "story $($c.Start)-$($c.End), text length $($t.Length), FF at $($t.IndexOf([char]12)): $(Format-Text $t)" } }
        Step 'C# detection, codes and hidden text included' { [PageBreakDetection]::Detect($d.psobject.BaseObject, $true, $true) }
        Step 'C# detection, codes and hidden text not included' { [PageBreakDetection]::Detect($d.psobject.BaseObject, $false, $false) }
        Test-Revisions $d })
    P56 = @('Positions: Range.MoveUntil(U+000C) from the story start, on the hanging state', {
        $d = New-HangDoc; Step 'MoveUntil' { $r = $d.Range(0, 0); $n = $r.MoveUntil($FF); "moved $n, at $($r.Start)-$($r.End)" } })
    P57 = @('C# detection time: 10000 paragraphs, 50 page breaks and one section break; then 300 page breaks', {
        $d = $Word.Documents.Add(); $d.Content.Text = ((1..10000 | ForEach-Object { "line $_" }) -join "`r")
        Step 'no breaks' { [PageBreakDetection]::Detect($d.psobject.BaseObject, $true, $true) }
        Step 'insert 50 breaks' { foreach ($i in 1..50) { $p = $d.Paragraphs.Item($i * 190).Range; $d.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }
            $p = $d.Paragraphs.Item(5000).Range; $d.Range($p.End - 1, $p.End - 1).Select(); $Word.Selection.InsertBreak(2); 'ok' } 180000
        Step '51 breaks' { [PageBreakDetection]::Detect($d.psobject.BaseObject, $true, $true) } 60000
        Step '51 breaks, again' { [PageBreakDetection]::Detect($d.psobject.BaseObject, $true, $true) } 60000
        Step 'insert 250 more breaks' { foreach ($i in 1..250) { $p = $d.Paragraphs.Item($i * 40 + 7).Range; $d.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }; 'ok' } 600000
        Step '301 breaks' { [PageBreakDetection]::Detect($d.psobject.BaseObject, $true, $true) } 60000
        Test-Revisions $d })
    P58 = @('C# detection on the hanging state and the mixed document with the hanging state', {
        $d = New-HangDoc; Step 'hanging state' { [PageBreakDetection]::Detect($d.psobject.BaseObject, $true, $true) }
        $m = New-MixedDoc; Step 'mixed document' { [PageBreakDetection]::Detect($m.psobject.BaseObject, $true, $true) } })
    P59 = @('Repeat of P41: the hanging state, SaveAs2 first save, Revisions without other reads', {
        $d = New-HangDoc; Step 'SaveAs2 first' { $d.SaveAs2([string](Join-Path $work 'p59.docx'), 16); 'saved' } 60000; Test-Revisions $d })
    P60 = @('The hanging state, SaveAs2 first save, the paragraph of the page break read, then Revisions', {
        $d = New-HangDoc; Step 'SaveAs2 first' { $d.SaveAs2([string](Join-Path $work 'p60.docx'), 16); 'saved' } 60000
        Step 'paragraph of the FF' { $d.Range(3, 4).Paragraphs.Item(1).Range.End }; Test-Revisions $d })
    P61 = @('The hanging state, Revisions read first with no other read', { $d = New-HangDoc; Test-Revisions $d })
    P62 = @('The hanging state, 5 s of idle time (background repagination), then Revisions', { $d = New-HangDoc; Start-Sleep -Seconds 5; Test-Revisions $d })
    P63 = @('The hanging state, the paragraph of the page break read, 5 s idle, then Revisions', {
        $d = New-HangDoc; Step 'paragraph of the FF' { $d.Range(3, 4).Paragraphs.Item(1).Range.End }; Start-Sleep -Seconds 5; Test-Revisions $d })
    P64 = @('MoveUntil walk over the mixed document and a document without page breaks (end behaviour)', {
        $d = New-MixedDoc; Step 'walk mixed' { Get-MoveUntilWalk $d }
        $e = $Word.Documents.Add(); $e.Content.Text = "a`rb"; Step 'walk none' { Get-MoveUntilWalk $e } })
    P65 = @('MoveUntil walk detection on the hanging state, then Revisions', { $d = New-HangDoc; Step 'walk' { Get-MoveUntilWalk $d }; Test-Revisions $d })
    P66 = @('C# MoveUntil detection time: 10000 paragraphs with 51 and 301 breaks', {
        $d = $Word.Documents.Add(); $d.Content.Text = ((1..10000 | ForEach-Object { "line $_" }) -join "`r")
        Step 'no breaks' { [PageBreakDetection]::Walk($d.psobject.BaseObject) }
        Step 'insert 50 breaks' { foreach ($i in 1..50) { $p = $d.Paragraphs.Item($i * 190).Range; $d.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }
            $p = $d.Paragraphs.Item(5000).Range; $d.Range($p.End - 1, $p.End - 1).Select(); $Word.Selection.InsertBreak(2); 'ok' } 180000
        Step '51 breaks' { [PageBreakDetection]::Walk($d.psobject.BaseObject) } 60000
        Step 'insert 250 more breaks' { foreach ($i in 1..250) { $p = $d.Paragraphs.Item($i * 40 + 7).Range; $d.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }; 'ok' } 600000
        Step '301 breaks' { [PageBreakDetection]::Walk($d.psobject.BaseObject) } 60000
        Step 'mixed document with the hanging state' { [PageBreakDetection]::Walk((New-MixedDoc).psobject.BaseObject) } })
    P67 = @('The hanging state, Document.Revisions.Count read first (no range read)', { $d = New-HangDoc; Step 'Document.Revisions.Count' { $d.Revisions.Count }; Step 'Range(0,1).Revisions.Count' { $d.Range(0, 1).Revisions.Count } })
    P68 = @('C# hybrid detection time (text read, candidates not preceded by a paragraph mark, MoveUntil only on a mismatch): 1000 and 10000 paragraphs', {
        $d = $Word.Documents.Add(); $d.Content.Text = ((1..1000 | ForEach-Object { "line $_" }) -join "`r")
        Step '1000 paragraphs, no breaks' { [PageBreakDetection]::Hybrid($d.psobject.BaseObject) }
        Step 'insert 20 breaks' { foreach ($i in 1..20) { $p = $d.Paragraphs.Item($i * 45).Range; $d.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }; 'ok' } 120000
        Step '1000 paragraphs, 20 breaks' { [PageBreakDetection]::Hybrid($d.psobject.BaseObject) }
        $e = $Word.Documents.Add(); $e.Content.Text = ((1..10000 | ForEach-Object { "line $_" }) -join "`r")
        Step 'insert 300 breaks and a section break' { foreach ($i in 1..300) { $p = $e.Paragraphs.Item($i * 33).Range; $e.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }
            $p = $e.Paragraphs.Item(5000).Range; $e.Range($p.End - 1, $p.End - 1).Select(); $Word.Selection.InsertBreak(2); 'ok' } 600000
        Step '10000 paragraphs, 301 breaks' { [PageBreakDetection]::Hybrid($e.psobject.BaseObject) } 60000
        Step 'mixed document with the hanging state' { [PageBreakDetection]::Hybrid((New-MixedDoc).psobject.BaseObject) }
        Step 'hanging state' { [PageBreakDetection]::Hybrid((New-HangDoc).psobject.BaseObject) } })
    P69 = @('Content.Text a<CR>x<CR><FF><CR>b (the page break after a paragraph mark)', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rx`r$FF`rb"; Show-Doc $d; Step 'story XML breaks' { Get-XmlBreaks $d }; Test-Revisions $d })
    P70 = @('Story XML page breaks of the hanging states P1 and P2, and of a docx x + break + y', {
        $d = New-HangDoc; Step 'P1 XML breaks' { Get-XmlBreaks $d }
        $e = $Word.Documents.Add(); $e.Content.Text = "a`rx$($FF)y`rb"; Step 'P2 XML breaks' { Get-XmlBreaks $e }
        $path = New-Docx 'p70.docx' ((P 'a') + '<w:p>' + (Run 'x') + $pageRun + (Run 'y') + '</w:p>' + (P 'b'))
        Step 'open' { $script:r = $Word.Documents.Open($path, $false, $false, $false); 'opened' } 60000; Step 'docx XML breaks' { Get-XmlBreaks $script:r } })
    P71 = @('Per-call times on 10000 paragraphs with 300 page breaks and a section break', {
        $e = $Word.Documents.Add(); $e.Content.Text = ((1..10000 | ForEach-Object { "line $_" }) -join "`r")
        Step 'insert 300 breaks and a section break' { foreach ($i in 1..300) { $p = $e.Paragraphs.Item($i * 33).Range; $e.Range($p.Start, $p.Start).Select(); $Word.Selection.InsertBreak(7) }
            $p = $e.Paragraphs.Item(5000).Range; $e.Range($p.End - 1, $p.End - 1).Select(); $Word.Selection.InsertBreak(2); 'ok' } 600000
        Step 'C# per-call times' { [PageBreakDetection]::Times($e.psobject.BaseObject) } 120000
        Step 'story XML breaks' { Get-XmlBreaks $e } 120000 })
    P72 = @('Paragraph count test (Paragraphs.Count against paragraph marks in the text plus section breaks) on many constructs', {
        $d = New-MixedDoc; Step 'mixed document with the hanging state' { Get-Formula $d }
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rb`rc`rd"; Step 'plain' { Get-Formula $d }
        $t = $d.Tables.Add($d.Paragraphs.Item(2).Range, 3, 3); $t.Cell(1, 1).Merge($t.Cell(1, 2)); $t.Cell(2, 2).Range.Text = "p`rq"
        $null = $t.Cell(3, 3).Tables.Add($t.Cell(3, 3).Range, 2, 2); Step 'tables: merged, nested, two paragraphs in a cell' { Get-Formula $d }
        $p = $d.Paragraphs.Item($d.Paragraphs.Count).Range; $d.Range($p.Start, $p.Start).InsertBefore("hidden`r"); $d.Range($p.Start, $p.Start + 7).Font.Hidden = $true
        Step 'a hidden paragraph (mark hidden, not shown)' { Get-Formula $d }
        $d = $Word.Documents.Add(); $d.Content.Text = "Head`rbody`rHead2`rmore"; $d.Paragraphs.Item(1).Style = -2; $d.Paragraphs.Item(3).Style = -2
        $null = $d.TablesOfContents.Add($d.Range(0, 0)); Step 'a table of contents field' { Get-Formula $d }
    })
    P75 = @('Paragraph count test: display equation, footnote, text box, content control over two paragraphs, tracked deleted paragraph', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb`rc"
        Step 'display equation' { $m = $d.Paragraphs.Item(2).Range; $m = $d.Range($m.Start, $m.End - 1); $null = $m.OMaths.Add($m); $d.OMaths.Item(1).Type = 0; Get-Formula $d }
        Step 'footnote' { $null = $d.Footnotes.Add($d.Range(1, 1)); $d.Footnotes.Item(1).Range.Text = "n1`rn2"; Get-Formula $d }
        Step 'text box' { $box = $d.Shapes.AddTextbox(1, 100, 100, 200, 100); $box.TextFrame.TextRange.Text = "b1`rb2"; Get-Formula $d }
        Step 'content control' { $n = $d.Paragraphs.Count; $null = $d.ContentControls.Add(1, $d.Range($d.Paragraphs.Item($n - 1).Range.Start, $d.Paragraphs.Item($n).Range.End - 1)); Get-Formula $d }
        Step 'tracked deleted paragraph' { $d.TrackRevisions = $true; $null = $d.Paragraphs.Item(1).Range.Delete(); $d.TrackRevisions = $false; Get-Formula $d } })
    P76 = @('Paragraph count test: section breaks, the find-and-replace state, the hanging states', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb"
        Step 'continuous section break inside a paragraph' { $d.Range(3, 3).Select(); $Word.Selection.InsertBreak(3); (Get-Formula $d) + ' ' + (Format-Text $d.Content.Text) }
        Step 'next-page section break at the end' { $e = $d.Content.End - 1; $d.Range($e, $e).Select(); $Word.Selection.InsertBreak(2); (Get-Formula $d) + ' ' + (Format-Text $d.Content.Text) }
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rxy`rb"
        Step 'find-and-replace state (P7)' { $f = $d.Content.Find; [void]$f.Execute('y', $false, $false, $false, $false, $false, $true, 0, $false, '^m', 2); Get-Formula $d }
        Step 'hanging state (P1)' { Get-Formula (New-HangDoc) }
        Step 'hanging state (P69)' { $e = $Word.Documents.Add(); $e.Content.Text = "a`rx`r$FF`rb"; Get-Formula $e }
        Step 'hanging state (P2)' { $e = $Word.Documents.Add(); $e.Content.Text = "a`rx$($FF)y`rb"; Get-Formula $e } })
    P73 = @('Paragraph count test time on 1000 and 10000 paragraphs', {
        $d = $Word.Documents.Add(); $d.Content.Text = ((1..1000 | ForEach-Object { "line $_" }) -join "`r"); Step '1000' { Get-Formula $d }; Step '1000 again' { Get-Formula $d }
        $d = $Word.Documents.Add(); $d.Content.Text = ((1..10000 | ForEach-Object { "line $_" }) -join "`r"); Step '10000' { Get-Formula $d }; Step '10000 again' { Get-Formula $d } })
    P74 = @('The hanging state in the main text: Revisions of a footnote range', {
        $d = New-HangDoc; $n = $d.Footnotes.Add($d.Range(1, 1), [Type]::Missing, 'note')
        Step 'footnote Revisions.Count' { $n.Range.Revisions.Count } })
    P77 = @('Paragraph count test: a content control over two paragraphs (plain document)', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rb`rc`rd"
        Step 'add rich text control over paragraphs 2-3' { $null = $d.ContentControls.Add(0, $d.Range($d.Paragraphs.Item(2).Range.Start, $d.Paragraphs.Item(3).Range.End - 1)); Format-Text $d.Content.Text }
        Step 'formula' { Get-Formula $d }
        Step 'add plain text control over paragraph 4' { $p = $d.Paragraphs.Item($d.Paragraphs.Count).Range; $null = $d.ContentControls.Add(1, $d.Range($p.Start, $p.End - 1)); Get-Formula $d } })
    P78 = @('Paragraph count test: tracked deleted paragraphs and a tracked inserted paragraph', {
        $d = $Word.Documents.Add(); $d.Content.Text = "a`rb`rc`rd"
        Step 'delete paragraph 2 tracked' { $d.TrackRevisions = $true; $null = $d.Paragraphs.Item(2).Range.Delete(); $d.TrackRevisions = $false; (Get-Formula $d) + ' ' + (Format-Text $d.Content.Text) }
        Step 'insert a paragraph tracked' { $d.TrackRevisions = $true; $d.Range(0, 0).InsertBefore("new`r"); $d.TrackRevisions = $false; (Get-Formula $d) + ' ' + (Format-Text $d.Content.Text) }
        Step 'delete a page break paragraph tracked' { $e = $d.Content.End - 1; $d.Range($e, $e).Select(); $Word.Selection.InsertBreak(7); $n = $d.Paragraphs.Count
            $d.TrackRevisions = $true; $null = $d.Paragraphs.Item($n - 1).Range.Delete(); $d.TrackRevisions = $false; (Get-Formula $d) + ' ' + (Format-Text $d.Content.Text) }
        Step 'Revisions.Count' { $d.Revisions.Count } })
}

$cases['setup'] = @('the empty .docx the docx cases start from, saved by Word', {
    Step 'Word build' { $Word.Build }
    Step 'add' { $script:empty = $Word.Documents.Add(); $script:empty.Content.Text = 'empty'; 'ok' }
    Step 'save empty.docx' { $script:empty.SaveAs2([string](Join-Path $work 'empty.docx'), 16); 'ok' } 30000
    Step 'close' { $script:empty.Close(0); 'ok' } })

if ($Single) {
    $script:caseName = $Single; $script:r = $null
    "== $Single $($cases[$Single][0])"
    Start-Word
    try { & $cases[$Single][1] }
    catch { "  CASE ERROR: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
    finally { Stop-Word }
    exit 0
}

$Case = @($Case | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Case) { $Case = @($cases.Keys | Where-Object { $_ -ne 'setup' }) }
foreach ($name in $Case) { if (-not $cases.Contains($name)) { throw "Unknown case: $name" } }

Add-Type -AssemblyName System.Windows.Forms
$savedClipboard = if ([Windows.Forms.Clipboard]::ContainsText()) { [Windows.Forms.Clipboard]::GetText() } else { $null }
try {
# Each case in a PowerShell of its own, so that a Word call that never returns ends only that case.
foreach ($name in @('setup') + $Case) {
    $out = Join-Path $work "out-$name.txt"
    $child = Start-Process powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Single', $name) `
        -RedirectStandardOutput $out -RedirectStandardError "$out.err" -NoNewWindow -PassThru
    if (-not $child.WaitForExit(150000)) {
        $child.Kill(); [void]$child.WaitForExit(10000)
        $pidFile = Join-Path $work "word-$name.pid"
        if (Test-Path $pidFile) { try { Stop-Process -Id ([int](Get-Content $pidFile)) -Force -ErrorAction Stop } catch { } }
        try { Add-Content -Path $out -Value '  CASE TIMEOUT: the case did not finish within 150 s; its PowerShell and Word were ended' }
        catch { '  CASE TIMEOUT: the case did not finish within 150 s (its output file is still locked)' }
    }
    Get-Content $out
    if ((Test-Path "$out.err") -and (Get-Item "$out.err").Length) { Get-Content "$out.err" | Select-Object -First 5 | ForEach-Object { "  stderr: $_" } }
    Start-Sleep -Seconds 2
}
}
finally {
    if ($null -ne $savedClipboard) { [Windows.Forms.Clipboard]::SetText($savedClipboard); 'clipboard text restored' } else { [Windows.Forms.Clipboard]::Clear(); 'clipboard cleared (it held no text)' }
}
'done'
