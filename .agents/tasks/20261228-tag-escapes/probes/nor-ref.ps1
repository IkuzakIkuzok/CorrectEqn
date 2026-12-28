# Probe for 20261228-tag-escapes (issue #43): the text of an equation number as a normal-text (m:nor) run instead of a
# math run. Does Word draw an & or a # in it after the row's # separator, does a \label bookmark around it survive, and
# what does a REF field to it show? A copy of bookmark-ref.ps1 with other cases, which also draws each equation
# (neq-<n>.png). Each case goes into its own new document: one display equation (an m:eqArr row numbered after #), then
# a paragraph "ref [" REF <name> \h \* CHARFORMAT "]". Reported after insertion and again after saving as .docx and
# reopening: whether the bookmark exists, its range text, the REF result after Fields.Update, and the row's structure;
# after reopening also the REF result's body XML and a picture of the reference paragraph with the field unlinked
# (nref-<n>.png). Results in result-nor-ref.txt; progress-nor-ref.log has one line per step. Close Word first.
$ErrorActionPreference = 'Stop'
if (Get-Process WINWORD -ErrorAction SilentlyContinue) { throw 'Close Word first: the probe starts its own hidden Word.' }
$progress = Join-Path $PSScriptRoot 'progress-nor-ref.log'
function Step([string]$what) { Add-Content -LiteralPath $progress -Value ('{0:HH:mm:ss} {1}' -f (Get-Date), $what) }
$W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
$M = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
function Esc([string]$s) { $s.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;') }
function MRun([string]$t) { "<m:r><m:t xml:space=`"preserve`">$(Esc $t)</m:t></m:r>" }
function MBox([string]$t) { "<m:box><m:e>$(MRun $t)</m:e></m:box>" }
function MBm([string]$inner) { "<w:bookmarkStart w:id=`"0`" w:name=`"CEq_e`"/>$inner<w:bookmarkEnd w:id=`"0`"/>" }
function MRow([string]$inner) { "<m:eqArr><m:eqArrPr><m:maxDist m:val=`"1`"/></m:eqArrPr><m:e>$inner</m:e></m:eqArr>" }
function MNor([string]$t) { "<m:r><m:rPr><m:nor/></m:rPr><m:t xml:space=`"preserve`">$(Esc $t)</m:t></m:r>" }
$cases = [ordered]@{
    'N1 nor (a&b)'                     = MRow ((MRun 'x') + (MRun '#') + (MNor '(a&b)'))
    'N2 nor (#1)'                      = MRow ((MRun 'x') + (MRun '#') + (MNor '(#1)'))
    'N3 nor (&)'                       = MRow ((MRun 'x') + (MRun '#') + (MNor '(&)'))
    'N4 tag* nor a&b'                  = MRow ((MRun 'x') + (MRun '#') + (MNor 'a&b'))
    'N5 tag* nor #1'                   = MRow ((MRun 'x') + (MRun '#') + (MNor '#1'))
    'N6 tag* nor & alone'              = MRow ((MRun 'x') + (MRun '#') + (MNor '&'))
    'N7 nor (A)'                       = MRow ((MRun 'x') + (MRun '#') + (MNor '(A)'))
    'N8 ( BM[nor a&b] )'               = MRow ((MRun 'x') + (MRun '#') + (MRun '(') + (MBm (MNor 'a&b')) + (MRun ')'))
    'N9 ( BM[nor &] )'                 = MRow ((MRun 'x') + (MRun '#') + (MRun '(') + (MBm (MNor '&')) + (MRun ')'))
    'N10 ( BM[nor #] )'                = MRow ((MRun 'x') + (MRun '#') + (MRun '(') + (MBm (MNor '#')) + (MRun ')'))
    'N11 nor( BM[nor a&b] nor)'        = MRow ((MRun 'x') + (MRun '#') + (MNor '(') + (MBm (MNor 'a&b')) + (MNor ')'))
    'N12 ( BM[nor A] )'                = MRow ((MRun 'x') + (MRun '#') + (MRun '(') + (MBm (MNor 'A')) + (MRun ')'))
    'N13 tag* BM[nor #1]'              = MRow ((MRun 'x') + (MRun '#') + (MBm (MNor '#1')))
}
function Package([string]$body) {
    $field = '<w:p><w:r><w:t xml:space="preserve">ref [</w:t></w:r><w:fldSimple w:instr=" REF CEq_e \h \* CHARFORMAT "><w:r><w:t>?</w:t></w:r></w:fldSimple><w:r><w:t>]</w:t></w:r></w:p>'
    $doc = "<w:document xmlns:w=`"$W`" xmlns:m=`"$M`"><w:body><w:p><m:oMathPara><m:oMath>$body</m:oMath></m:oMathPara></w:p>$field</w:body></w:document>"
    '<?xml version="1.0" standalone="yes"?><pkg:package xmlns:pkg="http://schemas.microsoft.com/office/2006/xmlPackage">' +
    '<pkg:part pkg:name="/_rels/.rels" pkg:contentType="application/vnd.openxmlformats-package.relationships+xml"><pkg:xmlData>' +
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" ' +
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>' +
    '</Relationships></pkg:xmlData></pkg:part><pkg:part pkg:name="/word/document.xml" ' +
    'pkg:contentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"><pkg:xmlData>' +
    $doc + '</pkg:xmlData></pkg:part></pkg:package>'
}
function Show-Chars([string]$t) { ($t.ToCharArray() | ForEach-Object { if ([int]$_ -gt 126 -or [int]$_ -lt 32) { 'U+{0:X4}' -f [int]$_ } else { [string]$_ } }) -join '' }
function Show-Row($doc) {
    $xml = $doc.OMaths.Item(1).Range.WordOpenXML
    $x = [regex]::Match($xml, '<m:e>.*</m:e>').Value
    $x = [regex]::Replace($x, '<m:rPr>(?:(?!</m:rPr>).)*<m:nor/>(?:(?!</m:rPr>).)*</m:rPr>', 'nor')
    foreach ($t in 'w:rPr', 'm:rPr', 'm:ctrlPr', 'm:boxPr') { $x = [regex]::Replace($x, "<$t>.*?</$t>|<$t/>", '') }
    $x = [regex]::Replace($x, '<m:t(?: xml:space="preserve")?>(.*?)</m:t>', '[$1]')
    $x = [regex]::Replace($x, '<w:bookmarkStart [^>]*w:name="([^"]*)"[^>]*/>', '{BM $1 ')
    $x = [regex]::Replace($x, '<w:bookmarkEnd [^>]*/>', ' BM}')
    $x = $x -replace '</?m:r>', '' -replace '<m:box><m:e>', 'box(' -replace '</m:e></m:box>', ')'
    $x.Replace('&amp;', '&')
}
function State($doc) {
    $null = $doc.Fields.Update()
    $exists = $doc.Bookmarks.Exists('CEq_e')
    $text = if ($exists) { '[' + (Show-Chars $doc.Bookmarks.Item('CEq_e').Range.Text) + ']' } else { '-' }
    $ref = if ($doc.Fields.Count -ge 1) { '[' + (Show-Chars $doc.Fields.Item(1).Result.Text) + ']' } else { 'no field' }
    "bookmark $exists $text | REF $ref | row $(Show-Row $doc)"
}
$work = Join-Path ([IO.Path]::GetTempPath()) ('CorrectEqn-tag-escapes-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory $work
$out = @()
Step 'start'
$word = New-Object -ComObject Word.Application
try {
    $n = 0
    foreach ($name in $cases.Keys) {
        $n++
        Step "case $name"
        $doc = $word.Documents.Add()
        $doc.Range(0, 0).InsertXML((Package $cases[$name]))
        $inserted = State $doc
        Add-Type -AssemblyName System.Drawing
        $estream = New-Object IO.MemoryStream(, [byte[]]$doc.Paragraphs.Item(1).Range.EnhMetaFileBits)
        $emeta = New-Object System.Drawing.Imaging.Metafile($estream)
        $ebmp = New-Object System.Drawing.Bitmap(600, 80)
        $eg = [System.Drawing.Graphics]::FromImage($ebmp); $eg.Clear([System.Drawing.Color]::White)
        $escale = [Math]::Min(2.0, [Math]::Min(590 / [double]$emeta.Width, 70 / [double]$emeta.Height))
        $eg.DrawImage($emeta, 4, 4, [int]($emeta.Width * $escale), [int]($emeta.Height * $escale))
        $ebmp.Save((Join-Path $PSScriptRoot "neq-$n.png"), [System.Drawing.Imaging.ImageFormat]::Png); $eg.Dispose(); $ebmp.Dispose()
        $path = Join-Path $work "case$n.docx"
        $doc.SaveAs2([string]$path, 16)
        $doc.Close([ref]0)
        $doc = $word.Documents.Open([string]$path)
        $reopened = State $doc
        $result = $doc.Fields.Item(1).Result.WordOpenXML
        $result = [regex]::Match($result, '<w:body>.*</w:body>').Value
        foreach ($t in 'w:rPr', 'm:rPr', 'm:ctrlPr', 'w:pPr', 'w:sectPr', 'm:oMathParaPr') { $result = [regex]::Replace($result, "<$t>.*?</$t>|<$t/>", '') }
        $result = [regex]::Replace($result, ' w:rsid\w*="[^"]*"', '')
        # A picture of a range updates its fields in a copy without the bookmark, so draw the result unlinked.
        $doc.Fields.Item(1).Unlink()
        Add-Type -AssemblyName System.Drawing
        $stream = New-Object IO.MemoryStream(, [byte[]]$doc.Paragraphs.Item(2).Range.EnhMetaFileBits)
        $meta = New-Object System.Drawing.Imaging.Metafile($stream)
        $bmp = New-Object System.Drawing.Bitmap(600, 120)
        $g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::White)
        $scale = [Math]::Min(2.0, [Math]::Min(590 / [double]$meta.Width, 110 / [double]$meta.Height))
        $g.DrawImage($meta, 4, 4, [int]($meta.Width * $scale), [int]($meta.Height * $scale))
        $bmp.Save((Join-Path $PSScriptRoot "nref-$n.png"), [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
        $paragraphs = $doc.Paragraphs.Count
        $doc.Close([ref]0)
        $out += "$name"
        $out += "  inserted: $inserted"
        $out += "  reopened: $reopened"
        $out += "  paragraphs in the document: $paragraphs; REF result XML: $result"
        Step "done $name"
    }
}
finally { $word.Quit([ref]0); Step 'stopped'; Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
$out | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'result-nor-ref.txt') -Encoding UTF8
$out
