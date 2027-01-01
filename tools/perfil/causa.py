# causa.py traza dis [EXCL=a-b]: las esperas de cada instrucción, por quién la hace esperar: la última operación de la
# FPU que escribe un registro que ella lee (dato) o, si ninguna, la última operación de la FPU todavía reciente (unidad).
import sys, re, collections, os
dis = {}
for ln in open(sys.argv[2]):
    m = re.match(r'\s*([0-9a-f]+):\s+[0-9a-f]{2} [0-9a-f]{2}\s+(\S+)\s*(.*)', ln)
    if m: dis[int(m.group(1), 16)] = (m.group(2), m.group(3).split('!')[0].strip())
EXC = [tuple(int(x, 16) for x in r.split('-')) for r in os.environ.get('EXCL', '').split(',') if r]
def fr(x):
    m = re.fullmatch(r'(fr|dr|xd)(\d+)', x)
    if not m: return set()
    n = int(m.group(2)); return {n} if m.group(1) == 'fr' else {n, n + 1}
def fv(x):
    m = re.fullmatch(r'fv(\d+)', x); n = int(m.group(1)); return set(range(n, n + 4))
ARITH = {'fadd','fsub','fmul','fdiv','fsqrt','fmac','fipr','ftrv','float','ftrc','fsca','fsrra','fcmp/gt','fcmp/eq','fabs','fneg','fldi0','fldi1','flds','fsts','fcnvsd','fcnvds','lds','sts'}
def rw(op, a):
    """(lee, escribe) registros de la FPU; 'fpul' como 100"""
    ar = [x.strip() for x in a.split(',')] if a else []
    R = set(); W = set()
    if op in ('fadd','fsub','fmul','fdiv'): R = fr(ar[0]) | fr(ar[1]); W = fr(ar[1])
    elif op == 'fmac': R = {0} | fr(ar[1]) | fr(ar[2]); W = fr(ar[2])
    elif op in ('fsqrt','fsrra','fabs','fneg'): R = fr(ar[0]); W = fr(ar[0])
    elif op == 'fipr': R = fv(ar[0]) | fv(ar[1]); W = {max(fv(ar[1]))}
    elif op == 'ftrv': R = fv(ar[1]); W = fv(ar[1])
    elif op == 'float': R = {100}; W = fr(ar[1])
    elif op in ('ftrc','flds'): R = fr(ar[0]); W = {100}
    elif op == 'fsts': R = {100}; W = fr(ar[1])
    elif op == 'fsca': R = {100}; W = fr(ar[1])
    elif op in ('fcmp/gt','fcmp/eq'): R = fr(ar[0]) | fr(ar[1])
    elif op in ('fldi0','fldi1'): W = fr(ar[0])
    elif op == 'fmov' or op.startswith('fmov'):
        if len(ar) == 2:
            if not ar[0].startswith('@'): R = fr(ar[0])
            if not ar[1].startswith('@'): W = fr(ar[1])
    elif op == 'sts' and ar and ar[0] == 'fpul': R = {100}
    elif op == 'lds' and len(ar) == 2 and ar[1] == 'fpul': W = {100}
    return R, W
LONG = {'fadd','fsub','fmul','fdiv','fsqrt','fmac','fipr','ftrv','float','ftrc','fsca','fsrra'}
tot = 0; extra = 0; cause = collections.Counter(); prev = None
last_w = {}          # registro -> (op, índice) de la última operación larga que lo escribe
last_long = None; i = 0
for ln in open(sys.argv[1]):
    p = ln.split()
    if len(p) != 3: continue
    c = int(p[1]); pc = int(p[2], 16)
    op, a = dis.get(pc, ('?', ''))
    if prev is not None and not any(lo <= pc < hi for lo, hi in EXC):
        d = c - prev; tot += d; w = d - 1; extra += w
        if w > 0:
            R, W = rw(op, a)
            dep = [last_w[r] for r in R | W if r in last_w and i - last_w[r][1] <= 16]
            if dep:
                src = max(dep, key=lambda x: x[1]); k = 'dato de ' + src[0]
            elif op in LONG and last_long and i - last_long[1] <= 4: k = 'unidad ocupada por ' + last_long[0]
            else:
                k = 'otra: ' + (op + (' carga' if '@' in a.split(',')[0] else ' guarda' if '@' in a else '') if op.startswith(('mov', 'fmov')) else op)
            cause[k] += w
    if op in LONG:
        R, W = rw(op, a)
        for r in W: last_w[r] = (op, i)
        last_long = (op, i)
    else:
        R, W = rw(op, a)
        for r in W: last_w.pop(r, None)
    prev = c; i += 1
print('%d relojes, %d de espera (%.1f %%)' % (tot, extra, 100 * extra / tot))
for k, v in cause.most_common(int(os.environ.get('TOP', '22'))): print('  %-34s %5.1f %% de los relojes' % (k, 100 * v / tot))
