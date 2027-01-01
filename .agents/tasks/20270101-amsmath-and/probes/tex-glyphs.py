# Reads g.log (pdfLaTeX, TeX Live 2024, of tex-glyphs.tex) and prints, per case, the items of its box:
# LOWDOT (cmmi '.', low dots), CDOT (cmsy ^^A, centred dots), glue and characters.
# The wrapper \G errors on \dotso and \dotsb followed by a macro; those two cases are not used.
import re, sys
log = open(sys.argv[1], encoding='latin-1').read()
for m in re.finditer(r'G (\S+) BEGIN(.*?)G \1 END', log, re.S):
    items = []
    for line in m.group(2).splitlines():
        line = line.strip('.').strip()
        if line.startswith('\\OML/cmm/m/it/10 :'): items.append('LOWDOT')
        elif line.startswith('\\OMS/cmsy/m/n/10 ^^A'): items.append('CDOT')
        elif re.match(r'\\(kern|glue|mathon|mathoff)', line): items.append(line.split('(')[0].strip() if 'glue' in line else line)
        elif re.match(r'\\(OML|OT1|OMS|OMX)', line): items.append(line.split()[-1])
    print(m.group(1).ljust(14), ' '.join(items))
