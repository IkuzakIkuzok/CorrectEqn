import subprocess
names=open('v.txt').read().split()
done=set(l.split()[1] for l in open('j.txt'))
one={'acute','bar','breve','check','ddot','dot','grave','hat','tilde','vec','widehat','widetilde','mathring','dddot','ddddot',
 'Acute','Bar','Breve','Check','Ddot','Dot','Grave','Hat','Tilde','Vec','boxed','cancel','bcancel','xcancel','ensuremath',
 'mathbb','mathbf','mathcal','mathfrak','mathit','mathnormal','mathrm','mathsf','mathtt','boldsymbol','bm','mbox','text','textbf','textit','textrm',
 'overbrace','underbrace','overbracket','underbracket','overparen','underparen','overline','underline','overleftarrow','overrightarrow','overleftrightarrow',
 'underleftarrow','underrightarrow','underleftrightarrow','phantom','hphantom','vphantom','smash','mathrlap','sqrt','pmod','pod','label','operatorname','operatornamewithlimits','xleftarrow','xrightarrow'}
two={'frac','dfrac','tfrac','cfrac','binom','dbinom','tbinom','overset','underset','stackrel','sfrac','nicefrac','textcolor'}
special={'begin':r'\begin{matrix}x\end{matrix}','end':None,'left':r'\left(x\right)','right':None,'middle':None,'color':r'\color{red}x',
 'sideset':r'\sideset{}{'"'"'}\sum','prescript':r'\prescript{a}{b}{c}','not':r'\not=','limits':None,'nolimits':None,'tag':None,'notag':None,'nonumber':None,
 'big':r'\big(','Big':r'\Big(','bigg':r'\bigg(','Bigg':r'\Bigg(','bigl':r'\bigl(','Bigl':r'\Bigl(','biggl':r'\biggl(','Biggl':r'\Biggl(',
 'bigr':r'\bigr)','Bigr':r'\Bigr)','biggr':r'\biggr)','Biggr':r'\Biggr)','bigm':r'\bigm|','Bigm':r'\Bigm|','biggm':r'\biggm|','Biggm':r'\Biggm|',
 'ab':r'\ab(x)','pab':r'\pab{x}','bab':r'\bab{x}','Bab':r'\Bab{x}','vab':r'\vab{x}','aab':r'\aab{x}','Vab':r'\Vab{x}','bmod':r'\bmod b','mod':r'\mod b'}
cases=[]
for n in names:
    if n in done: continue
    if n in special:
        if special[n]: cases.append((n,'a\\dots'+special[n]+' b'))
    elif n in one: cases.append((n,'a\\dots\\%s{x} b'%n))
    elif n in two: cases.append((n,'a\\dots\\%s{x}{y} b'%n) if n!='textcolor' else (n,r'a\dots\textcolor{red}{x} b'))
    else: cases.append((n,'a\\dots\\%s b'%n))
# extra contexts
extra=[r'a\dots +b',r'a\dots{}+b',r'a\dots~+b','a\\dots%c\n+b',r'a\dots\boldsymbol\sum b',r'a\dots\boldsymbol{\sum}b',r'a\dots\boldsymbol{,}b',
 r'a\dots\boldsymbol{=}b',r'a\dots\boldsymbol{\le}b',r'a\dots\boldsymbol{\int}b',r'a\dots\boldsymbol{\not=}b',r'a\dots\boldsymbol{\boldsymbol{+}}b',r'a\dots\boldsymbol{{+}}b',r'a\dots\boldsymbol +b',
 r'a\dots\bm{+}b',r'a\dots\mathstrut+b',r'\left(a\dots\middle|b\right)',r'\left(a\dots\right)',r'a\dots\relax+b',
 r'\text{a\dots b}',r'\text{a\dots+b}',r'\mbox{a\dots+b}',r'a\dots\smallint b',r'a\dots\idotsint b',r'a\dots\lhd b',r'a\dots\shortmid b',r'a\dots\ldotp b',r'a\dots\mathord{+}b',r'a\dots\pmb{+}b',
 r'a\dots\iff b', r'a\dots\impliedby b',r'a\dots\Longleftrightarrow b',r'a\dots\longleftrightarrow b',r'a\dots\Longleftarrow b',r'a\dots\longleftarrow b',r'a\dots\mapsto b',
 r'a\dots\ne b',r'a\dots\neq b',r'a\dots\not\neq b',r'a\dots\not\equiv b',r'a\dots\not{=} b', r'a\dots\not\mid b',r'a\dots\not a',
 r'a\dots\color{red}{+}b',r'a\dots\textstyle+b',r'a\dots\scriptstyle+b',r'a\dots\label{q}+b',r'a\dots\nonumber+b',
 r'a\dots\Bigm|b',r'a\dots\bigm\vert b',r'a\dots\vert b',r'a\dots\mid b',r'a\dots\backslash b',r'a\dots\prime b',r'a\dots\top b',r'a\dots\bot b',
 r'a\dots\dotsb b',r'a\dots\dotsc b',r'a\dots\hdots b',r'a\dots\mathellipsis b',r'a\dots\dots b',r'\ldots+b',r'\dots\dots+b',r'a\dots\cdots+b',
 r'a\dots\;+b',r'a\dots\quad+b',r'a\dots\enspace+b',r'a\dots\ +b',r'a\dots\! +b']
for e in extra: cases.append(('*',e))
open('rest-cases.txt','w',encoding='utf-8').write(''.join(c+'\t'+t.replace('\n','<NL>')+'\n' for c,t in cases))
