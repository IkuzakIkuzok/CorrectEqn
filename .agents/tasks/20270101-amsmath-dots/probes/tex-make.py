import sys
cases=[l.rstrip('\n') for l in open(sys.argv[1],encoding='utf-8') if l.strip()]
out=[r'\documentclass{article}\usepackage{amsmath,amssymb}',
r'\newcommand\plusmacro{+}\newcommand\relmacro{\mathrel{x}}\newcommand\binmacro{\mathbin{x}}',
r'\newcommand\lemacro{\le}\newcommand\intmacro{\int}\newcommand\summacro{\sum}',
r'\showboxdepth=100 \showboxbreadth=10000 \errorcontextlines=-1',r'\begin{document}']
for i,c in enumerate(cases,1):
    out.append(r'\typeout{CASE %d}\setbox0\hbox{$%s$}\showbox0\typeout{END %d}'%(i,c,i))
out.append(r'\end{document}')
open('dots.tex','w',encoding='utf-8').write('\n'.join(out)+'\n')
