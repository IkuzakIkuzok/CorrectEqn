# Hand-written OMML for 20261228-tag-escapes (issue #43): can a propertyless m:box carry an & or a # inside an equation
# number (after the row's # separator, also inside a \label bookmark), and a # in the body of a numbered row (issue #47)?
# Writes case<i>.xml and cases.json into the folder given as the only argument, in the format of
# tools/render/omml-probe-cases.py; render them with
#   tools/render/Invoke-OmmlProbe.ps1 -OutDir <folder> -UseExistingCases -ShowXml B1,...
import json, sys, os

out = sys.argv[1]
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
M = 'http://schemas.openxmlformats.org/officeDocument/2006/math'

def esc(s): return s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
def r(t): return f'<m:r><m:t xml:space="preserve">{esc(t)}</m:t></m:r>'
def box(t): return f'<m:box><m:e>{r(t)}</m:e></m:box>'
def bm(*xs): return '<w:bookmarkStart w:id="0" w:name="CEq_e"/>' + ''.join(xs) + '<w:bookmarkEnd w:id="0"/>'
MAXDIST = '<m:eqArrPr><m:maxDist m:val="1"/></m:eqArrPr>'
def eqarr(*rows, pr=MAXDIST): return f'<m:eqArr>{pr}' + ''.join('<m:e>' + ''.join(row) + '</m:e>' for row in rows) + '</m:eqArr>'

cases = []
def case(cid, label, body, keys=()): cases.append(dict(id=cid, label=label, body=body, keys=list(keys)))

case('B1', 'x # (a box(&) b)  [\\tag{a\\&b}]', eqarr([r('x'), r('#'), r('(a'), box('&'), r('b)')]), ['<m:box>'])
case('B2', 'x # ( bookmark[a box(&) b] )  [\\label{e}\\tag{a\\&b}]',
     eqarr([r('x'), r('#'), r('('), bm(r('a'), box('&'), r('b')), r(')')]), ['<m:box>', 'w:bookmarkStart'])
case('B3', 'x # (box(#) 1)  [\\tag{\\#1}]', eqarr([r('x'), r('#'), r('('), box('#'), r('1)')]), ['<m:box>'])
case('B4', 'x box(#) y # (1)  [x\\#y\\tag{1}]', eqarr([r('x'), box('#'), r('y'), r('#'), r('(1)')]), ['<m:box>'])
case('B5', 'align: a & = b # (x box(&) y) / c & = d # (2)',
     eqarr([r('a'), r('&'), r('='), r('b'), r('#'), r('(x'), box('&'), r('y)')],
           [r('c'), r('&'), r('='), r('d'), r('#'), r('(2)')]), ['<m:box>'])
case('B6', 'x # a box(&) b  [\\tag*{a\\&b}]', eqarr([r('x'), r('#'), r('a'), box('&'), r('b')]), ['<m:box>'])
case('B7', 'x # box(#) 1  [\\tag*{\\#1}]', eqarr([r('x'), r('#'), box('#'), r('1')]), ['<m:box>'])
case('B8', 'x # (box(&))  [\\tag{\\&}]', eqarr([r('x'), r('#'), r('('), box('&'), r(')')]), ['<m:box>'])
case('B9', 'x # ( bookmark[box(#)] )  [\\label{e}\\tag{\\#}]',
     eqarr([r('x'), r('#'), r('('), bm(box('#')), r(')')]), ['<m:box>', 'w:bookmarkStart'])
case('B10', 'unnumbered row: x box(#) y  [\\begin{gathered}x\\#y\\end{gathered}]', eqarr([r('x'), box('#'), r('y')], pr=''), ['<m:box>'])
case('B11', 'unnumbered row: x # y  [main: \\begin{gathered}x\\#y\\end{gathered}]', eqarr([r('x'), r('#'), r('y')], pr=''))
case('B12', 'reference: x # (a&b)  [main: \\tag{a&b}]', eqarr([r('x'), r('#'), r('(a&b)')]))

parts = []
for c in cases:
    parts.append(f'<w:p><w:r><w:t xml:space="preserve">{esc(c["id"] + ": " + c["label"])}</w:t></w:r></w:p>')
    parts.append(f'<w:p><m:oMathPara><m:oMath>{c["body"]}</m:oMath></m:oMathPara></w:p>')
doc = f'<w:document xmlns:w="{W}" xmlns:m="{M}"><w:body>{"".join(parts)}</w:body></w:document>'
pkg = ('<?xml version="1.0" standalone="yes"?><pkg:package xmlns:pkg="http://schemas.microsoft.com/office/2006/xmlPackage">'
       '<pkg:part pkg:name="/_rels/.rels" pkg:contentType="application/vnd.openxmlformats-package.relationships+xml"><pkg:xmlData>'
       '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" '
       'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
       '</Relationships></pkg:xmlData></pkg:part><pkg:part pkg:name="/word/document.xml" '
       'pkg:contentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"><pkg:xmlData>'
       + doc + '</pkg:xmlData></pkg:part></pkg:package>')
head = pkg[:pkg.index('<w:body>') + len('<w:body>')]
tail = pkg[pkg.index('</w:body>'):]
for i, c in enumerate(cases):
    open(os.path.join(out, f'case{i}.xml'), 'w', encoding='utf-8').write(head + parts[2 * i] + parts[2 * i + 1] + tail)
json.dump([dict(id=c['id'], label=c['label'], keys=c['keys']) for c in cases], open(os.path.join(out, 'cases.json'), 'w', encoding='utf-8'), ensure_ascii=False)
print(len(cases), 'cases')
