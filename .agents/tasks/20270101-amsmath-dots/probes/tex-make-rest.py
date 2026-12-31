import sys
cases=[l.rstrip('\n').split('\t',1)[1].replace('<NL>','\n') for l in open('rest-cases.txt',encoding='utf-8')]
out=[r'\documentclass{article}\usepackage{amsmath,amssymb,mathtools,cancel,nicefrac,xfrac,mathcomp,xcolor}',
r'\usephysicsmodule{ab}\newcommand\overparen[1]{\overbrace{#1}}\newcommand\underparen[1]{\underbrace{#1}}',
r'\showboxdepth=100 \showboxbreadth=10000 \errorcontextlines=-1',r'\begin{document}']
for i,c in enumerate(cases,1):
    out.append(r'\typeout{CASE %d}\setbox0\hbox{$%s$}\showbox0\typeout{END %d}'%(i,c,i))
out.append(r'\end{document}')
open('rest.tex','w',encoding='utf-8').write('\n'.join(out)+'\n')
open('rest-plain.txt','w',encoding='utf-8').write('\n'.join(c.replace('\n','<NL>') for c in cases)+'\n')
