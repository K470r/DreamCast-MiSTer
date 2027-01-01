# retardos.py netlist.json top [n [hop]]: a rough register-to-register delay of each register of module top, from Yosys's Cyclone V
# netlist ("synth_intel_alm -family cyclonev -top top; write_json"). Cells from the paths of this core's own Quartus reports
# (slow 100 C model: a LUT 0.35 ns, an 18 x 18 multiplier 3.94, a block RAM 2.6; the 27 x 27 multiplier in Yosys's ratio to
# the 18 x 18). A hop between cells is 0.6 ns, what makes the old divider's longest path (sh4_fpu with DIVU, which closes on
# the board's clock) come out at 13 ns; across the chip it is 1 to 1.9. It ranks paths and compares two versions of a unit;
# only Quartus says if it closes.
import json, sys, collections
sys.setrecursionlimit(1000000)
HOP, LUT, ADD, CARRY, SETUP = float(sys.argv[4]) if len(sys.argv) > 4 else 0.6, 0.35, 0.6, 0.03, 0.1
MUL = {'MISTRAL_MUL27X27': 4.6, 'MISTRAL_MUL18X18': 3.94, 'MISTRAL_MUL9X9': 3.5}; RAM = 2.6
m = json.load(open(sys.argv[1]))['modules'][sys.argv[2]]
name = {}
for n, v in m['netnames'].items():
    for i, b in enumerate(v['bits']):
        if isinstance(b, int) and (b not in name or (('MISTRAL' in n, '$' in n, '.' in n, len(n)) < ('MISTRAL' in name[b], '$' in name[b], '.' in name[b], len(name[b])))): name[b] = '%s[%d]' % (n, i)
drv, ends = {}, []
for cn, c in m['cells'].items():
    t, con, dr = c['type'], c['connections'], c['port_directions']
    if t == 'MISTRAL_FF':
        drv[con['Q'][0]] = (0.0, [], t)
        for p in ('DATAIN', 'ENA', 'SCLR', 'SLOAD', 'SDATA'):
            for b in con.get(p, []): ends.append((b, name.get(con['Q'][0], cn), p))
        continue
    ins = [(p, b) for p in con if dr[p] == 'input' for b in con[p] if isinstance(b, int)]
    for p in con:
        if dr[p] != 'output': continue
        for b in con[p]:
            if t == 'MISTRAL_M10K': drv[b] = (RAM, [], t)
            elif t == 'MISTRAL_ALUT_ARITH': drv[b] = (0, [(CARRY if q == 'CI' else ADD + HOP, x) for q, x in ins], t) if p == 'CO' else (0, [(0.35 if q == 'CI' else ADD + HOP, x) for q, x in ins], t)
            elif t in MUL: drv[b] = (0, [(MUL[t] + HOP, x) for _, x in ins], t)
            elif 'ALUT' in t or t == 'MISTRAL_NOT': drv[b] = (0, [((LUT + HOP) if t != 'MISTRAL_NOT' else 0, x) for _, x in ins], t)
    if t == 'MISTRAL_M10K':
        for p, b in ins:
            if 'CLK' not in p: ends.append((b, 'RAM ' + cn[-12:], p))
memo = {}
def d(b):
    if not isinstance(b, int) or b not in drv: return (0.0, None)
    if b in memo: return memo[b]
    memo[b] = (0.0, None); base, ins, t = drv[b]; r = (base, None)
    for w, x in ins:
        v = d(x)[0] + w
        if v > r[0]: r = (v, x)
    memo[b] = r; return r
res = collections.OrderedDict()
for b, q, p in ends:
    v = d(b)[0] + HOP + SETUP; k = q.split('[')[0].split('_MISTRAL')[0]
    if k not in res or v > res[k][0]: res[k] = (v, b, p)
for k, (v, b, p) in sorted(res.items(), key=lambda x: -x[1][0])[:int(sys.argv[3]) if len(sys.argv) > 3 else 15]:
    path, x = [], b
    while x is not None:
        path.append(drv[x][2].replace('MISTRAL_', '') if x in drv else 'entrada'); last = x; x = d(x)[1]
    s = []
    for q in reversed(path):
        if s and s[-1][0] == q: s[-1][1] += 1
        else: s.append([q, 1])
    print('%5.1f ns  %-10s %-6s desde %-22s %s' % (v, k, p, name.get(last, '?').split('_MISTRAL')[0][:22], ' '.join(a if n == 1 else '%s x%d' % (a, n) for a, n in s)))
