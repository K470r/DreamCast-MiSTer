#!/usr/bin/env python3
"""imgdiff.py a.png b.png [--tol n] [--diff out.png]: compara dos cuadros (del simulador, de Flycast o uno esperado).
Informa los pixeles distintos (más de --tol por canal), el error medio, el PSNR y el recuadro donde están las
diferencias; con --diff escribe una imagen que marca en rojo lo distinto sobre la imagen a atenuada.
Sale con 0 si las imágenes son iguales dentro de la tolerancia."""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pngio

def compare(a, b, tol=0, diffpath=None, quiet=False):
    wa, ha, pa = pngio.read(a) if isinstance(a, str) else a
    wb, hb, pb = pngio.read(b) if isinstance(b, str) else b
    if (wa, ha) != (wb, hb):
        if not quiet: print(f'tamaños distintos: {wa}x{ha} y {wb}x{hb}')
        return False
    bad = 0; se = 0; x0 = y0 = 10 ** 9; x1 = y1 = -1
    dimg = bytearray(len(pa)) if diffpath else None
    for i in range(0, len(pa), 3):
        d = max(abs(pa[i] - pb[i]), abs(pa[i + 1] - pb[i + 1]), abs(pa[i + 2] - pb[i + 2]))
        se += (pa[i] - pb[i]) ** 2 + (pa[i + 1] - pb[i + 1]) ** 2 + (pa[i + 2] - pb[i + 2]) ** 2
        if d > tol:
            bad += 1; x = (i // 3) % wa; y = (i // 3) // wa
            x0, y0, x1, y1 = min(x0, x), min(y0, y), max(x1, x), max(y1, y)
            if dimg is not None: dimg[i] = 255
        elif dimg is not None: dimg[i:i + 3] = bytes(v // 3 for v in pa[i:i + 3])
    mse = se / len(pa)
    psnr = float('inf') if mse == 0 else 10 * math.log10(255 * 255 / mse)
    if not quiet:
        print(f'{bad} de {wa * ha} pixeles distintos (tolerancia {tol}), PSNR {psnr:.2f} dB' +
              (f', recuadro x {x0}-{x1}, y {y0}-{y1}' if bad else ''))
    if diffpath: pngio.write(diffpath, wa, ha, bytes(dimg))
    return bad == 0

if __name__ == '__main__':
    args = sys.argv[1:]; tol = 0; dp = None
    if '--tol' in args: i = args.index('--tol'); tol = int(args[i + 1]); del args[i:i + 2]
    if '--diff' in args: i = args.index('--diff'); dp = args[i + 1]; del args[i:i + 2]
    sys.exit(0 if compare(args[0], args[1], tol, dp) else 1)
