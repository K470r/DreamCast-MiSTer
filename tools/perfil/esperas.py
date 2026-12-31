# esperas.py traza desensamblado [desde hasta]: relojes de más (delta-1) cargados a la instrucción que esperó para
# retirarse (la siguiente de la traza), agrupados por su mnemónico. Con desde/hasta (hex), solo ese tramo de PC.
import sys, collections, re
mn = {}
for ln in open(sys.argv[2]):
    m = re.match(r'\s*([0-9a-f]+):\s+[0-9a-f]{2} [0-9a-f]{2}\s+(\S+)(.*)', ln)
    if m:
        op = m.group(2); args = m.group(3).strip()
        k = op
        if op.startswith('mov') or op.startswith('fmov'):
            k = op + (' carga' if '@' in args.split(',')[0] else ' guarda' if '@' in args else '')
        mn[int(m.group(1), 16)] = k
import os
EXC = [tuple(int(x, 16) for x in r.split("-")) for r in os.environ.get("EXCL", "").split(",") if r]
lo = int(sys.argv[3], 16) if len(sys.argv) > 3 else 0; hi = int(sys.argv[4], 16) if len(sys.argv) > 4 else 1 << 32
st = collections.Counter(); cnt = collections.Counter(); tot = 0; n = 0; extra = 0; prev = None
for ln in open(sys.argv[1]):
    f, c, p = ln.split(); c = int(c); p = int(p, 16)
    if prev is not None and lo <= p < hi and not any(a <= p < b for a, b in EXC):
        d = c - prev; k = mn.get(p, '(fuera del programa)')
        st[k] += d - 1; cnt[k] += 1; tot += d; n += 1; extra += d - 1
    prev = c
print("tramo %08X-%08X: %d instrucciones, %d relojes, %d de espera (%.1f %%)" % (lo, hi, n, tot, extra, 100 * extra / max(tot, 1)))
for k, v in st.most_common(25): print("  %-28s %5.1f %% de los relojes  (%d veces, %.2f de espera c/u)" % (k, 100 * v / tot, cnt[k], v / cnt[k]))
