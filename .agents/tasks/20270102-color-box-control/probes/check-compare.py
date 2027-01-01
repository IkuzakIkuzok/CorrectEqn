# Reads the output of Compare-ConversionOutputs.ps1 -Readers and checks that every differing case differs only by
# m:boxPr elements that hold only an m:ctrlPr colour (V1). Usage: python check-compare.py <compare output>
import json, re, sys, xml.etree.ElementTree as ET
M = '{http://schemas.openxmlformats.org/officeDocument/2006/math}'
W = '{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
removed = 0
def norm(s):
    global removed
    s = s.strip()
    if not s.startswith('<'): return s
    root = ET.fromstring(s)
    for box in root.iter(M + 'box'):
        pr = box.find(M + 'boxPr')
        if (pr is not None and len(pr) == 1 and pr[0].tag == M + 'ctrlPr' and len(pr[0]) == 1
                and pr[0][0].tag == W + 'rPr' and [c.tag for c in pr[0][0]] == [W + 'color']):
            box.remove(pr); removed += 1
    return ET.tostring(root).decode()
text = open(sys.argv[1], encoding='utf-8', errors='replace').read()
cases = bad = 0
inputs = set()
for block in re.split(r'\n(?=--- )', text):
    if not block.startswith('--- '): continue
    cases += 1
    inputs.add(block.split('  [')[0][4:])
    lines = block.split('\n')
    base = [l[9:] for l in lines if l.startswith('baseline:')]
    cand = [l[10:] for l in lines if l.startswith('candidate:')]
    if len(base) != 1 or len(cand) != 1: bad += 1; print('unreadable:', lines[0]); continue
    a, c = base[0], cand[0]
    if a.strip().startswith('{'):
        ja, jc = json.loads(a), json.loads(c)
        for j in (ja, jc):
            for k in ('Paragraph', 'ApproximateParagraph'):
                if j.get(k): j[k] = norm(j[k])
        same = ja == jc
    else:
        same = norm(a) == norm(c)
    if not same: bad += 1; print('other difference:', lines[0])
print(f'{cases} differing cases, {len(inputs)} inputs, {removed} box control colours removed, {bad} other differences')
for source in sorted(inputs): print('  ' + source)
