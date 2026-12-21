# Writes the OMML probe cases used by tools/render/Invoke-OmmlProbe.ps1 (see docs/OMML-COVERAGE.md) into the folder given as
# the only argument: case<i>.xml, a Flat OPC package with a label paragraph and one equation paragraph per case, and
# cases.json, listing each case's id, label and the XML fragments expected to survive insertion and save.
import json, sys, os

out = sys.argv[1]
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
M = 'http://schemas.openxmlformats.org/officeDocument/2006/math'

def esc(s): return s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
def r(t, props=''):
    rpr = f'<m:rPr>{props}</m:rPr>' if props else ''
    return f'<m:r>{rpr}<m:t xml:space="preserve">{esc(t)}</m:t></m:r>'
def e(*xs, tag='e', arg=''): return f'<m:{tag}>{arg}{"".join(xs)}</m:{tag}>'
def val(name, v): return f'<m:{name} m:val="{v}"/>'
def frac(a, b, pr=''): return f'<m:f>{pr}{e(r(a), tag="num")}{e(r(b), tag="den")}</m:f>'
def tallfrac(): return frac('a+b', 'c')
def d(content, pr=''): return f'<m:d>{pr}{content}</m:d>'
def eqarr(rows, pr=''): return f'<m:eqArr>{pr}{"".join(e(*row) for row in rows)}</m:eqArr>'
def subsup(x, s, p, pr=''): return f'<m:sSubSup>{pr}{e(r(x))}{e(r(s), tag="sub")}{e(r(p), tag="sup")}</m:sSubSup>'

cases = []
def case(cid, label, body, keys=(), display=True, oMathArg='', paraPr=''):
    cases.append(dict(id=cid, label=label, body=body, keys=list(keys), display=display, arg=oMathArg, paraPr=paraPr))

# Reference: Word-built behavior check (stretching delimiter around a fraction).
case('REF', 'reference: d( f(a+b, c) )', d(e(tallfrac())))
# argSz (\scriptstyle, \displaystyle ...): on the whole oMath and on one argument.
case('ARGOM', 'argPr argSz=-1 directly in oMath (expect refusal)', r('x+') + tallfrac(), ['m:argSz'], oMathArg=f'<m:argPr>{val("argSz", "-1")}</m:argPr>')
for v in ['-2', '-1', '0', '1', '2']:
    case(f'ARG{v}', f'box(e argSz={v}): x + frac', '<m:box>' + e(r('x+') + tallfrac(), arg=f'<m:argPr>{val("argSz", v)}</m:argPr>') + '</m:box>', [f'm:argSz m:val="{v}"'] if v != '0' else [])
case('ARGE', 'numerator argSz=-1 (num smaller), den default', f'<m:f>{e(r("a+b"), tag="num", arg="<m:argPr>" + val("argSz", "-1") + "</m:argPr>")}{e(r("c"), tag="den")}</m:f>', ['m:argSz m:val="-1"'])
case('ARGI0', 'inline: text + frac (default)', r('x=') + tallfrac(), display=False)
case('ARGI1', 'inline: box(e argSz=1, frac) (dfrac in text?)', r('x=') + '<m:box>' + e(tallfrac(), arg=f'<m:argPr>{val("argSz", "1")}</m:argPr>') + '</m:box>', ['m:argSz m:val="1"'], display=False)
case('ARGI2', 'inline: frac wrapped in e with argSz=2', r('x=') + f'<m:d><m:dPr>{val("begChr", "")}{val("endChr", "")}</m:dPr>{e(tallfrac(), arg="<m:argPr>" + val("argSz", "2") + "</m:argPr>")}</m:d>', ['m:argSz m:val="2"'], display=False)
# Fraction types.
for t in ['bar', 'skw', 'lin', 'noBar']:
    case(f'F{t}', f'fPr type={t}', frac('a+b', 'c', f'<m:fPr>{val("type", t)}</m:fPr>'), [f'm:type m:val="{t}"'] if t != 'bar' else [])
