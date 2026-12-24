# niveles.py netlist.json top [n]: LUT levels (after "abc -lut 6") to each register (D, enable, reset), the deepest n
import json, sys, collections
j=json.load(open(sys.argv[1])); m=j['modules'][sys.argv[2]]
cells=m['cells']; names={}
for n,v in m['netnames'].items():
    if n.startswith('$'): continue
    for i,b in enumerate(v['bits']):
        if isinstance(b,int): names.setdefault(b,'%s[%d]'%(n,i))
drv={}   # bit -> (cell, inputs)
ffs=[]
for cn,c in cells.items():
    t=c['type']; con=c['connections']
    if t=='$lut':
        drv[con['Y'][0]]=con['A']
    elif 'DFF' in t or 'dff' in t:
        ffs.append((cn,con))
memo={}
sys.setrecursionlimit(100000)
def d(b):
    if not isinstance(b,int): return 0
    if b in memo: return memo[b]
    memo[b]=0
    r=0
    if b in drv:
        r=1+max([d(x) for x in drv[b]]+[0])
    memo[b]=r; return r
res=collections.defaultdict(int)
for cn,con in ffs:
    for k in ('D','E','R','S'):
        for b in con.get(k,[]):
            q=con['Q'][0] if 'Q' in con else None
            nm=names.get(q,cn) if q is not None else cn
            nm=nm.split('[')[0]
            res[nm]=max(res[nm],d(b))
for nm,v in sorted(res.items(), key=lambda x:-x[1])[:int(sys.argv[3]) if len(sys.argv)>3 else 25]:
    print(v,nm)
