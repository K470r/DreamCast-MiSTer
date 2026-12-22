#!/usr/bin/env python3
"""compare_flycast.py <programa.elf> [--fields n] [--tol n] [--out dir] [--flycast-core so] [--maple guion]

Corre el mismo programa en el simulador del core (dcsim) y en Flycast (sim/flycast/fcref, BIOS HLE) con el mismo guion
de mandos, y compara el último cuadro de cada uno, y además cada par de cuadros con el mismo número (dcsim cuenta campos
de video y Flycast cuadros de 59,94 Hz, así que el número coincide). Escribe <out>/informe.md con PSNR, pixeles
distintos y el recuadro de diferencias de cada par, y diff_<n>.png marcando en rojo lo distinto.

Ojo: Flycast no es el chip. Lo que difiere puede ser un error del core o de Flycast; el informe solo lo señala.
Ejemplo conocido: Flycast expande RGB565 rellenando los bits bajos con ceros (FB_R_CTRL.fb_concat = 0, como el chip),
el core repite los bits altos; por eso la tolerancia por defecto es 8."""
import argparse, os, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import imgdiff

S = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ap = argparse.ArgumentParser()
ap.add_argument('elf'); ap.add_argument('--fields', type=int, default=30); ap.add_argument('--tol', type=int, default=8)
ap.add_argument('--every', type=int, default=5); ap.add_argument('--out', default='compare_out'); ap.add_argument('--maple')
ap.add_argument('--flycast-core', default=os.environ.get('FLYCAST_CORE', os.path.join(os.path.expanduser('~'), 'src', 'flycast', 'build-lr', 'flycast_libretro.so')))
a = ap.parse_args()
out = os.path.abspath(a.out); os.makedirs(out, exist_ok=True)
elf = os.path.abspath(a.elf)
dc = [os.path.join(S, 'obj', 'dcsim'), '--stub', os.path.join(S, 'stub', 'stub_bios.bin'), '--exe', elf, '--fields', str(a.fields),
      '--every', str(a.every), '--stats', '0', '--out', os.path.join(out, 'dcsim')]
fc = [os.path.join(S, '..', 'flycast', 'fcref'), '--core', a.flycast_core, '--content', elf, '--frames', str(a.fields),
      '--every', str(a.every), '--out', os.path.join(out, 'flycast')]
if a.maple: dc += ['--maple', os.path.abspath(a.maple)]; fc += ['--maple', os.path.abspath(a.maple)]
print('Flycast...'); subprocess.run(fc, stdout=open(os.path.join(out, 'flycast.log'), 'w'), stderr=subprocess.STDOUT, check=True)
print('dcsim (puede tardar)...'); subprocess.run(dc, cwd=out, stdout=open(os.path.join(out, 'dcsim.log'), 'w'), stderr=subprocess.STDOUT, check=True)
rows = []; allok = True
for n in range(a.every, a.fields + 1, a.every):
    p1 = os.path.join(out, 'dcsim', 'frames', f'f_{n:05d}.png'); p2 = os.path.join(out, 'flycast', 'frames', f'f_{n:05d}.png')
    if not (os.path.exists(p1) and os.path.exists(p2)): continue
    import io, contextlib
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf): ok = imgdiff.compare(p1, p2, a.tol, os.path.join(out, f'diff_{n:05d}.png'))
    rows.append((n, ok, buf.getvalue().strip())); allok &= ok
with open(os.path.join(out, 'informe.md'), 'w') as f:
    f.write(f'# dcsim contra Flycast: {os.path.basename(elf)}\n\nTolerancia {a.tol} por canal.\n\n| cuadro | igual | detalle |\n|---|---|---|\n')
    for n, ok, d in rows: f.write(f'| {n} | {"sí" if ok else "NO"} | {d} |\n')
for n, ok, d in rows: print(f'cuadro {n:5d}: {"igual" if ok else "DISTINTO"}  {d}')
print('informe:', os.path.join(out, 'informe.md'))
sys.exit(0 if allok and rows else 1)
