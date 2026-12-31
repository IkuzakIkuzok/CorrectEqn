import re,sys
cases=[l.rstrip('\n') for l in open(sys.argv[1],encoding='utf-8') if l.strip()]
log=open('dots.log',encoding='latin-1').read()
res=[]
for i,c in enumerate(cases,1):
    m=re.search(r'^CASE %d\n(.*?)^END %d$'%(i,i),log,re.S|re.M)
    body=m.group(1) if m else ''
    err='ERR' if re.search(r'^! ',body,re.M) and not re.search(r'^! OK',body,re.M) else ''
    g=re.findall(r'\\(OML/cmm/m/it/\d+|OML/cmm/b/it/\d+|OMS/cmsy/m/n/\d+|OMS/cmsy/b/n/\d+) (:|\^\^A)',body)
    # first dot glyph
    first=None
    for f,ch in g:
        if ch==':' and 'cmm' in f: first='low'+(' bold' if '/b/' in f else ''); break
        if ch=='^^A' and 'cmsy' in f: first='centred'+(' bold' if '/b/' in f else ''); break
    res.append(f'{i}\t{c}\t{first}\t{err}')
print('\n'.join(res))
