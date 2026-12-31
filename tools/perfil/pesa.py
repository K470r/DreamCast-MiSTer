# pesa.py traza dis desde hasta [EXCL]: fsca y fsrra en los campos desde..hasta: veces, su propia espera y la de quien
# lee su resultado (la cuenta de causa.py), en % de los relojes
import sys,re,os,subprocess,collections
t,dz,a,b=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4])
dis={}
for ln in open(dz):
    m=re.match(r'\s*([0-9a-f]+):\s+[0-9a-f]{2} [0-9a-f]{2}\s+(\S+)',ln)
    if m: dis[int(m.group(1),16)]=m.group(2)
EXC=[tuple(int(x,16) for x in r.split('-')) for r in os.environ.get('EXCL','').split(',') if r]
tmp=t+'.sel'
with open(tmp,'w') as o:
    for ln in open(t):
        p=ln.split()
        if len(p)==3 and a<=int(p[0])<=b: o.write(ln)
w=collections.Counter(); n=collections.Counter(); tot=0; prev=None; ins=0
for ln in open(tmp):
    f,c,p=ln.split(); c=int(c); pc=int(p,16)
    if prev is not None and not any(x<=pc<y for x,y in EXC):
        tot+=c-prev; ins+=1; op=dis.get(pc)
        if op in ('fsca','fsrra'): w[op]+=c-prev-1; n[op]+=1
    prev=c
out=subprocess.run(['python3','-I',os.path.join(os.path.dirname(os.path.abspath(__file__)),'causa.py'),tmp,dz],capture_output=True,text=True,env=dict(os.environ,TOP='1000')).stdout
dat={k:0.0 for k in ('fsca','fsrra')}
for l in out.splitlines():
    m=re.match(r'\s*dato de (fsca|fsrra)\s+([\d.]+)',l)
    if m: dat[m.group(1)]=float(m.group(2))
for k in ('fsca','fsrra'):
    print('%s: %d veces; su espera %.2f %%, la del que lee su resultado %.2f %%, juntas %.2f %%'%(k,n[k],100*w[k]/tot,dat[k],100*w[k]/tot+dat[k]))
print('(%d relojes, %d instrucciones)'%(tot,ins))