# Compare fraction nesting in display and inline math, and in a matrix cell.
fnest1 = frac('1', 'x')
fnest2 = '<m:f>' + e(r('1'), tag='num') + e(r('1+') + fnest1, tag='den') + '</m:f>'
fnest3 = '<m:f>' + e(r('1'), tag='num') + e(r('1+') + fnest2, tag='den') + '</m:f>'
fnest = fnest1 + r(',') + fnest2 + r(',') + fnest3
case('FNEST', 'display: fractions at depths 1, 2, 3', fnest)
case('FNESTI', 'inline: fractions at depths 1, 2, 3', fnest, display=False)
case('FNESTM', 'display: fraction and matrix containing a fraction', fnest1 + r(',') + d(e('<m:m><m:mr>' + e(fnest1) + e(r('b')) + '</m:mr></m:m>')))
# Script-size fraction parts in display math, with native script references.
def bx(x): return '<m:box>' + e(x, arg='<m:argPr>' + val('argSz', '-1') + '</m:argPr>') + '</m:box>'
def partfrac(a, b, pr=''): return '<m:f>' + pr + e(a, tag='num') + e(b, tag='den') + '</m:f>'
def sub(x, y): return '<m:sSub>' + e(x) + e(y, tag='sub') + '</m:sSub>'
fpbox = partfrac(bx(r('1x')), bx(r('1x')))
fpref = r(',') + sub(r('y'), r('1x'))
case('FPBOX', 'display: nested fraction with script-size parts', partfrac(r('1'), r('1+') + fpbox) + fpref, ['m:argSz'])
case('FPBOXM', 'display: matrix fraction with script-size parts', d(e('<m:m><m:mr>' + e(fpbox) + '</m:mr></m:m>')) + fpref, ['m:argSz'])
case('FPBOX3', 'display: three levels with middle fraction parts boxed', partfrac(r('1'), r('1+') + partfrac(bx(r('1')), bx(r('1+') + frac('1x', '1x')))) + r(',') + sub(r('y'), sub(r('z'), r('1x'))), ['m:argSz'])
fpbinpr = '<m:fPr>' + val('type', 'noBar') + '</m:fPr>'
case('FPBIN', 'display: nested binomial with and without script-size parts', partfrac(r('1'), d(e(partfrac(bx(r('a')), bx(r('b')), fpbinpr)))) + r(',') + partfrac(r('1'), d(e(frac('a', 'b', fpbinpr)))), ['m:argSz'])
# Delimiters.
case('DGROW0', 'dPr grow=0 around a fraction', d(e(tallfrac()), f'<m:dPr>{val("grow", "0")}</m:dPr>'), ['m:grow m:val="0"'])
case('DSHPC', 'dPr shp=centered, content x^(2^2)/ low', d(e(f'<m:sSup>{e(r("x"))}{e(frac("2","3"), tag="sup")}</m:sSup>'), f'<m:dPr>{val("shp", "centered")}</m:dPr>'), [])
case('DSHPM', 'dPr shp=match, same content', d(e(f'<m:sSup>{e(r("x"))}{e(frac("2","3"), tag="sup")}</m:sSup>'), f'<m:dPr>{val("shp", "match")}</m:dPr>'), ['m:shp m:val="match"'])
# Equation array properties, next to "x=".
rows = [[r('a')], [r('bb')], [r('ccc')]]
case('EQA', 'eqArr default (x= + 3 rows)', r('x=') + eqarr(rows))
for jc in ['top', 'bot']:
    case(f'EQJC{jc}', f'eqArrPr baseJc={jc}', r('x=') + eqarr(rows, f'<m:eqArrPr>{val("baseJc", jc)}</m:eqArrPr>'), [f'm:baseJc m:val="{jc}"'])
case('EQRSP2', 'eqArrPr rSpRule=2 (double)', r('x=') + eqarr(rows, f'<m:eqArrPr>{val("rSpRule", "2")}</m:eqArrPr>'), ['m:rSpRule m:val="2"'])
case('EQRSP3', 'eqArrPr rSpRule=3 rSp=720 (exact)', r('x=') + eqarr(rows, f'<m:eqArrPr>{val("rSpRule", "3")}{val("rSp", "720")}</m:eqArrPr>'), ['m:rSp m:val="720"'])
case('EQOBJ', 'eqArrPr objDist=1, rows with fractions', r('x=') + eqarr([[tallfrac()], [tallfrac()]], f'<m:eqArrPr>{val("objDist", "1")}</m:eqArrPr>'), ['m:objDist'])
# Matrix properties, in brackets.
mrows = [['a', 'bbb'], ['cc', 'd']]
def mtx(pr=''):
    return d(e(f'<m:m>{pr}' + ''.join('<m:mr>' + ''.join(e(r(c)) for c in row) + '</m:mr>' for row in mrows) + '</m:m>'), f'<m:dPr>{val("begChr", "[")}{val("endChr", "]")}</m:dPr>')
