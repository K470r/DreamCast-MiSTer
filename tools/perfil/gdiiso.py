# gdiiso.py dir_de_pistas nombre salida: saca un archivo del ISO9660 de un GDI (pistas 3 y 4, sectores de 2048)
import sys, struct
d, name, out = sys.argv[1], sys.argv[2], sys.argv[3]
import os
T4 = int(os.environ.get('T4', '487451'))
tr = [(45000, open(d + '/track03.iso', 'rb')), (T4, open(d + '/track04.iso', 'rb'))]
def sec(l, n=1):
    for st, f in reversed(tr):
        if l >= st: f.seek((l - st) * 2048); return f.read(2048 * n)
pvd = sec(45000 + 16)
root = pvd[156:156 + 34]
rl, rs = struct.unpack('<I', root[2:6])[0], struct.unpack('<I', root[10:14])[0]
data = sec(rl, (rs + 2047) // 2048); i = 0
while i < len(data):
    n = data[i]
    if n == 0: i = (i // 2048 + 1) * 2048; continue
    e = data[i:i + n]; fl = e[33:33 + e[32]].decode('latin1').split(';')[0]
    if fl.upper() == name.upper():
        l, s = struct.unpack('<I', e[2:6])[0], struct.unpack('<I', e[10:14])[0]
        open(out, 'wb').write(sec(l, (s + 2047) // 2048)[:s]); print(name, l, s); break
    i += n
