# Compares the write-back of generated inputs on main and on the prototype: g-<set>-main.txt and g-<set>-proto.txt
# (outputs of core-write.ps1) in the folder given first. Usage: python compare-generated.py <folder> focus general ...
import re,collections,sys
sys.stdout.reconfigure(encoding='utf-8')
import os
P=os.path.join(sys.argv[1], '')
def load(p):
    d={}
    for l in open(p,encoding='utf-8'):
        l=l.rstrip('\n'); m=re.match(r'(OK|WRITE FAIL|ERR) \[(.*?)\]( -> \[(.*)\] same=(\w+)| (.*))$',l)
        if m: d[m.group(2)]=(m.group(1), m.group(4) if m.group(1)=='OK' else m.group(6))
    return d
for f in sys.argv[2:]:
    a=load(P+f'g-{f}-main.txt'); b=load(P+f'g-{f}-proto.txt')
    c=collections.Counter(); reg=[]
    for t,(ka,wa) in a.items():
        kb,wb=b[t]; c[(ka,kb,ka==kb=='OK' and wa!=wb)]+=1
        if ka=='OK' and kb!='OK': reg.append((t,wa,wb))
    print('#####',f); [print(' ',v,k) for k,v in sorted(c.items(),key=lambda x:-x[1])]
    print(' regressions:',len(reg)); [print('   ',x) for x in reg[:10]]
