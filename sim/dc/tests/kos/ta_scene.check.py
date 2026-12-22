#!/usr/bin/env python3
"""ta_scene.check.py <dir>: compara el último cuadro del conector con ta_scene.ref.png (el mismo programa en Flycast).
Pasa si menos del 1 % de los pixeles difiere en más de 16 por canal: los bordes de los triángulos y el redondeo de los
degradados pueden variar entre el chip y el renderizador OpenGL de Flycast."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, '..', '..', 'tools'))
import pngio
w1, h1, a = pngio.read(os.path.join(sys.argv[1], 'frames', 'last.png'))
w2, h2, b = pngio.read(os.path.join(here, 'ta_scene.ref.png'))
if (w1, h1) != (w2, h2): print(f'tamaños distintos {w1}x{h1} y {w2}x{h2}'); print('VIDEO FAIL'); sys.exit(1)
bad = sum(1 for i in range(0, len(a), 3) if max(abs(a[i] - b[i]), abs(a[i+1] - b[i+1]), abs(a[i+2] - b[i+2])) > 16)
frac = bad / (w1 * h1)
print(f'{bad} pixeles distintos ({100 * frac:.2f} %)')
import imgdiff; imgdiff.compare((w1, h1, a), (w2, h2, b), 16, os.path.join(sys.argv[1], 'diff_flycast.png'), quiet=True)
print('VIDEO PASS' if frac < 0.01 else 'VIDEO FAIL'); sys.exit(0 if frac < 0.01 else 1)