case('MDEF', 'matrix default', mtx())
case('MCSP', 'mPr cGpRule=3 cGp=720 (column gap exact)', mtx(f'<m:mPr>{val("cGpRule", "3")}{val("cGp", "720")}</m:mPr>'), ['m:cGp m:val="720"'])
case('MCS', 'mPr cSp=1440 (min column width)', mtx(f'<m:mPr>{val("cSp", "1440")}</m:mPr>'), ['m:cSp m:val="1440"'])
case('MRSP', 'mPr rSpRule=2 (double)', mtx(f'<m:mPr>{val("rSpRule", "2")}</m:mPr>'), ['m:rSpRule m:val="2"'])
case('MJC', 'mPr mcJc: col1 right, col2 left', mtx(f'<m:mPr><m:mcs><m:mc><m:mcPr>{val("count", "1")}{val("mcJc", "right")}</m:mcPr></m:mc><m:mc><m:mcPr>{val("count", "1")}{val("mcJc", "left")}</m:mcPr></m:mc></m:mcs></m:mPr>'), ['m:mcJc m:val="right"'])
case('MBASE', 'x= + matrix(no brackets) baseJc=top', r('x=') + f'<m:m><m:mPr>{val("baseJc", "top")}</m:mPr>' + ''.join('<m:mr>' + ''.join(e(r(c)) for c in row) + '</m:mr>' for row in mrows) + '</m:m>', ['m:baseJc m:val="top"'])
case('MPLC', 'mPr plcHide=1, one empty cell', f'<m:m><m:mPr>{val("plcHide", "1")}</m:mPr><m:mr>{e(r("a"))}<m:e/></m:mr><m:mr><m:e/>{e(r("d"))}</m:mr></m:m>', ['m:plcHide'])
case('MPLC0', 'matrix with empty cells, no plcHide', f'<m:m><m:mr>{e(r("a"))}<m:e/></m:mr><m:mr><m:e/>{e(r("d"))}</m:mr></m:m>')
# n-ary grow.
integrand = tallfrac()
case('NARY', 'nary int default, tall integrand', f'<m:nary><m:naryPr>{val("chr", "\u222b")}{val("subHide", "1")}{val("supHide", "1")}</m:naryPr><m:sub/><m:sup/>{e(d(e(integrand)))}</m:nary>')
case('NARYG', 'naryPr grow=1, same', f'<m:nary><m:naryPr>{val("chr", "\u222b")}{val("grow", "1")}{val("subHide", "1")}{val("supHide", "1")}</m:naryPr><m:sub/><m:sup/>{e(d(e(integrand)))}</m:nary>', ['m:grow'])
# n-ary form (display or inline) by position, all with limLoc=undOvr.
sumab = '<m:nary><m:naryPr>' + val('chr', '∑') + val('limLoc', 'undOvr') + '</m:naryPr>' + e(r('i=1'), tag='sub') + e(r('n'), tag='sup') + e(r('a')) + '</m:nary>'
def over2(num, pr=''): return f'<m:f>{pr}{e(num, tag="num")}{e(r("2"), tag="den")}</m:f>'
case('NFTOP', 'n-ary undOvr at the top level', sumab)
case('NFNUM', 'n-ary undOvr in a fraction numerator', over2(sumab))
case('NFBOX', 'n-ary undOvr in box(argSz=1) in a fraction numerator', over2('<m:box>' + e(sumab, arg=f'<m:argPr>{val("argSz", "1")}</m:argPr>') + '</m:box>'), ['m:argSz m:val="1"'])
case('NFLIN', 'n-ary undOvr in a linear fraction numerator', over2(sumab, f'<m:fPr>{val("type", "lin")}</m:fPr>'), ['m:type m:val="lin"'])
case('NFD', 'n-ary undOvr in d( )', d(e(sumab)))
case('NFSUB', 'n-ary undOvr in a subscript', f'<m:sSub>{e(r("x"))}{e(sumab, tag="sub")}</m:sSub>')
# Phantoms: smash, lap, transp.
case('SQRT', 'sqrt( frac ) reference', f'<m:rad><m:radPr>{val("degHide", "1")}</m:radPr><m:deg/>{e(r("y") + tallfrac())}</m:rad>')
case('SMASH', 'sqrt( y + phant(show=1 zeroAsc zeroDesc, frac) ) = smash', f'<m:rad><m:radPr>{val("degHide", "1")}</m:radPr><m:deg/>{e(r("y") + "<m:phant><m:phantPr>" + val("zeroAsc", "1") + val("zeroDesc", "1") + "</m:phantPr>" + e(tallfrac()) + "</m:phant>")}</m:rad>', ['m:zeroAsc'])
case('LAP', 'a + phant(show=1 zeroWid, XYZ) + b = rlap', r('a') + '<m:phant><m:phantPr>' + val('zeroWid', '1') + '</m:phantPr>' + e(r('XYZ')) + '</m:phant>' + r('b'), ['m:zeroWid'])
case('TRANSP', 'a + phant(show=0 transp=1, XYZ) + b', r('a') + '<m:phant><m:phantPr>' + val('show', '0') + val('transp', '1') + '</m:phantPr>' + e(r('XYZ')) + '</m:phant>' + r('b'), ['m:transp'])
# Border box strikes and partial sides.
for p in ['strikeH', 'strikeV']:
    case(f'BB{p}', f'borderBox hide all + {p}', '<m:borderBox><m:borderBoxPr>' + ''.join(val(h, '1') for h in ['hideTop', 'hideBot', 'hideLeft', 'hideRight']) + val(p, '1') + '</m:borderBoxPr>' + e(r('abc')) + '</m:borderBox>', [f'm:{p}'])
