# cargas.py traza dis [EXCL=a-b]: las esperas de las cargas, los guardados y pref, por tamaño (1, 2-3, 4-9, 10-29, 30+ relojes), en % de todos los relojes.
import sys,re,collections,os
dis={}
for ln in open(sys.argv[2]):
    m=re.match(r'\s*([0-9a-f]+):\s+[0-9a-f]{2} [0-9a-f]{2}\s+(\S+)\s*(.*)',ln)
    if m:
        op,a=m.group(2),m.group(3)
        k=op+(' carga' if '@' in a.split(',')[0] else ' guarda' if '@' in a.split('!')[0] else '') if op.startswith(('mov','fmov')) else op
        dis[int(m.group(1),16)]=k
EXC=[tuple(int(x,16) for x in r.split('-')) for r in os.environ.get('EXCL','').split(',') if r]
h=collections.defaultdict(collections.Counter); tot=0; prev=None
for ln in open(sys.argv[1]):
    p=ln.split()
    if len(p)!=3: continue
    c=int(p[1]); pc=int(p[2],16)
    if prev is not None and not any(a<=pc<b for a,b in EXC):
        d=c-prev; tot+=d; w=d-1; k=dis.get(pc,'?')
        if k in ('mov.l carga','fmov carga','fmov guarda','mov.l guarda','pref','mov.b carga','mov.w carga'):
            b='1' if w==1 else '2-3' if w<=3 else '4-9' if w<=9 else '10-29' if w<=29 else '30+' if w>0 else '0'
            h[k][b]+=w
    prev=c
for k,v in h.items(): print('%-12s'%k, '  '.join('%s: %.2f%%'%(b,100*v[b]/tot) for b in ('1','2-3','4-9','10-29','30+') if v[b]))
