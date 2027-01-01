#!/usr/bin/env python3
# estado_viejo.py carpeta_vieja carpeta_nueva [viejo=nuevo ...]: deja que un simulador recién compilado (build.sh, sin ondas)
# lea los estados (--save-at) de uno anterior, cuando el RTL solo cambió en variables que no importan entre relojes o que
# tienen otro nombre. Verilator guarda las variables del modelo seguidas, con una firma del modelo; aquí el lector del
# nuevo (__Vdeserialize de Vtb_dc_top___024root__Slow.cpp) pasa a leer en el orden y con la firma del viejo: cada variable
# en la suya, en la que dice viejo=nuevo (un prefijo del nombre), o, si ya no existe, en una que se descarta. Las nuevas
# quedan como al encender. Después: make -C carpeta_nueva -f Vtb_dc_top.mk. Solo en la carpeta de compilación, nunca en
# el repositorio. Las subestructuras (__Syms, interfaces) tienen que ser iguales: lo comprueba la firma de cada una.
import re, sys
old, new = sys.argv[1:3]; ren = [a.split('=') for a in sys.argv[3:]]
F = '/Vtb_dc_top___024root__Slow.cpp'; H = '/Vtb_dc_top___024root.h'
def body(d):
    s = open(d + F).read(); i = s.index('::__Vdeserialize('); i = s.index('{\n', i) + 2; j = s.index('\n}\n', i)
    return s, i, j
def decls(d):
    r = {}
    for l in open(d + H):
        m = re.match(r'\s*(?:VL_(?:IN|OUT|INOUT)(\w*)\((?:&)?(\w+),(\d+),(\d+)(?:,(\d+))?\)|([A-Z][\w:<>, ]*?(?:/\*.*?\*/)?[\w:<>, /*]*?)\s+(\w+));', l)
        if m: r[m.group(2) or m.group(7)] = (m.group(0).strip(), m.group(1), m.group(3), m.group(4), m.group(5), m.group(6))
    return r
import os, shutil
if not os.path.exists(new + F + '.orig'): shutil.copyfile(new + F, new + F + '.orig')     # se puede repetir
shutil.copyfile(new + F + '.orig', new + F)
so, oi, oj = body(old); sn, ni, nj = body(new); do, dn = decls(old), decls(new)
b = so[oi:oj]
names = sorted(set(re.findall(r'\b(\w+)\b', b)) & set(do), key=len, reverse=True)
mp, lost, diff = {}, [], []
def width(x): return (x[1], x[2], x[3], x[4]) if x[1] is not None else (x[5],)
for v in names:
    w = v
    for a, c in ren:
        w = v.replace(a, c)
        if w != v and w in dn: break
        w = v
    if w in dn and re.sub(r'\b%s\b' % re.escape(v), '', do[v][0]) != re.sub(r'\b%s\b' % re.escape(w), '', dn[w][0]): diff.append((do[v][0], dn[w][0])); w = None
    elif w not in dn: lost.append(v); w = None
    mp[v] = w
b = re.sub(r'\b\w+\b', lambda m: m.group(0) if m.group(0) not in mp else (mp[m.group(0)] or 'viejo_.' + m.group(0)), b)
gone = [v for v in names if mp[v] is None]
st = '    static struct {\n' + ''.join('        %s\n' % do[v][0] for v in gone) + '    } viejo_;\n'
# al final, toda la lógica combinacional otra vez desde los registros leídos: la que el viejo no guardaba quedaría vieja
SET = 'Vtb_dc_top___024root___eval_settle'
b += '\n    %s(this);' % SET
k = sn.index('void Vtb_dc_top___024root::__V')
k = min(k, sn.rindex('\n', 0, sn.index('::__Vserialize(')) + 1)
open(new + F, 'w').write(sn[:k] + 'void %s(Vtb_dc_top___024root* vlSelf);\n' % SET + sn[k:ni] + st + b + sn[nj:])
print('%d variables del viejo; %d con otro nombre; %d descartadas' % (len(names), sum(1 for v in names if mp[v] and mp[v] != v), len(gone)))
for a, c in diff: print('  cambió de tipo:', a, '->', c)
for v in lost: print('  ya no está:', v)
unread = [v for v in re.findall(r'\b(\w+)\b', sn[ni:nj]) if v in dn and v not in set(mp.values())]
print('%d variables nuevas sin leer' % len(set(unread)))
for v in sorted(set(unread)): print('  nueva:', v)
