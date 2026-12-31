import random, sys
def gen_file(atoms_path, seed, n, out):
    atoms=[l.rstrip('\n') for l in open(atoms_path,encoding='utf-8') if l.strip()]
    rnd=random.Random(seed)
    def g(depth):
        k=rnd.randint(1, 4 if depth==0 else 3); s=''
        for _ in range(k):
            a=atoms[rnd.randrange(len(atoms))].replace('\u23ce','\n')
            while '\u25a1' in a:
                j=a.index('\u25a1'); a=a[:j]+('x' if depth>1 else g(depth+1))+a[j+1:]
            s+=a
            if len(a)>1 and a[-1].isalpha() and '\\' in a: s+=' '
        return s
    seen=set(); lines=[]
    while len(lines)<n:
        b=g(0)
        if '\n' in b or b in seen: continue
        seen.add(b); lines.append(('$$' if rnd.random()<0.5 else '$')+b+('$$' if False else '$'))
    # fix: display uses $$..$$
    lines=[ ('$$'+l[2:-1]+'$$') if l.startswith('$$') else l for l in lines]
    open(out,'w',encoding='utf-8').write('\n'.join(lines)+'\n')
gen_file(sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4])