case('BBLR', 'borderBox hideTop+hideBot (only sides)', '<m:borderBox><m:borderBoxPr>' + val('hideTop', '1') + val('hideBot', '1') + '</m:borderBoxPr>' + e(r('abc')) + '</m:borderBox>', ['m:hideTop'])
# Scripts.
case('SSS', 'sSubSup x_abc^d default', subsup('x', 'abc', 'd'))
case('SSSA', 'sSubSupPr alnScr=1', subsup('x', 'abc', 'd', f'<m:sSubSupPr>{val("alnScr", "1")}</m:sSubSupPr>'), ['m:alnScr'])
case('PRE0', 'CorrectEqn {}_6^14 C: sSubSup with empty base', '<m:sSubSup><m:e/>' + e(r('6'), tag='sub') + e(r('14'), tag='sup') + '</m:sSubSup>' + r('C'))
case('PRE', 'sPre _6^14 C', '<m:sPre>' + e(r('6'), tag='sub') + e(r('14'), tag='sup') + e(r('C')) + '</m:sPre>')
# Sideset: compare the empty operand with a hidden, zero-size phantom.
for cid, operand in [('SIDE0', ''), ('SIDE', '<m:phant><m:phantPr>' + val('show', '0') + val('zeroWid', '1') + val('zeroAsc', '1') + val('zeroDesc', '1') + '</m:phantPr><m:e/></m:phant>')]:
    core = '<m:nary><m:naryPr>' + val('chr', '\u2211') + val('limLoc', 'subSup') + val('subHide', '0') + val('supHide', '0') + '</m:naryPr>' + e(r('3'), tag='sub') + e(r('4'), tag='sup') + e(operand) + '</m:nary>'
    block = '<m:sPre>' + e(r('1'), tag='sub') + e(r('2'), tag='sup') + e(core) + '</m:sPre>'
    block = '<m:limLow>' + e(block) + e(r('i=1'), tag='lim') + '</m:limLow>'
    block = '<m:limUpp>' + e(block) + e(r('n'), tag='lim') + '</m:limUpp>'
    case(cid, 'sideset: ' + ('hidden zero phantom' if operand else 'empty operand (gap)'), block + r('x'), ['m:zeroWid'] if operand else [])
# Box.
case('BOX0', 'int f(x) d x (plain)', r('\u222bf(x)dx'))
case('BOXD', 'int f(x) box(diff=1, dx)', r('\u222bf(x)') + f'<m:box><m:boxPr>{val("diff", "1")}</m:boxPr>{e(r("dx"))}</m:box>', ['m:diff'])
case('BOXO', 'a box(opEmu=1, XYZ) b', r('a') + f'<m:box><m:boxPr>{val("opEmu", "1")}</m:boxPr>{e(r("XYZ"))}</m:box>' + r('b'), ['m:opEmu'])
case('BOXO2', 'box(opEmu) with sub under? sSub(box(opEmu XYZ), n)', f'<m:sSub><m:e><m:box><m:boxPr>{val("opEmu", "1")}</m:boxPr>{e(r("XYZ"))}</m:box></m:e>{e(r("n"), tag="sub")}</m:sSub>' + r('y'), ['m:opEmu'])
# Run properties.
case('LIT0', 'a+b (normal)', r('a+b'))
case('LIT', 'a, lit +, b', r('a') + r('+', '<m:lit/>') + r('b'), ['m:lit'])
case('BRK', 'display: long sum with m:brk before the 4th +', r('a+bbbbbbbb+cccccccc+') + r('dddddddd+eeeeeeee', '<m:brk/>'), ['m:brk'])
case('BRKA', 'display: m:brk alnAt=2', r('a=bbbbbbbb+cccccccc+') + r('dddddddd+eeeeeeee', '<m:brk m:alnAt="2"/>'), ['m:alnAt'])
case('ALN', 'display: brk + aln (align at =)', r('a') + r('=bbbbbbbb+cccccccc', '<m:aln/>') + r('+dddddddd', '<m:brk/>'), ['m:aln'])
case('BRK2', 'display: brk on a lone + run', r('a=bbbbbbbb+cccccccc') + r('+', '<m:brk/>') + r('dddddddd'), ['m:brk'])
case('BRK3', 'display: brk on a lone = run', r('a') + r('=', '<m:brk/>') + r('bbbbbbbb+cccccccc'), ['m:brk'])
case('BBV2', 'borderBox (sides shown) + strikeV + strikeH, tall content', '<m:borderBox><m:borderBoxPr>' + val('strikeV', '1') + val('strikeH', '1') + '</m:borderBoxPr>' + e(tallfrac()) + '</m:borderBox>', ['m:strikeV'])
# Paragraph justification.
for jc in ['left', 'right', 'centerGroup']:
    case(f'JC{jc}', f'oMathParaPr jc={jc}', r('x=1'), [f'm:jc m:val="{jc}"'], paraPr=f'<m:oMathParaPr>{val("jc", jc)}</m:oMathParaPr>')
# Group characters and accents with other characters.
for name, ch in [('OBRACKET', '\u23b4'), ('UBRACKET', '\u23b5'), ('OPAREN', '\u23dc'), ('OSHELL', '\u23e0')]:
    top = name.startswith('O')
    case(name, f'groupChr chr=U+{ord(ch):04X} pos={"top" if top else "bot"}', f'<m:groupChr><m:groupChrPr>{val("chr", ch)}{val("pos", "top" if top else "bot")}{val("vertJc", "bot" if top else "top")}</m:groupChrPr>{e(r("a+b+c"))}</m:groupChr>')
for name, ch in [('ACHECK', '\u030c'), ('AHAT', '\u0302'), ('ATILDE', '\u0303'), ('ABREVE', '\u0306'), ('AARC', '\u0311')]:
    case(name, f'acc chr=U+{ord(ch):04X} over abc', f'<m:acc><m:accPr>{val("chr", ch)}</m:accPr>{e(r("abc"))}</m:acc>')
case('UTILDE', 'groupChr chr=~ U+02DC pos=bot (utilde?)', f'<m:groupChr><m:groupChrPr>{val("chr", "\u02dc")}{val("pos", "bot")}{val("vertJc", "top")}</m:groupChrPr>{e(r("abc"))}</m:groupChr>')

parts = []
for c in cases:
    parts.append(f'<w:p><w:r><w:t xml:space="preserve">{esc(c["id"] + ": " + c["label"])}</w:t></w:r></w:p>')
    math = f'<m:oMath>{c["arg"]}{c["body"]}</m:oMath>'
    if c['display']:
        parts.append(f'<w:p><m:oMathPara>{c["paraPr"]}{math}</m:oMathPara></w:p>')
    else:
        parts.append(f'<w:p><w:r><w:t xml:space="preserve">text before </w:t></w:r>{math}<w:r><w:t xml:space="preserve"> text after</w:t></w:r></w:p>')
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
